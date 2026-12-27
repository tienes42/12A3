// Run from the project root with the Firebase CLI signed into the owning project.
const { readFileSync, writeFileSync, existsSync, mkdirSync } = require('node:fs');
const { randomBytes } = require('node:crypto');
const { alias, normalized, loginPassword, slip } = require('./login.cjs');
const path = require('node:path');
const { Client } = require('firebase-tools/lib/apiv2');
const { getGlobalDefaultAccount, setActiveAccount } = require('firebase-tools/lib/auth');
const { requireAuth } = require('firebase-tools/lib/requireAuth');
const root = path.join(__dirname, '../.private');
const project = JSON.parse(readFileSync(path.join(root, 'firebase.local.json'), 'utf8')).A3_PROJECT;
const idBase = '/v1/projects/' + project;
const db = 'projects/' + project + '/databases/(default)/documents';
const opts = { project, projectId: project, nonInteractive: true };
function check(value, msg) {
  if (!value) throw new Error(msg);
}
async function start() {
  const acc = getGlobalDefaultAccount();
  check(acc, 'Run firebase login first.');
  setActiveAccount(opts, acc);
  await requireAuth(opts, true);
}
async function call(host, method, path, body, queryParams) {
  const c = new Client({ urlPrefix: 'https://' + host + '.googleapis.com', auth: true });
  return (
    await c.request({
      method,
      path,
      body,
      queryParams,
      headers: { 'x-goog-user-project': project },
      skipLog: { body: true, resBody: true, queryParams: true },
    })
  ).body;
}
const users = async () =>
  (
    await call('identitytoolkit', 'GET', idBase + '/accounts:batchGet', undefined, {
      maxResults: 1000,
    })
  ).users || [];
const list = async (name) =>
  (await call('firestore', 'GET', '/v1/' + db + '/' + name, undefined, { pageSize: 100 }))
    .documents || [];
function insert(name, values) {
  const fields = {};
  for (const [k, v] of Object.entries(values)) {
    fields[k] =
      v === null
        ? { nullValue: null }
        : typeof v === 'boolean'
          ? { booleanValue: v }
          : typeof v === 'number'
            ? { integerValue: String(v) }
            : { stringValue: v };
  }
  return { update: { name: db + '/' + name, fields }, currentDocument: { exists: false } };
}
async function main() {
  const [target, idx] = process.argv.slice(2);
  const number = Number(idx);
  check(
    target === project && Number.isInteger(number) && number >= 1 && number <= 45,
    'Usage: node tools/provision.cjs PROJECT_ID ADMIN_ROW',
  );
  const lines = readFileSync(path.join(root, 'danh-sach.csv'), 'utf8')
    .replace(/^\uFEFF/, '')
    .trim()
    .split(/\r?\n/);
  check(lines.shift() === 'STT,SBD,HoTen' && lines.length === 45, 'Need 45 rows of STT,SBD,HoTen');
  const rows = lines.map((line, i) => {
    const [index, sbd, name] = line.split(',').map((x) => x.trim());
    check(
      Number(index) === i + 1 && /^\d{8}$/.test(sbd) && normalized(name).length > 2,
      'Check row ' + (i + 1),
    );
    return {
      index: Number(index),
      sbd,
      name,
      email: alias(name, sbd),
      admin: Number(index) === number,
    };
  });
  check(new Set(rows.map((r) => r.sbd)).size === 45, 'Duplicate candidate numbers');
  await start();
  const config = await call('identitytoolkit', 'GET', '/admin/v2/projects/' + project + '/config');
  check(
    config.client?.permissions?.disabledUserSignup &&
      config.client?.permissions?.disabledUserDeletion &&
      config.signIn?.email?.enabled,
    'First lock down client registration and deletion, then enable email/password.',
  );
  const [current, accounts, directory, classes] = await Promise.all([
    users(),
    list('access'),
    list('members'),
    list('classes'),
  ]);
  const file = path.join(root, 'accounts.local.json');
  if (!existsSync(file)) {
    check(
      !current.length && !accounts.length && !directory.length && !classes.length,
      'Not an empty project. Restore local account mapping.',
    );
    const data = rows.map((r) => ({ ...r, uid: 'a' + randomBytes(14).toString('hex') }));
    writeFileSync(file, JSON.stringify(data, null, 2), { flag: 'wx', mode: 0o600 });
  }
  const all = JSON.parse(readFileSync(file, 'utf8'));
  check(
    all.length === 45 &&
      all.every(
        (r, i) =>
          r.email === rows[i].email &&
          r.admin === rows[i].admin &&
          r.name === rows[i].name &&
          r.sbd === rows[i].sbd &&
          r.index === rows[i].index &&
          !Object.hasOwn(r, 'code'),
      ),
    'Mapping differs. No automatic changes allowed.',
  );
  check(
    current.every((u) => all.some((r) => u.localId === r.uid && u.email === r.email)),
    'Unexpected accounts. Review manually.',
  );
  for (const group of [accounts, directory])
    check(
      group.every((d) =>
        all.some((r) => d.name.endsWith('/' + r.uid) && d.fields.admin?.booleanValue === r.admin),
      ),
      'Unexpected membership or roles.',
    );
  console.log('Verified roster. Existing sign-ins:', current.length);
  const todo = all.filter((r) => !current.some((u) => u.localId === r.uid));
  const create = async (r) => {
    const res = await call('identitytoolkit', 'POST', idBase + '/accounts', {
      localId: r.uid,
      email: r.email,
      password: loginPassword(r.name, r.sbd),
    });
    check(res.localId === r.uid, 'Server returned a different uid, review configuration.');
  };
  if (todo.length) await create(todo.shift());
  while (todo.length) await Promise.all(todo.splice(0, 4).map(create));
  const after = await users();
  check(
    after.length === 45 &&
      all.every((r) =>
        after.some((u) => u.localId === r.uid && u.email === r.email && !u.disabled),
      ),
    'Incomplete account setup',
  );
  const writes = [];
  for (const { uid, index, name, admin } of all) {
    if (!accounts.some((d) => d.name.endsWith('/' + uid)))
      writes.push(insert('access/' + uid, { admin, enabled: true }));
    if (!directory.some((d) => d.name.endsWith('/' + uid)))
      writes.push(insert('members/' + uid, { name, admin, number: index, avatar: null, bio: '' }));
  }
  if (!classes.some((d) => d.name.endsWith('/main')))
    writes.push(insert('classes/main', { exam: '2027-06-11', provisional: true, pin: '' }));
  if (writes.length) await call('firestore', 'POST', '/v1/' + db + ':commit', { writes });
  const access = await list('access'),
    people = await list('members');
  check(
    access.length === 45 &&
      people.length === 45 &&
      all.every(
        (r) =>
          access.some(
            (d) =>
              d.name.endsWith('/' + r.uid) &&
              d.fields.enabled.booleanValue &&
              d.fields.admin.booleanValue === r.admin,
          ) &&
          people.some(
            (d) =>
              d.name.endsWith('/' + r.uid) &&
              d.fields.name.stringValue === r.name &&
              Number(d.fields.number.integerValue) === r.index &&
              d.fields.admin.booleanValue === r.admin,
          ),
      ),
    'Directory verification failed',
  );
  const cards = path.join(root, 'phieu-rieng');
  mkdirSync(cards, { recursive: true, mode: 0o700 });
  for (const r of all) {
    const dest = path.join(cards, String(r.index).padStart(2, '0') + '.txt');
    if (!existsSync(dest)) writeFileSync(dest, slip(r), { flag: 'wx', mode: 0o600 });
  }
  console.log(
    'Verified 45 active accounts, 45 profiles, one admin at row',
    number,
    '| New documents:',
    writes.length,
  );
}
module.exports = { alias, normalized, start, call, users, list, project, db };
if (require.main === module)
  main().catch((e) => {
    if (e.status || e.context)
      console.error(
        'Admin API refused request:',
        e.status,
        e.context?.body?.error?.message?.split(' ')[0] || 'see Console',
      );
    else console.error(e.name, e.message?.slice(0, 110));
    process.exitCode = 1;
  });
