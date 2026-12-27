// Tests a full lock + reset of a sample account with both local emulators.
// Run after tools/emulator.cjs and before interacting with the demo manually.
const test = require('node:test');
const assert = require('node:assert/strict');
const { loginPassword, alias } = require('./login.cjs');
const { perform } = require('./recovery.cjs');
const project = 'demo-lop12a3';
const db = 'projects/' + project + '/databases/(default)/documents';
const base = {
  firestore: 'http://127.0.0.1:8180',
  identitytoolkit: 'http://127.0.0.1:9099/identitytoolkit.googleapis.com',
};
async function call(service, method, path, body) {
  assert.ok(base[service] && path.startsWith('/v1/'));
  const response = await fetch(base[service] + path, {
    method,
    headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  if (!response.ok) throw Error(service + ' ' + response.status);
  return response.json();
}
const login = async (email,password) => {
  const resp = await fetch(base.identitytoolkit + '/v1/accounts:signInWithPassword?key=demo-only-key', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({email,password,returnSecureToken:true}),
  });
  if (!resp.ok) throw Error((await resp.json()).error.message);
  return (await resp.json()).localId;
};
test('Local operator can lock and restore only the selected member',async () => {
  const name = 'Thành Viên Hai', sbd = '00000001', email = alias(name,sbd);
  const password = loginPassword(name,sbd);
  const row = {name,sbd,email,uid:await login(email,password),index:2,admin:false};
  const read = () => call('firestore','GET','/v1/'+db+'/access/'+row.uid);
  const api={call,project,db};
  await call('firestore','POST','/v1/'+db+':commit',{writes:[{
    update: {name:db+'/access/'+row.uid,fields:{passwordSetAt:{timestampValue:new Date().toISOString()}}},
    updateMask:{fieldPaths:['passwordSetAt']},
  }]});
  const doc=await read();
  assert.ok(doc.fields.passwordSetAt);
  await assert.rejects(perform(api,{row,doc},'invalid'));
  await perform(api,{row,doc},'khoa');
  const locked=await read();
  assert.equal(locked.fields.enabled.booleanValue,false);
  await assert.rejects(login(email,password),/USER_DISABLED/);
  await assert.rejects(perform(api,{row,doc},'dat-lai'));
  await perform(api,{row,doc:locked},'dat-lai');
  const active=await read();
  assert.equal(active.fields.enabled.booleanValue,true);
  assert.equal(active.fields.admin.booleanValue,false);
  assert.equal(active.fields.passwordSetAt,undefined);
  assert.ok(active.fields.resetAt.timestampValue);
  assert.equal(await login(email,password),row.uid);
});
