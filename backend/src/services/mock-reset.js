import crypto from 'node:crypto';
import config from '../config.js';
import { ApiError } from '../lib/errors.js';

export function trustedLocalOrigin(origin){
  return !origin||['http://127.0.0.1:'+config.port,'http://localhost:'+config.port,'http://[::1]:'+config.port].includes(origin);
}
export function requireMockReset(req){
  const address=(req.socket.remoteAddress??'').replace(/^::ffff:/,'');
  if(config.env==='production'||!config.auth.mockPasswordResetEnabled||!config.auth.mockResetPeers.includes(address)||!trustedLocalOrigin(req.headers.origin))throw ApiError.forbidden('本地模拟验证码仅在已启用的本机开发环境使用');
}
export class MockResetCodes {
  constructor(now=()=>Date.now()){this.now=now;this.codes=new Map();this.sent=new Map();this.peers=new Map();}
  issue(user,purpose,peer){
    const now=this.now();
    for(const [k,v] of this.codes)if(v.expiresAt<=now)this.codes.delete(k);
    for(const [k,v] of this.sent)if(now-v>60000)this.sent.delete(k);
    for(const [k,v] of this.peers)if(now-v.at>=3600000)this.peers.delete(k);
    const key=purpose+':'+user.user_id,last=this.sent.get(key);
    if(last!==undefined&&now-last<60000)throw ApiError.tooManyRequests('请等待60秒后重新获取验证码');
    const limit=this.peers.get(peer)??{at:now,count:0};
    if(limit.count>=30||this.codes.size>=5000)throw ApiError.tooManyRequests('验证码请求过多，请稍后重试');
    limit.count++;this.peers.set(peer,limit);
    const code=String(crypto.randomInt(100000,1000000));
    this.codes.set(key,{code,expiresAt:now+300000,hash:user.password_hash,phone:user.phone_number,attempts:0});this.sent.set(key,now);
    return {sent:true,devCode:code,delivery:'MOCK',expiresInSeconds:300,retryAfterSeconds:60};
  }
  consume(user,purpose,code){
    const key=purpose+':'+user.user_id,item=this.codes.get(key);
    if(!item||item.expiresAt<=this.now()||item.hash!==user.password_hash||item.phone!==user.phone_number){this.codes.delete(key);throw ApiError.badRequest('验证码不正确或已过期');}
    item.attempts++;
    if(item.code!==code){if(item.attempts>=5)this.codes.delete(key);throw ApiError.badRequest('验证码不正确或已过期');}
    this.codes.delete(key);
  }
}
export const mockResetCodes=new MockResetCodes();
