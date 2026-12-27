// Dedicated loopback-only integration test. Run tools/emulator.cjs first.
const test = require('node:test');
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { initializeApp, deleteApp } = require('firebase/app');
const {
  getAuth, connectAuthEmulator, signInWithEmailAndPassword, signOut,
  updatePassword, getIdTokenResult, reauthenticateWithCredential, EmailAuthProvider,
} = require('firebase/auth');
const {
  getFirestore, connectFirestoreEmulator, doc, getDocFromServer,
  updateDoc, serverTimestamp, terminate, setLogLevel,
} = require('firebase/firestore');
const { alias, loginPassword } = require('./login.cjs');
const cfg = { apiKey: 'demo-only-key', projectId: 'demo-lop12a3' };

function device(label) {
  const app = initializeApp(cfg, label);
  const auth = getAuth(app);
  const db = getFirestore(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectFirestoreEmulator(db, '127.0.0.1', 8180);
  return { app, auth, db, login: (name, sbd, pw = loginPassword(name, sbd)) =>
      signInWithEmailAndPassword(auth, alias(name, sbd), pw) };
}

test('Initial sign-in, password replacement, old session cutoff and role integrity', async () => {
  setLogLevel('silent');
  const phone = device('phone'), other = device('stale');
  const {auth, db, login} = phone;
  const denied = {code: 'permission-denied'};
  const bad = /auth\/(user-not-found|invalid-credential|wrong-password|invalid-login-credentials)/;
  const name = 'Bạn Thử Nghiệm', sbd = '00000000';
  const password = () => randomBytes(18).toString('base64url') + '9z';
  const pw = password(), pw2 = password();
  const readClass = (client) => getDocFromServer(doc(client.db,'classes/main'));
  const waitNextSecond = () => new Promise(resolve => setTimeout(resolve, 1200));
  try {
    const member = await login('   BAN thu NGHIEM ', sbd);
    const access = doc(db, 'access', member.user.uid);
    const before = (await getDocFromServer(access)).data();
    assert.equal(before.enabled, true);
    assert.equal(before.admin, false);
    assert.equal(before.passwordSetAt, undefined, 'Reseed the emulator before running this test.');
    await other.login(name, sbd);
    await assert.rejects(readClass(phone), denied);
    await assert.rejects(readClass(other), denied);
    const issued = (await getIdTokenResult(member.user)).claims.auth_time;
    await updatePassword(member.user, pw);
    await updateDoc(access, {passwordSetAt: serverTimestamp()});
    await assert.rejects(readClass(other), denied);
    await assert.rejects(readClass(phone), denied);
    const at = (await getDocFromServer(access)).data().passwordSetAt;
    assert.ok(at.toMillis() >= issued*1000);
    await waitNextSecond();
    await login(name, sbd, pw);
    assert.ok((await readClass(phone)).exists());
    await assert.rejects(readClass(other), denied);
    await signOut(other.auth);
    await assert.rejects(other.login(name, sbd), bad);
    await assert.rejects(other.login(name, sbd, password()), bad);
    await other.login(name,sbd,pw);
    assert.ok((await readClass(other)).exists());
    await reauthenticateWithCredential(auth.currentUser,
      EmailAuthProvider.credential(alias(name,sbd),pw));
    await updatePassword(auth.currentUser, pw2);
    await updateDoc(access, {passwordSetAt: serverTimestamp()});
    await assert.rejects(readClass(other), denied);
    await waitNextSecond();
    await signOut(auth);
    await assert.rejects(getDocFromServer(access), denied);
    await assert.rejects(login(name, '00000001'), bad);
    await assert.rejects(login(name, sbd, pw), bad);
    assert.equal(auth.currentUser, null);
    await login(name,sbd,pw2);
    assert.ok((await readClass(phone)).exists());
    const state = (await getDocFromServer(access)).data();
    assert.deepEqual(Object.keys(state).sort(), ['admin','enabled','passwordSetAt']);
    await signOut(auth);
    const admin = await login('Quản Trị Thử', '00000002');
    assert.notEqual(admin.user.uid, member.user.uid);
    const adminAccess = await getDocFromServer(doc(db,'access',admin.user.uid));
    assert.equal(adminAccess.data().admin, true);
    await assert.rejects(readClass(phone), denied);
    await assert.rejects(getDocFromServer(access), denied);
    await signOut(auth);
  } finally {
    for (const target of [phone,other]) {
      await terminate(target.db);
      await deleteApp(target.app);
    }
  }
});
