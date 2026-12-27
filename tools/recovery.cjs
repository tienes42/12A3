// Local operator only. No user password is requested, logged or written to disk.
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { createInterface } = require('node:readline/promises');
const { stdin, stdout } = require('node:process');
const { loginPassword, alias } = require('./login.cjs');

function check(value, msg) {
  if (!value) throw new Error(msg);
}
function locate(rows, index, users, access) {
  check(Number.isInteger(index) && index >= 1 && index <= 45, 'STT phải từ 1 đến 45.');
  const row = rows.find((r) => r.index === index);
  check(rows.length === 45 && row && row.email === alias(row.name, row.sbd),
    'Thiếu hoặc sai thông tin đối chiếu cục bộ.');
  const user = users.find((u) => u.localId === row.uid);
  const doc = access.find((d) => d.name.endsWith('/access/' + row.uid));
  check(user?.email === row.email && doc?.fields?.admin?.booleanValue === row.admin &&
    typeof doc?.fields?.enabled?.booleanValue === 'boolean' && !!doc.updateTime,
    'Dữ liệu Firebase chưa khớp. Không thay đổi tài khoản.');
  return { row, user, doc };
}
function writes(doc, reset) {
  return [{
    update: {
      name: doc.name,
      fields: { enabled: { booleanValue: reset } },
    },
    updateMask: { fieldPaths: reset ? ['enabled', 'passwordSetAt'] : ['enabled'] },
    ...(reset ? { updateTransforms: [{ fieldPath: 'resetAt', setToServerValue: 'REQUEST_TIME' }] } : {}),
    currentDocument: { updateTime: doc.updateTime },
  }];
}
async function perform(api, item, action) {
  const { row, doc } = item;
  check(['khoa','dat-lai'].includes(action), 'Thao tác sai.');
  check(doc.name === api.db + '/access/' + row.uid, 'Sai dự án.');
  const commit = (doc, reset) => api.call('firestore','POST','/v1/' + api.db + ':commit',
    { writes: writes(doc, reset) });
  // Block live reads before changing the credential. If the update fails,
  // keep the account blocked and let the operator inspect, then retry.
  const locked = await commit(doc, false);
  const stamp = locked?.writeResults?.[0]?.updateTime;
  check(stamp, 'Chưa xác nhận được thao tác khóa.');
  const reset = action === 'dat-lai';
  const auth = await api.call('identitytoolkit','POST','/v1/projects/' + api.project + '/accounts:update', {
    localId: row.uid,
    disableUser: !reset,
    ...(reset ? {password: loginPassword(row.name, row.sbd)} : {}),
    validSince: String(Math.floor(Date.now()/1000)),
  });
  check(auth?.localId === row.uid, 'Không xác nhận được tài khoản.');
  if (reset) await commit({name:doc.name, updateTime:stamp}, true);
}
async function main() {
  const api = require('./provision.cjs');
  const rows = JSON.parse(readFileSync(path.join(__dirname,'../.private/accounts.local.json'),'utf8'));
  const read = async (index) => {
    const [users, access] = await Promise.all([api.users(), api.list('access')]);
    return locate(rows,index,users,access);
  };
  const dry = process.argv[2] === '--check';
  if (dry) {
    await api.start();
    const [users, access] = await Promise.all([api.users(), api.list('access')]);
    for (let i=1; i<=45; i++) locate(rows,i,users,access);
    console.log('Đã đối chiếu 45 tài khoản. Kiểm tra chỉ đọc.');
    return;
  }
  check(stdin.isTTY && stdout.isTTY, 'Cần chạy trực tiếp trong Terminal.');
  const input=createInterface({input:stdin,output:stdout});
  try {
    console.log('A3 • Khóa hoặc đặt lại tài khoản trên máy quản lý.');
    console.log('Chỉ đặt lại khi đã xác nhận trực tiếp đúng bạn và bạn đó đang sẵn sàng đặt mật khẩu mới.');
    console.log('Nhấn Enter để hủy ở bất cứ câu hỏi nào.');
    const value=(await input.question('Số thứ tự trong lớp (1–45, không nhập SBD) > ')).trim();
    if (!/^\d{1,2}$/.test(value)) return;
    const index=Number(value);
    await api.start();
    const item=await read(index);
    console.log('STT', index, '•', item.row.name, item.row.admin ? '• QUẢN TRỊ' : '');
    console.log('khoa   = dừng đăng nhập và truy cập dữ liệu.');
    console.log('dat-lai = bỏ mật khẩu hiện tại, mở lại bước đặt lần đầu bằng tên và SBD.');
    const action=(await input.question('Chọn khoa hoặc dat-lai > ')).trim();
    if (!['khoa','dat-lai'].includes(action)) return;
    const phrase=action.toUpperCase() + ' ' + index;
    if (await input.question('Gõ ' + phrase + ' để xác nhận > ') !== phrase) return;
    await perform(api,item,action);
    const after=await read(index);
    const disabled=action==='khoa';
    check(Boolean(after.user.disabled)===disabled && after.doc.fields.enabled.booleanValue===!disabled &&
        (disabled || (!after.doc.fields.passwordSetAt && !!after.doc.fields.resetAt?.timestampValue)),
      'Vui lòng kiểm tra lại trạng thái trước khi sử dụng.');
    console.log(disabled ? 'Đã khóa.' : 'Đã đặt lại. Hãy mở A3 ngay, chọn Lần đầu vào lớp và tự đặt mật khẩu mới.');
  } finally { input.close(); }
}
module.exports={locate,writes,perform};
if (require.main===module) main().catch((e)=>{
  if (e.status || e.context) console.error('Firebase từ chối thao tác. Hãy kiểm tra lại quyền và trạng thái khóa.');
  else console.error('Chưa hoàn tất.', e.message?.split('\n')[0]?.slice(0,130));
  process.exitCode=1;
});
