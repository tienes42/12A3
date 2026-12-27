const test = require('node:test');
const assert = require('node:assert/strict');
const { alias, loginPassword, slip } = require('./login.cjs');

test('App and provisioner use the same Vietnamese normalization and retain zeroes', () => {
  const email = '0c3b43174a3d03ca78f461f67ab17be5c9ad036599d1882f@login.a3.invalid';
  const password = '4cf7da3a610c8441e9a9cd19d54f577e1410232c9dfee7a598d31df9f4b90baa';
  for (const name of ['  Đặng  Thùy ANH ', 'Dang Thuy Anh', 'Đặng Thùy Anh'.normalize('NFD')]) {
    assert.equal(alias(name, '00000007'), email);
    assert.equal(loginPassword(name, '00000007'), password);
    assert.notEqual(loginPassword(name, '00000008'), password);
    assert.notEqual(alias(name, '00000008'), email);
  }
  assert.notEqual(loginPassword('Dang Thuy', '00000007'), password);
  assert.notEqual(alias('Dang Thuy', '00000007'), email);
});

test('Missing, truncated and nonnumeric inputs are rejected', () => {
  for (const [name, sbd] of [
    ['', '00000007'],
    ['Bạn Thử', '7'],
    ['Bạn Thử', 7],
    ['Bạn Thử', '12345678a'],
    ['Bạn Thử', '00000000x'],
    ['Bạn Thử', '123456789'],
  ]) {
    assert.throws(() => alias(name, sbd));
    assert.throws(() => loginPassword(name, sbd));
  }
});

test('Personal instructions only include the corresponding name and number', () => {
  const row = { name: 'Bạn Thử', sbd: '00000007', uid: 'internal-value', admin: true };
  const note = slip(row);
  assert.match(note, /Bạn Thử/);
  assert.match(note, /00000007/);
  assert.doesNotMatch(note, /internal-value|admin|@login|mã riêng/i);
  assert.ok(!note.includes(loginPassword(row.name, row.sbd)));
});
