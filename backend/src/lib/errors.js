export class ApiError extends Error {
  constructor(status, code, message, details = undefined) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
    this.details = details;
  }

  static badRequest(message, code = 40000, details) {
    return new ApiError(400, code, message, details);
  }

  static unauthorized(message = '登录状态已失效，请重新登录', code = 40100) {
    return new ApiError(401, code, message);
  }

  static forbidden(message = '当前身份组无权执行该操作', code = 40300) {
    return new ApiError(403, code, message);
  }

  static notFound(message = '资源不存在', code = 40400) {
    return new ApiError(404, code, message);
  }

  static conflict(message, code = 40900, details) {
    return new ApiError(409, code, message, details);
  }

  static tooManyRequests(message, code = 42900) {
    return new ApiError(429, code, message);
  }

  static upstream(message, code = 50200, details) {
    return new ApiError(502, code, message, details);
  }
}
