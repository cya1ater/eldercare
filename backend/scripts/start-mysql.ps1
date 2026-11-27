# 启动本机 MySQL（免安装版 8.4.13）
# 用法：powershell -ExecutionPolicy Bypass -File scripts\start-mysql.ps1
$ErrorActionPreference = 'Stop'

$base = 'D:\DevTools\MySQL\mysql-8.4.13-winx64'
$mysqld = Join-Path $base 'bin\mysqld.exe'
$mysqladmin = Join-Path $base 'bin\mysqladmin.exe'
$defaults = Join-Path $base 'my.ini'

if (-not (Test-Path $mysqld)) {
  throw "未找到 mysqld.exe：$mysqld"
}

$listening = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue
if ($listening) {
  Write-Host '[mysql] 3306 已在监听，无需重复启动'
  exit 0
}

Write-Host '[mysql] 启动 mysqld...'
Start-Process -FilePath $mysqld -ArgumentList "--defaults-file=$defaults" -WindowStyle Hidden

$ok = $false
for ($i = 0; $i -lt 30; $i++) {
  & $mysqladmin --defaults-file=$defaults -uroot ping 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { $ok = $true; break }
  Start-Sleep -Milliseconds 800
}

if (-not $ok) {
  throw 'MySQL 启动失败，请查看 D:\DevTools\MySQL\mysql-8.4.13-winx64\data\mysqld.err'
}
Write-Host '[mysql] 启动成功：127.0.0.1:3306'
