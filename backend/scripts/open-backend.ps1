# 后端快捷启动入口
# 双击桌面“启动后端”快捷方式时运行
$ErrorActionPreference = 'Continue'
$backend = 'D:\backup1\backend'

Set-Location $backend

$listening = Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue
if ($listening) {
    Write-Host ''
    Write-Host '[backend] 后端已经在运行：http://127.0.0.1:8080' -ForegroundColor Green
    Write-Host '[backend] 正在打开健康检查页...' -ForegroundColor Green
    Start-Process 'http://127.0.0.1:8080/health'
    Write-Host ''
    Write-Host '按任意键关闭此窗口。' -ForegroundColor DarkGray
    $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
    exit 0
}

Write-Host ''
Write-Host '[backend] 正在启动 MySQL + 后端...' -ForegroundColor Cyan
Write-Host '[backend] 启动完成后访问：http://127.0.0.1:8080/health' -ForegroundColor Cyan
Write-Host '[backend] 按 Ctrl+C 停止后端。' -ForegroundColor DarkGray
Write-Host ''

& (Join-Path $backend 'scripts\start-all.ps1')

Write-Host ''
Write-Host '[backend] 后端进程已退出。' -ForegroundColor Yellow
