import 'dotenv/config';

function int(name, fallback) {
  const raw = process.env[name];
  if (raw === undefined || raw === '') return fallback;
  const value = Number.parseInt(raw, 10);
  return Number.isNaN(value) ? fallback : value;
}

function bool(name, fallback) {
  const raw = (process.env[name] ?? '').trim().toLowerCase();
  if (raw === '') return fallback;
  return raw === '1' || raw === 'true' || raw === 'yes' || raw === 'on';
}

const config = {
  env: process.env.NODE_ENV ?? 'development',
  host: process.env.HOST ?? '0.0.0.0',
  port: int('PORT', 8080),
  db: {
    host: process.env.DB_HOST ?? '127.0.0.1',
    port: int('DB_PORT', 3306),
    user: process.env.DB_USER ?? 'eldercare_app',
    password: process.env.DB_PASSWORD ?? '',
    database: process.env.DB_NAME ?? 'eldercare_db',
    connectionLimit: int('DB_CONNECTION_LIMIT', 10)
  },
  auth: {
    sessionTtlDays: int('SESSION_TTL_DAYS', 7),
    maxFails: int('LOGIN_MAX_FAILS', 5),
    lockSeconds: int('LOGIN_LOCK_SECONDS', 30),
    requireSmsCode: bool('REQUIRE_SMS_CODE', false),
    smsDevMode: bool('SMS_DEV_MODE', false),
    mockPasswordResetEnabled: bool('MOCK_PASSWORD_RESET_ENABLED', false),
    mockResetPeers: (process.env.MOCK_RESET_ALLOWED_PEERS??'127.0.0.1,::1').split(',').map(v=>v.trim()).filter(Boolean)
  },
  iotda: {
    enabled: bool('IOTDA_ENABLED', true),
    pollIntervalMs: Math.max(1000, int('IOTDA_POLL_INTERVAL_MS', 2000)),
    iamUrl: process.env.IOTDA_IAM_URL ?? 'https://iam.cn-east-3.myhuaweicloud.com/v3/auth/tokens',
    projectName: process.env.IOTDA_PROJECT_NAME ?? 'cn-east-3',
    endpoint: process.env.IOTDA_ENDPOINT ?? '',
    projectId: process.env.IOTDA_PROJECT_ID ?? '',
    instanceId: process.env.IOTDA_INSTANCE_ID ?? '',
    deviceId: process.env.IOTDA_DEVICE_ID ?? '',
    serviceId: process.env.IOTDA_SERVICE_ID ?? 'elder_care',
    iamUser: process.env.IOTDA_IAM_USER ?? '',
    iamPassword: process.env.IOTDA_IAM_PASSWORD ?? '',
    iamDomain: process.env.IOTDA_IAM_DOMAIN ?? ''
  },
  sensor: {
    heartbeatMs: int('SENSOR_READING_HEARTBEAT_MS', 60000),
    staleAfterMs: Math.max(10000, int('DEVICE_STALE_AFTER_MS', 120000)),
    retentionDays: int('SENSOR_RETENTION_DAYS', 30),
    pollLogRetentionDays: int('POLL_LOG_RETENTION_DAYS', 7)
  },
  alerts: {
    oneOpenPerKind: bool('ONE_OPEN_ALERT_PER_KIND', true)
  }
};

config.iotda.configured = Boolean(
  config.iotda.enabled &&
  config.iotda.endpoint &&
  config.iotda.projectId &&
  config.iotda.instanceId &&
  config.iotda.deviceId &&
  config.iotda.iamUser &&
  config.iotda.iamPassword &&
  config.iotda.iamDomain
);

export default config;
