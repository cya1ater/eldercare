# 停止本机 MySQL（优雅关闭）
# 用法：powershell -ExecutionPolicy Bypass -File scripts\stop-mysql.ps1
$ErrorActionPreference = 'Stop'

$base = 'D:\DevTools\MySQL\mysql-8.4.13-winx64'
$mysqladmin = Join-Path $base 'bin\mysqladmin.exe'
$defaults = Join-Path $base 'my.ini'

& $mysqladmin --defaults-file=$defaults -uroot shutdown
if ($LASTEXITCODE -ne 0) {
  throw 'MySQL 停止失败'
}
Write-Host '[mysql] 已停止'
