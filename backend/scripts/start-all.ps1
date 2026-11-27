# 一键启动 MySQL + 后端
# 用法：powershell -ExecutionPolicy Bypass -File scripts\start-all.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot

& (Join-Path $here 'scripts\start-mysql.ps1')
& (Join-Path $here 'scripts\start-backend.ps1')
