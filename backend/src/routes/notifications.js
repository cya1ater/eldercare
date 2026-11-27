import express from 'express';
import { authenticate } from '../lib/auth.js';
import { asyncHandler, sendOk } from '../lib/respond.js';
import { listUnread, markRead } from '../services/notifications.js';

// 真实推送·账号通知：任何已登录账号均可拉取自己名下的未读预警通知
// （推送联系人手机号与账号手机号一致即视作同一人），拉取后由 App 发布系统通知并回执已读。
const router = express.Router();
router.use(authenticate);

router.get('/', asyncHandler(async (req, res) => {
  const notifications = await listUnread(req.user.userId, 30);
  sendOk(res, { notifications });
}));

router.post('/read', asyncHandler(async (req, res) => {
  const body = req.body ?? {};
  const result = await markRead(req.user.userId, body.notificationIds);
  sendOk(res, result);
}));

export default router;
