import express from 'express';
import { permissionsForRole } from '../lib/auth.js';
import { query } from '../db.js';
import { asyncHandler, sendOk } from '../lib/respond.js';

const router = express.Router();

router.get('/', asyncHandler(async (req, res) => {
  const roles = await query(
    `SELECT role_code, role_label, role_desc, role_color, role_chip_bg, sort_order
       FROM identity_groups WHERE enabled = 1 AND role_code <> 'ADMIN' ORDER BY sort_order`
  );
  const data = [];
  for (const role of roles) {
    data.push({
      roleCode: role.role_code,
      roleLabel: role.role_label,
      roleDesc: role.role_desc,
      roleColor: role.role_color,
      roleChipBg: role.role_chip_bg,
      sortOrder: Number(role.sort_order),
      permissions: await permissionsForRole(role.role_code)
    });
  }
  sendOk(res, data);
}));

router.get('/permissions', asyncHandler(async (req, res) => {
  const rows = await query('SELECT permission_code, permission_name, description FROM permissions ORDER BY permission_code');
  sendOk(res, rows.map((row) => ({
    permissionCode: row.permission_code,
    permissionName: row.permission_name,
    description: row.description
  })));
}));

export default router;
