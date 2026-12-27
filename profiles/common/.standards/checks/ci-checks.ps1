# Quality gates for CI. Runs the same checks as the pre-commit runner, on the whole repo and its history.
# Stops at the first failure. Needs a checkout with full history (fetch-depth: 0) for the secret scan.
$ErrorActionPreference = 'Stop'

function Invoke-Step([string]$Name, [scriptblock]$Action) {
    Write-Host "==> $Name"
    & $Action
    if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit code $LASTEXITCODE)." }
}

# Lint tools pinned in tools/tools.json. Their folders go first on PATH.
if (Test-Path -LiteralPath '.standards/tools/install-tools.ps1') {
    $toolDirs = @(pwsh -NoProfile -File .standards/tools/install-tools.ps1)
    if ($toolDirs.Count -gt 0) { $env:PATH = (($toolDirs + $env:PATH) -join [IO.Path]::PathSeparator) }
}

Invoke-Step 'Synced standards match standards.json' { pwsh -NoProfile -File .standards/sync.ps1 -Verify }

Invoke-Step 'Secret scan (gitleaks, full history)' {
    gitleaks git --redact --no-banner --config .gitleaks.toml
}

Invoke-Step 'Workflow lint (actionlint)' {
    actionlint
}

$dockerfiles = @(git ls-files | Where-Object { (Split-Path $_ -Leaf) -eq 'Dockerfile' })
foreach ($dockerfile in $dockerfiles) {
    Invoke-Step "Dockerfile lint ($dockerfile)" { hadolint $dockerfile }
}

if (Test-Path -LiteralPath '.standards/checks/dotnet-checks.ps1') {
    Invoke-Step '.NET checks' { pwsh -NoProfile -File .standards/checks/dotnet-checks.ps1 }
}
if (Test-Path -LiteralPath '.standards/checks/web-checks.ps1') {
    Invoke-Step 'Web checks' { pwsh -NoProfile -File .standards/checks/web-checks.ps1 }
}

Write-Host 'All quality gates passed.'
