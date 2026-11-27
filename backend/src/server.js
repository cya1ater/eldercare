import express from 'express';
import cors from 'cors';
import { trustedLocalOrigin } from './services/mock-reset.js';
import config from './config.js';
import adminRouter from './routes/admin.js';
import { fileURLToPath } from 'node:url';
import { closePool, ping } from './db.js';
import { errorHandler, notFoundHandler } from './lib/respond.js';
import authRouter from './routes/auth.js';
import rolesRouter from './routes/roles.js';
import communityRouter from './routes/community.js';
import alertsRouter from './routes/alerts.js';
import notificationsRouter from './routes/notifications.js';
import sensorsRouter from './routes/sensors.js';
import devicesRouter from './routes/devices.js';
import contactsRouter from './routes/contacts.js';
import statsRouter from './routes/stats.js';
import profileRouter from './routes/profile.js';
import { cleanupRetention, getIotStatus, startPoller, stopPoller } from './services/ingest.js';

const app = express();
app.disable('x-powered-by');
app.set('trust proxy', false);
app.use(cors({ origin:(origin,callback)=>callback(null,trustedLocalOrigin(origin)) }));
app.use(express.json({ limit: '1mb' }));

app.use((req, res, next) => {
  const startedAt = Date.now();
  const requestPath=req.path;
  res.on('finish', () => {
    if (req.path === '/health' || req.path === '/api/health') return;
    console.log(`[http] ${req.method} ${requestPath} -> ${res.statusCode} ${Date.now() - startedAt}ms`);
  });
  next();
});

app.get('/', (req, res) => {
  res.json({
    code: 0,
    message: 'ok',
    data: {
      service: 'eldercare-backend',
      status: 'up',
      hint: '后端已运行。接口索引请访问 /api，健康检查请访问 /health',
      endpoints: {
        health: '/health',
        apiIndex: '/api',
        login: 'POST /api/auth/login',
        register: 'POST /api/auth/register',
        community: '/api/community/posts',
        alerts: '/api/alerts',
        sensors: '/api/sensors/latest',
        devices: '/api/devices',
        stats: '/api/stats/overview'
      }
    }
  });
});

app.get('/health', async (req, res) => {
  try {
    const info = await ping();
    res.json({
      code: 0,
      message: 'ok',
      data: {
        service: 'eldercare-backend',
        status: 'up',
        env: config.env,
        db: { connected: true, version: info.version, now: info.now },
        iot: getIotStatus()
      }
    });
  } catch (err) {
    res.status(503).json({ code: 50300, message: `数据库不可用：${err.message}` });
  }
});

app.get('/api/health', (req, res) => {
  res.json({ code: 0, message: 'ok', data: { status: 'up' } });
});

app.get('/api', (req, res) => {
  res.json({
    code: 0,
    message: 'ok',
    data: {
      name: '独居老人居家安全监测系统后端',
      version: '1.0.0',
      modules: {
        auth: '/api/auth（注册/登录/会话/找回密码）',
        roles: '/api/roles（身份组与权限矩阵）',
        community: '/api/community（帖子/评论/点赞）',
        alerts: '/api/alerts（预警列表/详情/确认/处置/解除）',
        sensors: '/api/sensors（云端快照/历史/活动/门窗事件）',
        devices: '/api/devices（共享传感器台账）',
        contacts: '/api/contacts（紧急联系人）',
        stats: '/api/stats（周报/月报/首页概览）',
        profile: '/api/profile（我的资料/老人档案/家庭住址）'
      }
    }
  });
});

app.use('/api/admin', adminRouter);
app.use('/admin', express.static(fileURLToPath(new URL('../admin/', import.meta.url)), { index: 'index.html' }));
app.use('/api/auth', authRouter);
app.use('/api/roles', rolesRouter);
app.use('/api/community', communityRouter);
app.use('/api/alerts', alertsRouter);
app.use('/api/notifications', notificationsRouter);
app.use('/api/sensors', sensorsRouter);
app.use('/api/devices', devicesRouter);
app.use('/api/contacts', contactsRouter);
app.use('/api/stats', statsRouter);
app.use('/api/profile', profileRouter);

app.use(notFoundHandler);
app.use(errorHandler);

let httpServer = null;
let retentionTimer = null;

async function bootstrap() {
  const info = await ping();
  console.log(`[db] 连接成功：${config.db.user}@${config.db.host}:${config.db.port}/${config.db.database}（MySQL ${info.version}）`);
  startPoller();
  cleanupRetention().catch((err) => console.error('[retention] 初始化清理失败:', err.message));
  retentionTimer = setInterval(() => {
    cleanupRetention().catch((err) => console.error('[retention] 定时清理失败:', err.message));
  }, 60 * 60 * 1000);

  httpServer = app.listen(config.port, config.host, () => {
    console.log(`[http] 后端已启动：http://${config.host}:${config.port}`);
    console.log(`[http] 健康检查：http://127.0.0.1:${config.port}/health`);
    const status = getIotStatus();
    console.log(`[iot] 配置=${status.configured} 轮询间隔=${status.pollIntervalMs}ms`);
  });
}

async function shutdown(signal) {
  console.log(`[server] 收到 ${signal}，正在优雅退出...`);
  stopPoller();
  if (retentionTimer !== null) clearInterval(retentionTimer);
  if (httpServer !== null) {
    await new Promise((resolve) => httpServer.close(resolve));
  }
  await closePool();
  process.exit(0);
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('unhandledRejection', (reason) => {
  console.error('[unhandledRejection]', reason);
});
process.on('uncaughtException', (err) => {
  console.error('[uncaughtException]', err);
});

bootstrap().catch((err) => {
  console.error('[bootstrap] 启动失败:', err);
  process.exit(1);
});
