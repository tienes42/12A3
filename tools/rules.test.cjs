const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
  deleteDoc,
  writeBatch,
  query,
  where,
  serverTimestamp,
  Timestamp,
  deleteField,
  Bytes,
  setLogLevel,
} = require('firebase/firestore');
const ts = serverTimestamp;
const bytes = (n) => Bytes.fromUint8Array(new Uint8Array(n));
const id = (s) => s.padEnd(20, 'X');
const A = id('A'),
  B = id('B'),
  C = id('C'),
  D = id('D');
const post = id('post'),
  base = 'posts/' + post;
const props = (author = A, k = 'post') => ({
  author,
  at: ts(),
  text: 'Thử nghiệm',
  files: 0,
  thumb: null,
  when: '',
  hasPhoto: false,
  kind: k,
  hearts: {},
});
async function run() {
  const env = await initializeTestEnvironment({
    // clearFirestore must never reset a developer's signed-in demo session.
    projectId: 'demo-lop12a3-rules',
    firestore: {
      host: '127.0.0.1',
      port: 8180,
      rules: fs.readFileSync(path.join(__dirname, '../firestore.rules'), 'utf8'),
    },
  });
  setLogLevel('silent');
  let count = 0;
  async function ok(label, work, allowed = true) {
    try {
      await (allowed ? assertSucceeds(work) : assertFails(work));
      count++;
    } catch (e) {
      console.error('FAIL', label);
      throw e;
    }
  }
  const deny = (l, w) => ok(l, w, false);
  try {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const u of [A, B, C, D]) {
        await setDoc(doc(db, 'access', u), {
          admin: u === C,
          enabled: u !== D,
          passwordSetAt: Timestamp.fromMillis(1000500),
        });
        await setDoc(doc(db, 'members', u), { name: u, bio: '', avatar: null, admin: u === C });
      }
      await setDoc(doc(db, 'classes/main'), { exam: '2027-06-11', provisional: true, pin: '' });
      await setDoc(doc(db, 'access', 'first'), { admin: false, enabled: true });
      await setDoc(doc(db, 'access', 'reset'), {
        admin: false, enabled: true, resetAt: Timestamp.fromMillis(Date.now()-30000),
      });
    });
    const client = (u, time = Math.floor(Date.now() / 1000), provider = 'password') =>
      env.authenticatedContext(u, {
        auth_time: time, firebase: {sign_in_provider: provider, identities: {}},
      }).firestore();
    const [a, b, c, d, other] = [A, B, C, D, 'stranger'].map((u) => client(u));
    const anon = env.unauthenticatedContext().firestore();
    const first = client('first'), stale = client(A, 1000);
    const enrollment = doc(first, 'access', 'first');
    for (const db of [anon, d, other, first, stale, client(A, 900), client(A, 2000, 'anonymous')]) {
      await deny('restricted directory', getDocs(collection(db, 'members')));
      await deny('restricted feed', getDocs(collection(db, 'posts')));
      await deny('restricted chat', getDoc(doc(db, 'rooms/class')));
      await deny('restricted exam', getDoc(doc(db, 'classes/main')));
    }
    await deny('no list of sign-in states', getDocs(collection(first, 'access')));
    await deny('cannot see setup from outside', getDoc(doc(anon, 'access', 'first')));
    await ok('only own activation state', getDoc(enrollment));
    await deny('before password cannot post', setDoc(doc(first, base), props('first')));
    await deny('no role change with enrollment', updateDoc(enrollment, {passwordSetAt: ts(), admin: true}));
    await deny('cannot backdate cutoff', updateDoc(enrollment, {passwordSetAt: Timestamp.fromMillis(5000)}));
    await deny('cannot force others out', updateDoc(doc(c,'access','first'), {passwordSetAt: ts()}));
    await deny('disabled cannot enroll', updateDoc(doc(d,'access',D), {passwordSetAt: ts()}));
    await deny('old session cannot enroll', updateDoc(doc(client('first', 1500),'access','first'), {passwordSetAt: ts()}));
    await ok('set server cutoff', updateDoc(enrollment, {passwordSetAt: ts()}));
    await deny('original session stays locked out', getDocs(collection(first,'members')));
    await deny('cannot seal twice using stale token', updateDoc(enrollment, {passwordSetAt: ts()}));
    await deny('cannot delete password state', updateDoc(doc(a,'access',A), {passwordSetAt: deleteField()}));
    await deny('no arbitrary cutoff changes', updateDoc(doc(a,'access',A), {passwordSetAt: null}));
    const resetBefore = client('reset', Math.floor(Date.now()/1000)-60);
    const resetAfter = client('reset');
    await deny('revoked session cannot claim after reset',updateDoc(doc(resetBefore,'access','reset'),{passwordSetAt:ts()}));
    await deny('cannot remove reset cutoff',updateDoc(doc(resetAfter,'access','reset'),{resetAt:deleteField(),passwordSetAt:ts()}));
    await ok('reenroll after verified reset',updateDoc(doc(resetAfter,'access','reset'),{passwordSetAt:ts()}));
    await deny('old reset session cannot read', getDocs(collection(resetBefore,'members')));
    await ok('new session after timestamp', getDocs(collection(client(A,1001),'members')));
    await deny(
      'cannot join',
      setDoc(doc(other, 'access/stranger'), { enabled: true, admin: false }),
    );
    await deny('cannot promote self', updateDoc(doc(a, 'access', A), { admin: true }));
    await deny('cannot see another membership', getDoc(doc(a, 'access', B)));
    await ok('access self', getDoc(doc(a, 'access', A)));
    await ok('directory', getDocs(collection(a, 'members')));
    await ok('bio', updateDoc(doc(a, 'members', A), { bio: '12A3', avatar: bytes(100) }));
    await deny('rename', updateDoc(doc(a, 'members', A), { name: 'changed' }));
    await deny('edit other', updateDoc(doc(c, 'members', A), { bio: 'changed' }));
    await deny('exam member', updateDoc(doc(a, 'classes/main'), { exam: '2027-07-01' }));
    await ok('exam admin', updateDoc(doc(c, 'classes/main'), { exam: '2027-07-01' }));
    await deny('wrong author', setDoc(doc(a, base), props(B)));
    await deny('unverified announcement', setDoc(doc(a, base), props(A, 'notice')));
    await deny('empty post', setDoc(doc(a, base), { ...props(), text: '' }));
    await ok('post', setDoc(doc(a, base), props()));
    await deny('edit other post', updateDoc(doc(b, base), { text: 'new' }));
    await ok('edit mine', updateDoc(doc(a, base), { text: 'Mới' }));
    await deny('forge hearts', updateDoc(doc(a, base), { hearts: { [B]: 'heart' } }));
    const alert = (target) => ({ post, by: B, at: ts(), target });
    await deny('forge activity', setDoc(doc(b, 'access', A, 'alerts', 'a'), alert('heart')));
    let batch = writeBatch(b);
    batch.update(doc(b, base), { ['hearts.' + B]: 'heart' });
    batch.set(doc(b, 'access', A, 'alerts', 'a'), alert('heart'));
    await ok('reaction plus alert', batch.commit());
    await deny('other inbox', getDocs(collection(c, 'access', A, 'alerts')));
    await ok('own inbox', getDocs(collection(a, 'access', A, 'alerts')));
    const cm = id('comment');
    batch = writeBatch(b);
    batch.set(doc(b, base, 'comments', cm), { author: B, text: 'A3', at: ts() });
    batch.set(doc(b, 'access', A, 'alerts', 'b'), alert(cm));
    await ok('comment plus alert', batch.commit());
    await ok('save', setDoc(doc(a, 'access', A, 'saved', post), { at: ts() }));
    await deny('other saves', getDocs(collection(b, 'access', A, 'saved')));
    await ok('post owner can moderate comments', deleteDoc(doc(a, base, 'comments', cm)));
    const notice = id('notice');
    batch = writeBatch(c);
    batch.set(doc(c, 'posts', notice), props(C, 'notice'));
    batch.update(doc(c, 'classes/main'), { pin: notice });
    await ok('pin notice', batch.commit());
    await deny('not a notice', updateDoc(doc(c, 'classes/main'), { pin: post }));
    await deny('member pin', updateDoc(doc(b, 'classes/main'), { pin: '' }));
    const moment = 'posts/' + id('moment');
    const momentData = {
      ...props(A, 'moment'),
      files: 1,
      hasPhoto: true,
      thumb: bytes(500),
      text: '',
    };
    function capture(size, docData = momentData) {
      const w = writeBatch(a);
      w.set(doc(a, moment), docData);
      w.set(doc(a, moment, 'media', '0'), { index: 0, data: bytes(size) });
      return w.commit();
    }
    await deny('moment requires one picture', setDoc(doc(a, moment), props(A, 'moment')));
    await deny('no carousel in moments', capture(100, { ...momentData, files: 2 }));
    await deny('no oversized photo', capture(358401));
    await deny('no oversized cover', capture(100, { ...momentData, thumb: bytes(24577) }));
    await ok('square moment without caption', capture(358400));
    await ok(
      'view shared album',
      getDocs(query(collection(b, 'posts'), where('hasPhoto', '==', true))),
    );
    await ok('member sees photo', getDoc(doc(b, moment, 'media', '0')));
    await deny('disabled cannot view photo', getDoc(doc(d, moment, 'media', '0')));
    await deny('cannot remove classmate photo', deleteDoc(doc(b, moment, 'media', '0')));
    batch = writeBatch(a);
    batch.delete(doc(a, moment, 'media', '0'));
    batch.delete(doc(a, moment));
    await ok('withdraw photo and moment', batch.commit());
    await deny('removed photo unavailable', getDoc(doc(b, moment, 'media', '0')));
    const clip = 'posts/' + id('clip');
    function upload(n) {
      const u = writeBatch(a);
      u.set(doc(a, clip), { ...props(A, 'clip'), files: 6, thumb: bytes(2048) });
      for (let i = 0; i < 6; i++)
        u.set(doc(a, clip, 'media', String(i)), { data: bytes(i === 0 ? n : 12), index: i });
      return u.commit();
    }
    await deny('clip too big', upload(786433));
    await ok('clip atomic upload', upload(786432));
    await ok('get media', getDoc(doc(b, clip, 'media', '0')));
    await deny('guest media', getDoc(doc(anon, clip, 'media', '0')));
    await deny('extra blob', setDoc(doc(a, clip, 'media', '6'), { data: bytes(20), index: 6 }));
    await deny('replace another media', updateDoc(doc(b, clip, 'media', '0'), { data: bytes(25) }));
    await deny('member delete', deleteDoc(doc(b, clip)));
    batch = writeBatch(c);
    for (let i = 0; i < 6; i++) batch.delete(doc(c, clip, 'media', String(i)));
    batch.delete(doc(c, clip));
    await ok('admin moderation', batch.commit());
    const msg = id('msg'),
      room = 'rooms/' + A + '_' + B;
    function send(db, author, people = [A, B], r = room, mid = msg) {
      const w = writeBatch(db);
      w.set(doc(db, r), { people, author, last: mid, at: ts() });
      w.set(doc(db, r, 'messages', mid), {
        author,
        at: ts(),
        text: 'tin',
        photo: null,
        recalled: false,
        reply: '',
      });
      return w.commit();
    }
    await deny('outsider message', send(c, C));
    await deny('spoof sender', send(a, B));
    await deny('third participant', send(a, A, [A, B, C]));
    await ok('new dm', send(a, A));
    await ok('reply dm', send(b, B, [A, B], room, id('m2')));
    await ok(
      'my rooms',
      getDocs(query(collection(a, 'rooms'), where('people', 'array-contains', A))),
    );
    await deny(
      'track another user',
      getDocs(query(collection(c, 'rooms'), where('people', 'array-contains', A))),
    );
    await deny('admin read dm', getDocs(collection(c, room, 'messages')));
    await deny('admin read room', getDoc(doc(c, room)));
    await ok('dm participant', getDocs(collection(b, room, 'messages')));
    await deny('change members', send(c, C, [A, C], room, id('changed')));
    const recall = { text: '', photo: null, reply: '', recalled: true };
    await deny('recall others', updateDoc(doc(b, room, 'messages', msg), recall));
    await ok('recall own', updateDoc(doc(a, room, 'messages', msg), recall));
    await ok('class send', send(b, B, [], 'rooms/class'));
    await ok('class read', getDocs(collection(c, 'rooms/class/messages')));
    await deny('outsider class read', getDocs(collection(other, 'rooms/class/messages')));
    await ok('report', setDoc(doc(a, 'reports', 'a'), { by: A, at: ts(), post, text: 'test' }));
    await deny('member read reports', getDocs(collection(b, 'reports')));
    await ok('admin reports', getDocs(collection(c, 'reports')));
    const st = id('stk');
    await deny('stranger read stickers', getDocs(collection(other, 'stickers')));
    await deny('oversized sticker', setDoc(doc(a, 'stickers', st), { author: A, at: ts(), label: 'x', data: bytes(98305) }));
    await ok('create class sticker', setDoc(doc(a, 'stickers', st), { author: A, at: ts(), label: 'Hết cứu', data: bytes(1024) }));
    await ok('classmate read sticker', getDocs(collection(b, 'stickers')));
    await deny('classmate delete others sticker', deleteDoc(doc(b, 'stickers', st)));
    const sc = id('stkcm');
    batch = writeBatch(b);
    batch.set(doc(b, base, 'comments', sc), { author: B, text: '', sticker: 'custom:' + st, at: ts() });
    batch.set(doc(b, 'access', A, 'alerts', 'c'), alert(sc));
    await ok('comment custom sticker', batch.commit());
    await deny('comment missing custom sticker', setDoc(doc(b, base, 'comments', id('badcm')), { author: B, text: '', sticker: 'custom:' + id('nope'), at: ts() }));
    const sm = id('stkm');
    batch = writeBatch(b);
    batch.set(doc(b, 'rooms/class'), { people: [], author: B, last: sm, at: ts() });
    batch.set(doc(b, 'rooms/class/messages', sm), { author: B, at: ts(), text: '', photo: null, reply: '', recalled: false, sticker: 'builtin:meo:ok' });
    await ok('send builtin sticker message', batch.commit());
    await deny('recall sticker without clearing', updateDoc(doc(b, 'rooms/class/messages', sm), recall));
    await ok('recall sticker cleanly', updateDoc(doc(b, 'rooms/class/messages', sm), { ...recall, sticker: '' }));
    await ok('admin delete class sticker', deleteDoc(doc(c, 'stickers', st)));
    console.log('PASS:', count, 'Firestore access and data-integrity checks');
  } finally {
    await env.cleanup();
  }
}
run().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
