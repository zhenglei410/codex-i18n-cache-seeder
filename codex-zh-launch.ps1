$api='https://gitee.com/api/v5/repos/zhenglei410/codex-i18n-cache-seeder/contents/current-key/Enable-CodexI18nCurrentCache.ps1?ref=main'
$response=Invoke-RestMethod -Uri $api -TimeoutSec 30
$bytes=[Convert]::FromBase64String(([string]$response.content -replace '\s',''))
$text=[Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
try {
    & ([scriptblock]::Create($text)) -Port 0 -KeepOpenAfterSeed
    Write-Host '[成功] Codex 已由启动器打开，中文缓存已注入。' -ForegroundColor Green
    Write-Host '请直接使用；关闭 Codex 后，下次重新运行启动器。' -ForegroundColor Green
}
catch {
    Write-Host '[失败] 启动器未能完成缓存注入。' -ForegroundColor Red
    if ($_.Exception.Message -match 'already running') {
        Write-Host '请先完全退出正在运行的 Codex，再重新运行启动器。' -ForegroundColor Yellow
    }
    else {
        Write-Host "原因：$($_.Exception.Message)" -ForegroundColor Red
    }
    throw
}
