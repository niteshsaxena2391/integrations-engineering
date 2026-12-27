<#
.SYNOPSIS
    Installs the pinned lint tools (gitleaks, actionlint, hadolint) from their GitHub releases.
.DESCRIPTION
    Versions are pinned in tools.json. For each tool, the release asset is downloaded and its SHA-256
    is checked against the release's own checksum file. The binary is cached in
    %LOCALAPPDATA%\integrations-engineering\tools\<tool>\<version>, so a tool is downloaded once per version.
    Windows only. Logs go to stderr. The bin directory of each tool is written to stdout, so the
    pre-commit check can put them on PATH.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

function Write-Log([string]$Message) { [Console]::Error.WriteLine($Message) }

if (-not $IsWindows) {
    Write-Log 'install-tools: only Windows is supported. Install gitleaks, actionlint and hadolint with your package manager.'
    exit 0
}

$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'tools.json') -Raw | ConvertFrom-Json
$toolsRoot = Join-Path $env:LOCALAPPDATA 'integrations-engineering\tools'

foreach ($name in $manifest.PSObject.Properties.Name) {
    $tool = $manifest.$name
    $binDir = Join-Path (Join-Path $toolsRoot $name) $tool.version
    $exePath = Join-Path $binDir $tool.exe

    if (-not (Test-Path -LiteralPath $exePath)) {
        Write-Log "install-tools: downloading $name $($tool.version)"
        New-Item -ItemType Directory -Force -Path $binDir | Out-Null
        $base = "https://github.com/$($tool.repo)/releases/download/$($tool.tag)"
        $work = Join-Path ([IO.Path]::GetTempPath()) ("install-tools-" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        try {
            $sumsPath = Join-Path $work 'checksums.txt'
            $assetPath = Join-Path $work $tool.asset
            Invoke-WebRequest -Uri "$base/$($tool.checksums)" -OutFile $sumsPath -UseBasicParsing
            Invoke-WebRequest -Uri "$base/$($tool.asset)" -OutFile $assetPath -UseBasicParsing

            # Checksum lines look like "<sha256>  <file>" or "<sha256> *<file>".
            $expected = $null
            foreach ($line in Get-Content -LiteralPath $sumsPath) {
                $parts = $line.Trim() -split '\s+', 2
                if ($parts.Count -eq 2 -and $parts[1].TrimStart('*') -eq $tool.asset) {
                    $expected = $parts[0].ToLowerInvariant()
                    break
                }
            }
            if (-not $expected) { throw "${name}: $($tool.asset) is not listed in $($tool.checksums)." }

            $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $assetPath).Hash.ToLowerInvariant()
            if ($actual -ne $expected) {
                throw "${name}: SHA-256 mismatch for $($tool.asset). Expected $expected, got $actual. Nothing was installed."
            }

            if ($tool.asset.EndsWith('.zip', [StringComparison]::OrdinalIgnoreCase)) {
                $extract = Join-Path $work 'extract'
                Expand-Archive -LiteralPath $assetPath -DestinationPath $extract -Force
                $found = Get-ChildItem -LiteralPath $extract -Recurse -Filter $tool.exe | Select-Object -First 1
                if (-not $found) { throw "${name}: $($tool.exe) not found in $($tool.asset)." }
                Copy-Item -LiteralPath $found.FullName -Destination $exePath -Force
            } else {
                Copy-Item -LiteralPath $assetPath -Destination $exePath -Force
            }
        } finally {
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Output $binDir
}
