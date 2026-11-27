import { ApiError } from './errors.js';

export const PHONE_REGEX = /^1[3-9]\d{9}$/;
export const RELATION_REGEX = /^[\u4e00-\u9fa5\u3000-\u303f\uff00-\uffef]+$/;
export const TOPICS = ['share', 'help', 'notice'];

export function asString(value) {
  return typeof value === 'string' ? value.trim() : '';
}

export function requireString(value, field, min, max) {
  const text = asString(value);
  if (text.length < min || text.length > max) {
    throw ApiError.badRequest(`${field}长度需在 ${min}-${max} 之间`, 40001, { field });
  }
  return text;
}

export function optionalString(value, field, max) {
  const text = asString(value);
  if (text.length > max) {
    throw ApiError.badRequest(`${field}长度不能超过 ${max}`, 40001, { field });
  }
  return text;
}

export function validateAccountName(value) {
  const text = requireString(value, '账户名', 4, 20);
  if (/\s/.test(text)) {
    throw ApiError.badRequest('账户名不能包含空格', 40001, { field: 'accountName' });
  }
  return text;
}

export function validatePhone(value) {
  const text = asString(value);
  if (!PHONE_REGEX.test(text)) {
    throw ApiError.badRequest('手机号格式不正确，请检查', 40002, { field: 'phoneNumber' });
  }
  return text;
}

export function validatePassword(value) {
  const text = typeof value === 'string' ? value : '';
  if (text.length < 6) {
    throw ApiError.badRequest('密码最少 6 位', 40003, { field: 'password' });
  }
  if (text.length > 64) {
    throw ApiError.badRequest('密码不能超过 64 位', 40003, { field: 'password' });
  }
  return text;
}

export function validateRelation(value) {
  const text = requireString(value, '与老人的关系', 1, 12);
  if (!RELATION_REGEX.test(text)) {
    throw ApiError.badRequest('仅支持汉字与中文标点，如：女儿、老伴', 40001, { field: 'relation' });
  }
  return text;
}

export function validateCode(value) {
  const text = asString(value);
  if (!/^\d{6}$/.test(text)) {
    throw ApiError.badRequest('验证码为 6 位数字', 40004, { field: 'smsCode' });
  }
  return text;
}

export function validateTopic(value, allowNotice) {
  const topic = asString(value) || 'share';
  if (!TOPICS.includes(topic)) {
    throw ApiError.badRequest('话题类型仅支持 share/help/notice', 40005, { field: 'topicKind' });
  }
  if (topic === 'notice' && !allowNotice) {
    throw ApiError.forbidden('仅社区网格员、物业可以发布社区公告/服务通知');
  }
  return topic;
}

export function maskPhone(phone) {
  const text = asString(phone);
  if (text.length < 7) return text;
  return `${text.slice(0, 3)}****${text.slice(-4)}`;
}

export function parsePaging(query, defaultSize = 20, maxSize = 100) {
  const page = Math.max(1, Number.parseInt(query.page ?? '1', 10) || 1);
  const pageSize = Math.min(maxSize, Math.max(1, Number.parseInt(query.pageSize ?? String(defaultSize), 10) || defaultSize));
  return { page, pageSize, offset: (page - 1) * pageSize };
}
