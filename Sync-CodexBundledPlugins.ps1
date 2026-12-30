[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Export', 'Import')]
    [string]$Mode,

    [Parameter(Mandatory)]
    [string]$Archive
)

$ErrorActionPreference = 'Stop'

function Copy-DirectoryContents {
    param(
        [string]$Source,
        [string]$Destination
    )

    New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $Destination -Recurse -Force
    }
}

$codexHome = Join-Path $HOME '.codex'
$cacheRoot = Join-Path $codexHome 'plugins\cache\openai-bundled'
$marketplaceRoot = Join-Path $codexHome '.tmp\bundled-marketplaces\openai-bundled'

if ($Mode -eq 'Export') {
    if (-not (Test-Path -LiteralPath $cacheRoot)) {
        throw "Plugin cache not found: $cacheRoot"
    }
    if (-not (Test-Path -LiteralPath $marketplaceRoot)) {
        throw "Bundled marketplace not found: $marketplaceRoot"
    }

    $staging = Join-Path $env:TEMP ("codex-plugin-export-" + [guid]::NewGuid().ToString('N'))
    try {
        Copy-DirectoryContents -Source $cacheRoot -Destination (Join-Path $staging 'cache\openai-bundled')
        Copy-DirectoryContents -Source $marketplaceRoot -Destination (Join-Path $staging 'marketplace\openai-bundled')

        $archiveDirectory = Split-Path -Parent $Archive
        if (-not [string]::IsNullOrWhiteSpace($archiveDirectory)) {
            New-Item -ItemType Directory -Path $archiveDirectory -Force | Out-Null
        }
        if (Test-Path -LiteralPath $Archive) {
            Remove-Item -LiteralPath $Archive -Force
        }
        Compress-Archive -Path (Join-Path $staging '*') -DestinationPath $Archive -CompressionLevel Optimal
    }
    finally {
        if (Test-Path -LiteralPath $staging) {
            Remove-Item -LiteralPath $staging -Recurse -Force
        }
    }

    Write-Host "Exported bundled plugins to: $Archive"
    Write-Host 'The archive contains plugin files and marketplace metadata only.'
    return
}

if (-not (Test-Path -LiteralPath $Archive)) {
    throw "Archive not found: $Archive"
}

$running = Get-CimInstance Win32_Process -Filter "Name='ChatGPT.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -notmatch '--type=' }
if ($running) {
    throw 'Exit Codex completely before importing plugins.'
}

$staging = Join-Path $env:TEMP ("codex-plugin-import-" + [guid]::NewGuid().ToString('N'))
$backupRoot = Join-Path $codexHome ("backups\bundled-plugins-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
try {
    Expand-Archive -LiteralPath $Archive -DestinationPath $staging -Force
    $sourceCache = Join-Path $staging 'cache\openai-bundled'
    $sourceMarketplace = Join-Path $staging 'marketplace\openai-bundled'
    if (-not (Test-Path -LiteralPath $sourceCache) -or -not (Test-Path -LiteralPath $sourceMarketplace)) {
        throw 'Archive does not contain the expected bundled plugin directories.'
    }

    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    if (Test-Path -LiteralPath $cacheRoot) {
        Copy-DirectoryContents -Source $cacheRoot -Destination (Join-Path $backupRoot 'cache\openai-bundled')
    }
    if (Test-Path -LiteralPath $marketplaceRoot) {
        Copy-DirectoryContents -Source $marketplaceRoot -Destination (Join-Path $backupRoot 'marketplace\openai-bundled')
    }

    Copy-DirectoryContents -Source $sourceCache -Destination $cacheRoot
    Copy-DirectoryContents -Source $sourceMarketplace -Destination $marketplaceRoot
}
finally {
    if (Test-Path -LiteralPath $staging) {
        Remove-Item -LiteralPath $staging -Recurse -Force
    }
}

Write-Host "Imported bundled plugins from: $Archive"
Write-Host "Previous files were backed up to: $backupRoot"
Write-Host 'Start Codex normally and check the plugin page.'
