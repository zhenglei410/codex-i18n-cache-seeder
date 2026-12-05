[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

if ($null -eq (Get-Command codex -ErrorAction SilentlyContinue)) {
    throw 'The codex command is not available in PATH.'
}

$running = Get-CimInstance Win32_Process -Filter "Name='ChatGPT.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -notmatch '--type=' }
if ($running) {
    throw 'Exit Codex completely before running this script.'
}

$package = Get-AppxPackage -Name OpenAI.Codex |
    Sort-Object Version -Descending |
    Select-Object -First 1
if ($null -eq $package) {
    throw 'OpenAI.Codex MSIX is not installed for the current user.'
}

$codexHome = Join-Path $HOME '.codex'
$source = Join-Path $package.InstallLocation 'app\resources\plugins\openai-bundled'
$target = Join-Path $codexHome '.tmp\bundled-marketplaces\openai-bundled'
if (-not (Test-Path -LiteralPath $source)) {
    throw "Bundled plugin source was not found: $source"
}

New-Item -ItemType Directory -Path (Split-Path $target) -Force | Out-Null
if (-not (Test-Path -LiteralPath $target)) {
    Copy-Item -LiteralPath $source -Destination $target -Recurse
    Write-Host "Materialized bundled marketplace: $target"
}
else {
    Write-Host "Using existing bundled marketplace: $target"
}

$marketplaces = (& codex plugin marketplace list 2>&1 | Out-String)
if ($marketplaces -notmatch '(?m)^openai-bundled\s') {
    & codex plugin marketplace add $target | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw 'Failed to register the openai-bundled marketplace.'
    }
}

$pluginJson = & codex plugin list --json 2>$null | Out-String
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to read the installed plugin list.'
}
$pluginData = $pluginJson | ConvertFrom-Json
$installed = @{}
foreach ($plugin in @($pluginData.installed)) {
    if ($plugin.installed) {
        $installed[$plugin.pluginId] = $true
    }
}

$defaults = @(
    'browser',
    'chrome',
    'computer-use',
    'unified-computer-use',
    'codex-app-tools',
    'visualize'
)

foreach ($name in $defaults) {
    $id = "$name@openai-bundled"
    if ($installed.ContainsKey($id)) {
        Write-Host "Already installed: $id"
        continue
    }

    Write-Host "Installing: $id"
    & codex plugin add $id | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install $id"
    }
}

Write-Host ''
& codex plugin list --marketplace openai-bundled
Write-Host ''
Write-Host 'Restart Codex and check whether the plugins are now available.'
