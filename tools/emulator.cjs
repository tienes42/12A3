// Only talks to the loopback Firebase emulators. Deliberately independent of the real class roster.
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { alias, loginPassword } = require('./login.cjs');
const { initializeTestEnvironment } = require('@firebase/rules-unit-testing');
const { doc, writeBatch, Timestamp, Bytes } = require('firebase/firestore');
const projectId = 'demo-lop12a3';
const authHost = 'http://127.0.0.1:9099';
const names = ['Bạn Thử Nghiệm', 'Thành Viên Hai', 'Quản Trị Thử'];
async function seed() {
  const env = await initializeTestEnvironment({
    projectId,
    firestore: {
      host: '127.0.0.1',
      port: 8180,
      rules: readFileSync(join(__dirname, '../firestore.rules'), 'utf8'),
    },
  });
  try {
    const reset = await fetch(authHost + '/emulator/v1/projects/' + projectId + '/accounts', {
      method: 'DELETE',
    });
    if (!reset.ok) throw new Error('Cannot reset Auth emulator');
    await env.clearFirestore();
    const accounts = await Promise.all(
      names.map(async (name, i) => {
        const number = String(i).padStart(8, '0');
        const res = await fetch(
          authHost + '/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-only-key',
          {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              email: alias(name, number),
              password: loginPassword(name, number),
              returnSecureToken: true,
            }),
          },
        );
        const record = await res.json();
        if (!res.ok || !record.localId) throw new Error('Emulator failed to seed test login ' + i);
        return record.localId;
      }),
    );
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const batch = writeBatch(db);
      for (let i = 0; i < 45; i++) {
        const uid = accounts[i] ?? 'localUser' + i;
        batch.set(doc(db, 'members', uid), {
          number: i + 1,
          name: names[i] ?? 'Bạn lớp thử ' + String(i + 1),
          bio: '',
          avatar: null,
          admin: i === 2,
        });
        batch.set(doc(db, 'access', uid), { enabled: true, admin: i === 2 });
      }
      batch.set(doc(db, 'classes/main'), { exam: '2027-06-11', provisional: true, pin: '' });
      const video = process.argv.find((a) => a.startsWith('--video='));
      if (video) {
        const bytes = readFileSync(video.slice(8));
        const size = 768 * 1024,
          files = Math.ceil(bytes.length / size);
        if (files < 1 || files > 6) throw new Error('Use a short MP4 file of 4.5 MiB or less.');
        const ref = doc(db, 'posts', 'LocalClipForTests001');
        batch.set(ref, {
          kind: 'clip',
          author: accounts[1],
          text: 'Video kiểm tra phát lại',
          when: '',
          at: Timestamp.now(),
          hearts: {},
          files,
          thumb: null,
          hasPhoto: false,
        });
        for (let i = 0; i < files; i++)
          batch.set(doc(ref, 'media', String(i)), {
            index: i,
            data: Bytes.fromUint8Array(bytes.subarray(size * i, size * (i + 1))),
          });
      }
      await batch.commit();
    });
    console.log('Ready: local Firebase only, 3 test logins, 45 profiles.');
  } finally {
    await env.cleanup();
  }
}
seed().catch((e) => {
  console.error(e.message);
  process.exitCode = 1;
});
