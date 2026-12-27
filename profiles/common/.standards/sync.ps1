<#
.SYNOPSIS
    Copies the shared engineering standards into this repo, or checks that the copies are unchanged.
.DESCRIPTION
    Reads standards.json (version and profiles), fetches that tag of integrations-engineering
    (or uses -Source), copies the profile files into the repo, and writes standards.lock.json
    with a SHA-256 hash of each file. A repo whose lock already matches is left alone.
    Normally run by the restore step, not by hand.
.PARAMETER Target
    Repo to sync. Default: the repo that contains this script.
.PARAMETER Source
    Local checkout of integrations-engineering, for testing. Default: a cached clone of the tag.
.PARAMETER Verify
    Check only. Fails if standards.json and the lock disagree, or a synced file was edited by hand.
#>
[CmdletBinding()]
param(
    [string]$Target,
    [string]$Source,
    [switch]$Verify
)

$ErrorActionPreference = 'Stop'

# Default target: the repo above this script (.standards/..). Falls back to the current folder when
# the script path is not known, which can happen when the script is started from some shells.
if (-not $Target) {
    $Target = if ($PSScriptRoot) { Split-Path -Parent $PSScriptRoot } else { (Get-Location).Path }
}
$Target = (Resolve-Path -LiteralPath $Target).Path

$StandardsRepo = 'https://github.com/niteshsaxena2391/integrations-engineering.git'
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false

# Synced files are LF. The hash is taken over the LF text, so a CRLF checkout (git autocrlf on Windows)
# and an LF checkout (Linux CI) give the same hash.
function Read-LfText([string]$Path) {
    [System.IO.File]::ReadAllText($Path) -replace "`r`n", "`n"
}

function Get-Sha256([string]$Path) {
    $bytes = $Utf8NoBom.GetBytes((Read-LfText $Path))
    $digest = [System.Security.Cryptography.SHA256]::HashData($bytes)
    -join ($digest | ForEach-Object { $_.ToString('x2') })
}

function Get-StandardsCheckout([string]$Tag) {
    if ($Tag -notmatch '^v\d+\.\d+\.\d+$') { throw "Version '$Tag' is not a tag like v1.2.3." }
    $cacheRoot = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME '.cache' }
    $dir = Join-Path (Join-Path $cacheRoot 'integrations-engineering') $Tag
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'manifest.json'))) {
        New-Item -ItemType Directory -Force -Path (Split-Path $dir) | Out-Null
        git -c advice.detachedHead=false clone --quiet --depth 1 --branch $Tag $StandardsRepo $dir
        if ($LASTEXITCODE -ne 0) { throw "Could not fetch $StandardsRepo at $Tag." }
    }
    return $dir
}

$standardsFile = Join-Path $Target 'standards.json'
$lockFile = Join-Path $Target 'standards.lock.json'
if (-not (Test-Path -LiteralPath $standardsFile)) { throw "No standards.json in $Target." }
$config = Get-Content -LiteralPath $standardsFile -Raw | ConvertFrom-Json
$lock = if (Test-Path -LiteralPath $lockFile) { Get-Content -LiteralPath $lockFile -Raw | ConvertFrom-Json } else { $null }

# Returns the first reason the lock is out of date, or nothing when everything matches.
function Get-Drift {
    if (-not $lock) { return 'standards.lock.json is missing' }
    if ($lock.version -ne $config.version) { return "standards.json says $($config.version) but the lock says $($lock.version)" }
    if (($lock.profiles -join ',') -ne ($config.profiles -join ',')) { return 'the profile list changed' }
    foreach ($entry in $lock.files.PSObject.Properties) {
        $path = Join-Path $Target $entry.Name
        if (-not (Test-Path -LiteralPath $path)) { return "$($entry.Name) is missing" }
        if ((Get-Sha256 $path) -ne $entry.Value) { return "$($entry.Name) was edited by hand" }
    }
    return $null
}

$drift = Get-Drift
if ($Verify) {
    if ($drift) { throw "Standards check failed: $drift. Run the restore step, or revert the edit." }
    Write-Host "Standards match $($config.version)."
    exit 0
}
if (-not $drift) {
    Write-Host "Standards already at $($config.version)."
    exit 0
}
Write-Warning "Syncing standards: $drift."

if (-not $Source) { $Source = Get-StandardsCheckout $config.version }
$manifest = Get-Content -LiteralPath (Join-Path $Source 'manifest.json') -Raw | ConvertFrom-Json

# Expands the requested profiles, including the profiles they require.
$selected = [ordered]@{}
function Add-Profile([string]$Name) {
    if ($selected.Contains($Name)) { return }
    $def = $manifest.profiles.PSObject.Properties[$Name].Value
    if (-not $def) { throw "Unknown profile '$Name' in standards.json." }
    foreach ($req in @($def.requires)) { if ($req) { Add-Profile $req } }
    $selected[$Name] = $def
}
foreach ($name in $config.profiles) { Add-Profile $name }

# Maps each file path in the target repo to its source file in the shared repo.
$wanted = [ordered]@{}
foreach ($name in $selected.Keys) {
    foreach ($file in $selected[$name].files) {
        $src = Join-Path (Join-Path (Join-Path $Source 'profiles') $name) $file
        if (-not (Test-Path -LiteralPath $src)) { throw "Profile '$name' lists '$file', but $src does not exist." }
        $wanted[$file] = $src
    }
}

# Remove files an earlier sync wrote that this version no longer ships.
if ($lock) {
    foreach ($old in $lock.files.PSObject.Properties.Name) {
        if (-not $wanted.Contains($old)) {
            $stale = Join-Path $Target $old
            if (Test-Path -LiteralPath $stale) { Remove-Item -LiteralPath $stale -Force }
        }
    }
}

$hashes = [ordered]@{}
foreach ($file in $wanted.Keys) {
    $dest = Join-Path $Target $file
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    [System.IO.File]::WriteAllText($dest, (Read-LfText $wanted[$file]), $Utf8NoBom)
    $hashes[$file] = Get-Sha256 $dest
}

$newLock = [ordered]@{ version = $config.version; profiles = @($config.profiles); files = $hashes }
[System.IO.File]::WriteAllText($lockFile, (($newLock | ConvertTo-Json -Depth 5) + "`n"), $Utf8NoBom)
Write-Host "Synced $($wanted.Count) files to $($config.version)."
