# Pre-commit checks for this repo. Stops at the first failure.
# Shared checks come from integrations-engineering. Repo-only checks go in .husky/local.ps1.
$ErrorActionPreference = 'Stop'
Set-Location (git rev-parse --show-toplevel)

# Lint tools that restore installed into the per-user cache (tools/install-tools.ps1). Their folders go first on PATH.
# If the install fails, the tool check below still runs and reports the missing tool with an install hint.
if (Test-Path -LiteralPath '.standards/tools/install-tools.ps1') {
    $toolDirs = @(pwsh -NoProfile -File .standards/tools/install-tools.ps1 2>$null)
    if ($toolDirs.Count -gt 0) { $env:PATH = (($toolDirs + $env:PATH) -join [IO.Path]::PathSeparator) }
}

function Assert-Tool([string]$Name, [string]$InstallHint) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "'$Name' is not installed. Install it with: $InstallHint"
    }
}

function Invoke-Step([string]$Name, [scriptblock]$Action) {
    Write-Host "==> $Name"
    & $Action
    if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit code $LASTEXITCODE)." }
}

$staged = @(git diff --cached --name-only --diff-filter=ACM)

Invoke-Step 'Synced standards unchanged' { pwsh -NoProfile -File .standards/sync.ps1 -Verify }

Invoke-Step 'Secret scan (gitleaks)' {
    Assert-Tool gitleaks 'winget install Gitleaks.Gitleaks'
    gitleaks git --pre-commit --staged --redact --no-banner --config .gitleaks.toml
}

$workflows = @($staged | Where-Object { $_ -match '^\.github/workflows/.+\.ya?ml$' })
if ($workflows.Count -gt 0) {
    Invoke-Step 'Workflow lint (actionlint)' {
        Assert-Tool actionlint 'winget install rhysd.actionlint'
        actionlint @workflows
    }
}

foreach ($dockerfile in @($staged | Where-Object { (Split-Path $_ -Leaf) -eq 'Dockerfile' })) {
    Invoke-Step "Dockerfile lint ($dockerfile)" {
        Assert-Tool hadolint 'winget install hadolint.hadolint'
        hadolint $dockerfile
    }
}

if (Test-Path -LiteralPath '.standards/checks/dotnet-checks.ps1') {
    Invoke-Step '.NET checks' { pwsh -NoProfile -File .standards/checks/dotnet-checks.ps1 }
}
if (Test-Path -LiteralPath '.standards/checks/web-checks.ps1') {
    Invoke-Step 'Web checks' { pwsh -NoProfile -File .standards/checks/web-checks.ps1 }
}
if (Test-Path -LiteralPath '.husky/local.ps1') {
    Invoke-Step 'Repo-specific checks' { pwsh -NoProfile -File .husky/local.ps1 }
}

Write-Host 'All pre-commit checks passed.'
