# 启动后端服务（前台运行，Ctrl+C 停止）
# 用法：powershell -ExecutionPolicy Bypass -File scripts\start-backend.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

if (-not (Test-Path 'node_modules')) {
  Write-Host '[backend] 首次运行，安装依赖...'
  npm install --no-audit --no-fund
}

node scripts/migrate.js
if ($LASTEXITCODE -ne 0) { throw '数据库增量迁移失败，未启动后端' }

Write-Host '[backend] 启动 http://127.0.0.1:8080'
node src/server.js
