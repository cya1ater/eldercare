# 可选：注册"登录时自动启动 MySQL"的计划任务（当前用户权限即可，无需管理员）
# 用法：powershell -ExecutionPolicy Bypass -File scripts\install-autostart.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
$script = Join-Path $here 'scripts\start-mysql.ps1'

$action = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$script`""
schtasks /Create /TN "ElderCareMySQL" /TR $action /SC ONLOGON /RL LIMITED /F
if ($LASTEXITCODE -ne 0) {
  throw '计划任务创建失败'
}
Write-Host '[autostart] 已注册计划任务 ElderCareMySQL（登录时启动 MySQL）'
Write-Host '[autostart] 删除：schtasks /Delete /TN "ElderCareMySQL" /F'
