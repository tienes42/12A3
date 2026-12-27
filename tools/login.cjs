// Keep in sync with mobile/lib/core.dart. No per-user secret or class list in the client.
const { createHash } = require('node:crypto');

function normalized(s) {
  return s
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/[^a-z0-9]/g, '');
}

function pair(name, number) {
  const fullName = normalized(name);
  if (fullName.length < 3 || typeof number !== 'string' || !/^\d{8}$/.test(number.trim())) {
    throw new Error('Expected a full name and an eight-digit SBD.');
  }
  return fullName + '|' + number.trim();
}

const digest = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
function alias(name, number) {
  return digest(pair(name, number)).slice(0, 48) + '@login.a3.invalid';
}

// Independent encoding for Firebase Auth. It adds no secrecy beyond the input pair.
function loginPassword(name, number) {
  return digest('a3/sign-in/v2|' + pair(name, number));
}

function slip(row) {
  return [
    'A3 • 12A3',
    'Họ tên: ' + row.name,
    'Số báo danh: ' + row.sbd,
    '',
    'Mở A3, nhập họ tên và đủ 8 chữ số báo danh, rồi nhấn “Vào lớp”.',
    'Bạn có thể gõ họ tên không dấu. Giữ kín số báo danh của bạn.',
    '',
  ].join('\r\n');
}

module.exports = { normalized, alias, loginPassword, slip };
