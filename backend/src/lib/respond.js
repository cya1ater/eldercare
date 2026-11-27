import { ApiError } from './errors.js';

export function sendOk(res, data, status = 200) {
  res.status(status).json({ code: 0, message: 'ok', data });
}

export function asyncHandler(handler) {
  return (req, res, next) => {
    Promise.resolve(handler(req, res, next)).catch(next);
  };
}

export function notFoundHandler(req, res, next) {
  next(new ApiError(404, 40400,
    `接口不存在：${req.method} ${req.originalUrl}。可用接口索引：GET /api，健康检查：GET /health`));
}

// Express 5 的错误处理中间件：统一返回 { code, message, details }
export function errorHandler(err, req, res, next) {
  if (res.headersSent) {
    return next(err);
  }
  if (err instanceof ApiError) {
    return res.status(err.status).json({
      code: err.code,
      message: err.message,
      details: err.details ?? undefined
    });
  }
  if (err?.type === 'entity.parse.failed') {
    return res.status(400).json({ code: 40001, message: '请求体不是合法 JSON' });
  }
  console.error('[error]', err);
  return res.status(500).json({ code: 50000, message: '服务器内部错误' });
}
