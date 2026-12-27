// This test has no production target. Run only after seeding the local emulators.
const test = require('node:test');
const assert = require('node:assert/strict');
const { initializeApp, deleteApp } = require('firebase/app');
const {
  getAuth,
  connectAuthEmulator,
  signInWithEmailAndPassword,
  signOut,
} = require('firebase/auth');
const {
  getFirestore,
  connectFirestoreEmulator,
  doc,
  getDocFromServer,
  terminate,
} = require('firebase/firestore');
const { alias, loginPassword } = require('./login.cjs');

test('Two-field Auth is linked to the correct member and role on loopback', async () => {
  const app = initializeApp({ apiKey: 'demo-only-key', projectId: 'demo-lop12a3' });
  const auth = getAuth(app);
  const db = getFirestore(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
  connectFirestoreEmulator(db, '127.0.0.1', 8180);
  const login = (name, sbd) =>
    signInWithEmailAndPassword(auth, alias(name, sbd), loginPassword(name, sbd));
  try {
    const member = await login('   BAN thu NGHIEM ', '00000000');
    const access = doc(db, 'access', member.user.uid);
    const signedIn = await getDocFromServer(access);
    assert.equal(signedIn.data().enabled, true);
    assert.equal(signedIn.data().admin, false);
    await signOut(auth);
    await assert.rejects(getDocFromServer(access), { code: 'permission-denied' });
    await assert.rejects(
      login('Bạn Thử Nghiệm', '00000001'),
      /auth\/(user-not-found|invalid-credential)/,
    );
    assert.equal(auth.currentUser, null);
    const admin = await login('Quản Trị Thử', '00000002');
    assert.notEqual(admin.user.uid, member.user.uid);
    const adminAccess = await getDocFromServer(doc(db, 'access', admin.user.uid));
    assert.equal(adminAccess.data().admin, true);
    await assert.rejects(getDocFromServer(access), { code: 'permission-denied' });
    await signOut(auth);
  } finally {
    await terminate(db);
    await deleteApp(app);
  }
});
