import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import { hashPassword } from '../src/lib/auth.js';
import { query,queryOne,closePool,withTransaction } from '../src/db.js';
import { listElders,listUsers,createElder,setUserAccess } from '../src/services/admin.js';
async function saveCredentials(file,data) {
  const resolved=path.join(await fs.realpath(path.dirname(path.resolve(file))),path.basename(file));
  const workspace=await fs.realpath(fileURLToPath(new URL('../../',import.meta.url)));
  const relative=path.relative(workspace,resolved);
  if(!relative.startsWith('..')&&!path.isAbsolute(relative))throw new Error('凭据文件必须保存在仓库外');
  await fs.writeFile(resolved,JSON.stringify(data,null,2),{flag:'wx',mode:0o600});
  try {
    if(process.platform==='win32')execFileSync('icacls',[resolved,'/inheritance:r','/grant:r',`${process.env.USERDOMAIN}\\${process.env.USERNAME}:(F)`],{stdio:'ignore',windowsHide:true});
  }catch(error){await fs.unlink(resolved);throw error;}
  return resolved;
}
async function withPrivateCredentials(file,data,work) {
  const resolved=await saveCredentials(file,data);
  let readyToCommit=false;
  try {await withTransaction(async c=>{await work(c);readyToCommit=true;});}
  catch(error){
    if(!readyToCommit)await fs.unlink(resolved);
    else console.error('数据库提交状态未确认，私有凭据文件已保留，请先核验登录结果');
    throw error;
  }
}
const [command,...args]=process.argv.slice(2);
const options={};for(let i=0;i<args.length;i+=2)options[args[i].replace(/^--/,'')]=args[i+1];
try {
  if(command==='bootstrap') {
    const id=Number(options['user-id']);
    if(!Number.isSafeInteger(id)||id<1)throw new Error('指定 --user-id');
    const credentialsFile=options['credentials-file'];
    if(!credentialsFile)throw new Error('bootstrap 需要 --credentials-file 指向仓库外的私有本机文件');
    const relative=path.relative(fileURLToPath(new URL('../../',import.meta.url)),path.resolve(credentialsFile));
    if(!relative.startsWith('..')&&!path.isAbsolute(relative))throw new Error('凭据文件必须保存在仓库外');
    const password=crypto.randomBytes(24).toString('base64url');
    const user=await queryOne('SELECT account_name,status FROM users WHERE user_id=?',[id]);
    if(!user)throw new Error('账号不存在');
    if(user.status!=='ACTIVE')throw new Error('目标账号必须有效（ACTIVE），不能初始化禁用账号');
    if(await queryOne("SELECT user_id FROM users WHERE role_code='ADMIN' AND status='ACTIVE' LIMIT 1"))throw new Error('有效管理员已存在，请使用管理网页授权');
    await withPrivateCredentials(credentialsFile,{accountName:user.account_name,password},async c=>{
      const [existing]=await c.query("SELECT user_id FROM users WHERE role_code='ADMIN' AND status='ACTIVE' FOR UPDATE");
      if(existing.length)throw new Error('管理员已存在，请使用管理网页授权');
      const [users]=await c.execute("SELECT user_id FROM users WHERE user_id=? AND status='ACTIVE' FOR UPDATE",[id]);
      if(!users.length)throw new Error('账号不存在或已禁用');
      await c.execute("UPDATE users SET role_code='ADMIN',requested_role_code='ADMIN',is_demo=0,password_hash=?,binding_status=IF(elder_id IS NULL,'PENDING','APPROVED') WHERE user_id=?",[hashPassword(password),id]);
      await c.execute('UPDATE user_sessions SET revoked_at=NOW(3) WHERE user_id=?',[id]);
      await c.execute("INSERT INTO admin_audit(action,target_id) VALUES ('LOCAL_BOOTSTRAP_ADMIN',?)",[id]);
    });
    console.log('管理员已初始化');
  } else if(command==='reset-password') {
    const id=Number(options['user-id']),file=options['credentials-file'];
    if(!Number.isSafeInteger(id)||id<1||!file)throw new Error('指定 --user-id 和仓库外 --credentials-file');
    const relative=path.relative(fileURLToPath(new URL('../../',import.meta.url)),path.resolve(file));
    if(!relative.startsWith('..')&&!path.isAbsolute(relative))throw new Error('凭据文件必须保存在仓库外');
    const user=await queryOne('SELECT account_name FROM users WHERE user_id=?',[id]);
    if(!user)throw new Error('账号不存在');
    const password=crypto.randomBytes(24).toString('base64url');
    await withPrivateCredentials(file,{accountName:user.account_name,password},async c=>{
      const [users]=await c.execute('SELECT user_id FROM users WHERE user_id=? FOR UPDATE',[id]);
      if(!users.length)throw new Error('账号已不存在');
      await c.execute("UPDATE users SET requested_role_code=COALESCE(requested_role_code,role_code),role_code=IF(is_demo=1,'OTHER',role_code),binding_status=IF(is_demo=1,'PENDING',binding_status),password_hash=?,is_demo=0 WHERE user_id=?",[hashPassword(password),id]);
      await c.execute('UPDATE user_sessions SET revoked_at=NOW(3) WHERE user_id=?',[id]);
      await c.execute("INSERT INTO admin_audit(action,target_id) VALUES ('LOCAL_RESET_PASSWORD',?)",[id]);
    });
    console.log('密码已重置并撤销旧会话；新凭据仅存于指定本机文件');
  } else if(command==='elders') console.log(JSON.stringify(await listElders(),null,2));
  else if(command==='users') console.log(JSON.stringify(await listUsers(),null,2));
  else if(command==='add-elder') console.log(await createElder({elderName:options.name,elderAge:options.age,address:options.address,homeId:options['home-id']},null));
  else if(command==='approve') console.log(await setUserAccess(Number(options['user-id']),{elderId:Number(options['elder-id']),roleCode:options.role},null));
  else console.log('命令: bootstrap --user-id ID | elders | users | add-elder --name 姓名 --age 年龄 --address 地址 [--home-id 居所ID] | approve --user-id ID --elder-id ID --role KINSMAN');
} catch(err) {console.error(err.message);process.exitCode=1;} finally {await closePool();}
