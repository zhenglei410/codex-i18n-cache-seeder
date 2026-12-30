[CmdletBinding()]
param(
    [ValidateRange(1, 65535)]
    [int]$Port = 9240,

    [ValidateRange(10, 300)]
    [int]$TimeoutSeconds = 120,

    [switch]$SkipProcessStop,

    [switch]$ValidateOnly,

    [switch]$NoAutoRestart,

    [switch]$CurrentKeyOnly,

    [switch]$DiagnoseAfterRestart,

    [switch]$GracefulRestart,

    [switch]$ManualRestart,

    [ValidateRange(0, 65535)]
    [int]$DiagnosticPort = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-CommandFailure {
    param([object]$ErrorRecord)

    Write-Host ''
    Write-Host '========================================' -ForegroundColor DarkGray
    Write-Host '[失败] 中文缓存修复未完成。' -ForegroundColor Red
    Write-Host "原因：$($ErrorRecord.Exception.Message)" -ForegroundColor Red
    Write-Host '建议：完全退出 CC Switch 和所有 Codex 进程后重试。' -ForegroundColor Yellow
}

trap {
    Write-CommandFailure $_
    break
}

$processPattern = '^(ChatGPT|Codex|codex-command-runner|codex-windows-sandbox-service|codex-code-mode-host)(\.exe)?$'

Write-Warning (
    'This command will force-close ChatGPT/Codex processes. ' +
    'Save all work and run it from an external PowerShell window.'
)

$remaining = @()
$processStopSkipped = $SkipProcessStop.IsPresent

if (-not $processStopSkipped) {
    $targets = @(
        Get-CimInstance Win32_Process |
            Where-Object { $_.Name -match $processPattern }
    )

    foreach ($process in $targets) {
        if ($null -eq (Get-Process -Id $process.ProcessId -ErrorAction SilentlyContinue)) {
            continue
        }

        try {
            Stop-Process -Id $process.ProcessId -Force -ErrorAction Stop
            Write-Host "Stopped: $($process.Name) / PID $($process.ProcessId)"
        }
        catch {
            Write-Warning "Could not stop $($process.Name): $($_.Exception.Message)"
        }
    }

    $deadline = [DateTime]::UtcNow.AddSeconds(10)
    do {
        Start-Sleep -Milliseconds 250
        $remaining = @(
            Get-CimInstance Win32_Process |
                Where-Object { $_.Name -match $processPattern }
        )
    }
    while ($remaining.Count -gt 0 -and [DateTime]::UtcNow -lt $deadline)

    if ($remaining.Count -gt 0) {
        $remaining |
            Select-Object ProcessId, Name, CommandLine |
            Format-List
        throw 'Some ChatGPT/Codex processes are still running.'
    }
}

$ccSwitchProcesses = @(
    Get-CimInstance Win32_Process |
        Where-Object {
            $_.Name -match 'cc.?switch' -or
            $_.CommandLine -match 'cc.?switch'
        }
)

if ($ccSwitchProcesses.Count -gt 0) {
    Write-Warning (
        'CC Switch is still running. Exit it from the tray if it auto-restarts Codex.'
    )
}

if ($ValidateOnly) {
    $remaining = @(
        Get-CimInstance Win32_Process |
            Where-Object { $_.Name -match $processPattern }
    )
    Write-Host "Validation passed. Codex process count: $($remaining.Count). Process stop skipped: $processStopSkipped"
    return
}

$api = 'https://gitee.com/api/v5/repos/zhenglei410/codex-i18n-cache-seeder/contents/current-key/Enable-CodexI18nCurrentCache.ps1?ref=main'
$response = Invoke-RestMethod -Uri $api -TimeoutSec 30
$scriptBytes = [Convert]::FromBase64String(([string]$response.content -replace '\s', ''))
$scriptText = [Text.Encoding]::UTF8.GetString($scriptBytes).TrimStart([char]0xFEFF)

try {
    $coreArguments = @{
        Port = $Port
        TimeoutSeconds = $TimeoutSeconds
    }
    if (-not $NoAutoRestart -or $DiagnoseAfterRestart -or $GracefulRestart -or $ManualRestart) {
        $coreArguments.RestartAfterSuccess = $true
    }
    if ($CurrentKeyOnly) {
        $coreArguments.CurrentKeyOnly = $true
    }
    if ($DiagnoseAfterRestart) {
        $coreArguments.DiagnoseAfterRestart = $true
        $coreArguments.DiagnosticPort = $DiagnosticPort
    }
    if ($GracefulRestart) {
        $coreArguments.GracefulRestart = $true
    }
    if ($ManualRestart) {
        $coreArguments.ManualRestart = $true
    }

    & ([scriptblock]::Create($scriptText)) @coreArguments

    Write-Host ''
    Write-Host '========================================' -ForegroundColor DarkGray
    if ($ManualRestart) {
        Write-Host '[成功] 中文缓存已写入，Codex 已由用户关闭并重新正常启动。' -ForegroundColor Green
        Write-Host '请检查界面是否显示中文。' -ForegroundColor Green
    }
    elseif ($GracefulRestart) {
        Write-Host '[成功] 中文缓存已写入，Codex 已优雅关闭并重新正常启动。' -ForegroundColor Green
        Write-Host '请检查界面是否显示中文。' -ForegroundColor Green
    }
    elseif ($DiagnoseAfterRestart) {
        Write-Host '[成功] 中文缓存已写入，Codex 已用诊断端口重新启动。' -ForegroundColor Green
        Write-Host '上方已输出最新启动状态，可用于判断缓存键是否变化及 enable_i18n 是否生效。' -ForegroundColor Green
    }
    elseif ($NoAutoRestart) {
        Write-Host '[成功] 当前缓存键的中文开关已经写入。' -ForegroundColor Green
        Write-Host '已跳过自动重启，请手动完全退出并重新打开 Codex。' -ForegroundColor Yellow
    }
    else {
        Write-Host '[成功] 中文缓存已经写入，Codex 已重新正常启动。' -ForegroundColor Green
        Write-Host '请检查界面是否显示中文。' -ForegroundColor Green
    }
}
catch {
    Write-CommandFailure $_
    return
}
