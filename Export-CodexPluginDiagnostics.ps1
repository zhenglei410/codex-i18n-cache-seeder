[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$package = Get-AppxPackage -Name OpenAI.Codex |
    Sort-Object Version -Descending |
    Select-Object -First 1

$codexHome = Join-Path $HOME '.codex'
$configPath = Join-Path $codexHome 'config.toml'
$authPath = Join-Path $codexHome 'auth.json'
$globalStatePath = Join-Path $codexHome '.codex-global-state.json'

$configLines = if (Test-Path -LiteralPath $configPath) {
    Get-Content -LiteralPath $configPath
}
else {
    @()
}
$configSummary = @(
    $configLines |
        Where-Object {
            $_ -match '^\s*(model_provider|model|localeOverride)\s*=' -or
            $_ -match '^\s*\[(marketplaces|plugins)\.' -or
            $_ -match '^\s*enabled\s*='
        } |
        ForEach-Object {
            [string]$_
        }
)

$authMode = $null
if (Test-Path -LiteralPath $authPath) {
    try {
        $authMode = (Get-Content -Raw -LiteralPath $authPath | ConvertFrom-Json).auth_mode
    }
    catch {
        $authMode = 'unreadable'
    }
}

$globalStateSummary = @{}
if (Test-Path -LiteralPath $globalStatePath) {
    try {
        $stateText = Get-Content -Raw -LiteralPath $globalStatePath
        $autoInstall = [regex]::Match(
            $stateText,
            '"computer-use-bundled-plugin-auto-install-disabled"\s*:\s*(true|false)'
        )
        $owner = [regex]::Match(
            $stateText,
            '"electron-renderer-content-owner"\s*:\s*"([^"]+)"'
        )
        $globalStateSummary.computerUseAutoInstallDisabled = if ($autoInstall.Success) {
            [bool]::Parse($autoInstall.Groups[1].Value)
        }
        else {
            $null
        }
        $globalStateSummary.rendererOwner = if ($owner.Success) {
            $owner.Groups[1].Value
        }
        else {
            $null
        }
        $globalStateSummary.hasSignedOutState = $stateText.Contains('"signed-out"')
        $globalStateSummary.hasSignedInState = $stateText.Contains('"signed-in"')
    }
    catch {
        $globalStateSummary.error = 'unreadable'
    }
}

$cacheRoot = Join-Path $codexHome 'plugins\cache\openai-bundled'
$cacheItems = @(
    Get-ChildItem -LiteralPath $cacheRoot -Directory -ErrorAction SilentlyContinue |
        ForEach-Object {
            [pscustomobject]@{
                name = $_.Name
                versions = @(
                    Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue |
                        Select-Object -ExpandProperty Name
                )
            }
        }
)

$marketplaceRoot = Join-Path $codexHome '.tmp\bundled-marketplaces\openai-bundled'
$marketplaceManifestPath = Join-Path $marketplaceRoot '.agents\plugins\marketplace.json'
$marketplaceManifest = $null
if (Test-Path -LiteralPath $marketplaceManifestPath) {
    try {
        $marketplaceManifest = Get-Content -Raw -LiteralPath $marketplaceManifestPath | ConvertFrom-Json
    }
    catch {
        $marketplaceManifest = 'unreadable'
    }
}
$marketplacePluginNames = @(
    if ($marketplaceManifest -isnot [string] -and $null -ne $marketplaceManifest) {
        $marketplaceManifest.plugins | ForEach-Object { $_.name }
    }
)
$pluginCacheSummary = @(
    $cacheItems | ForEach-Object {
        "$($_.name)=$($_.versions -join ',')"
    }
)
$bundledSource = if ($null -ne $package) {
    Join-Path $package.InstallLocation 'app\resources\plugins\openai-bundled\plugins'
}
else {
    $null
}
$bundledSourcePlugins = @(
    if ($null -ne $bundledSource -and (Test-Path -LiteralPath $bundledSource)) {
        Get-ChildItem -LiteralPath $bundledSource -Directory |
            Select-Object -ExpandProperty Name
    }
)

$report = [pscustomobject]@{
    generatedAt = (Get-Date).ToString('o')
    computerName = $env:COMPUTERNAME
    appVersion = if ($null -ne $package) { [string]$package.Version } else { $null }
    authMode = $authMode
    windowsCulture = [System.Globalization.CultureInfo]::CurrentCulture.Name
    windowsTimeZone = [TimeZoneInfo]::Local.Id
    configPath = $configPath
    configExists = (Test-Path -LiteralPath $configPath)
    configSummary = $configSummary
    globalState = $globalStateSummary
    marketplaceMaterialized = (Test-Path -LiteralPath $marketplaceRoot)
    marketplaceManifestExists = (Test-Path -LiteralPath $marketplaceManifestPath)
    marketplacePluginNames = $marketplacePluginNames
    bundledSourcePlugins = $bundledSourcePlugins
    pluginCacheRoot = $cacheRoot
    pluginCache = $pluginCacheSummary
}

$desktop = [Environment]::GetFolderPath('Desktop')
if ([string]::IsNullOrWhiteSpace($desktop)) {
    $desktop = $env:TEMP
}
$outputPath = Join-Path $desktop "CodexPluginDiagnostics-$env:COMPUTERNAME.json"
$report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $outputPath -Encoding UTF8

Write-Host "Diagnostics saved to: $outputPath"
Write-Host 'This report excludes API keys and access tokens.'
