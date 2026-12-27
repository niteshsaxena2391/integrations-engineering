<#
.SYNOPSIS
    Installs the pinned lint tools (gitleaks, actionlint, hadolint) from their GitHub releases.
.DESCRIPTION
    Versions and asset names are pinned in tools.json, per platform (windows, linux). For each tool, the
    release asset is downloaded and its SHA-256 is checked against the release's own checksum file.
    The binary is cached in <cache>\tools\<tool>\<version>, so a tool is downloaded once per version.
    The cache is %LOCALAPPDATA%\integrations-engineering on Windows and ~/.cache/integrations-engineering
    on Linux. Logs go to stderr. The bin directory of each tool is written to stdout, so the checks can
    put them on PATH. macOS is not covered: install the tools with Homebrew.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

function Write-Log([string]$Message) { [Console]::Error.WriteLine($Message) }

if ($IsWindows) {
    $platform = 'windows'
    $cacheBase = Join-Path $env:LOCALAPPDATA 'integrations-engineering'
} elseif ($IsLinux) {
    $platform = 'linux'
    $cacheBase = Join-Path $HOME '.cache/integrations-engineering'
} else {
    Write-Log 'install-tools: macOS is not covered. Install gitleaks, actionlint and hadolint with Homebrew.'
    exit 0
}

$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'tools.json') -Raw | ConvertFrom-Json
$toolsRoot = Join-Path $cacheBase 'tools'

foreach ($name in $manifest.PSObject.Properties.Name) {
    $tool = $manifest.$name
    $target = $tool.$platform
    $binDir = Join-Path (Join-Path $toolsRoot $name) $tool.version
    $exePath = Join-Path $binDir $target.exe

    if (-not (Test-Path -LiteralPath $exePath)) {
        Write-Log "install-tools: downloading $name $($tool.version) for $platform"
        New-Item -ItemType Directory -Force -Path $binDir | Out-Null
        $base = "https://github.com/$($tool.repo)/releases/download/$($tool.tag)"
        $work = Join-Path ([IO.Path]::GetTempPath()) ("install-tools-" + [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $work | Out-Null
        try {
            $sumsPath = Join-Path $work 'checksums.txt'
            $assetPath = Join-Path $work $target.asset
            Invoke-WebRequest -Uri "$base/$($tool.checksums)" -OutFile $sumsPath -UseBasicParsing
            Invoke-WebRequest -Uri "$base/$($target.asset)" -OutFile $assetPath -UseBasicParsing

            # Checksum lines look like "<sha256>  <file>" or "<sha256> *<file>".
            $expected = $null
            foreach ($line in Get-Content -LiteralPath $sumsPath) {
                $parts = $line.Trim() -split '\s+', 2
                if ($parts.Count -eq 2 -and $parts[1].TrimStart('*') -eq $target.asset) {
                    $expected = $parts[0].ToLowerInvariant()
                    break
                }
            }
            if (-not $expected) { throw "${name}: $($target.asset) is not listed in $($tool.checksums)." }

            $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $assetPath).Hash.ToLowerInvariant()
            if ($actual -ne $expected) {
                throw "${name}: SHA-256 mismatch for $($target.asset). Expected $expected, got $actual. Nothing was installed."
            }

            $extract = Join-Path $work 'extract'
            New-Item -ItemType Directory -Force -Path $extract | Out-Null
            if ($target.asset.EndsWith('.zip', [StringComparison]::OrdinalIgnoreCase)) {
                Expand-Archive -LiteralPath $assetPath -DestinationPath $extract -Force
            } elseif ($target.asset.EndsWith('.tar.gz', [StringComparison]::OrdinalIgnoreCase)) {
                tar -xzf $assetPath -C $extract
                if ($LASTEXITCODE -ne 0) { throw "${name}: could not extract $($target.asset)." }
            } else {
                Copy-Item -LiteralPath $assetPath -Destination (Join-Path $extract $target.exe) -Force
            }

            $found = Get-ChildItem -LiteralPath $extract -Recurse -File -Filter $target.exe | Select-Object -First 1
            if (-not $found) { throw "${name}: $($target.exe) not found in $($target.asset)." }
            Copy-Item -LiteralPath $found.FullName -Destination $exePath -Force
            if ($platform -eq 'linux') {
                $executable = [IO.UnixFileMode]::UserRead -bor [IO.UnixFileMode]::UserWrite -bor [IO.UnixFileMode]::UserExecute `
                    -bor [IO.UnixFileMode]::GroupRead -bor [IO.UnixFileMode]::GroupExecute `
                    -bor [IO.UnixFileMode]::OtherRead -bor [IO.UnixFileMode]::OtherExecute
                [IO.File]::SetUnixFileMode($exePath, $executable)
            }
        } finally {
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Output $binDir
}
