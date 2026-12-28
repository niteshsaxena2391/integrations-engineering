# Quality gates for CI. Runs the same checks as the pre-commit runner, on the whole repo and its history.
# Stops at the first failure. Needs a checkout with full history (fetch-depth: 0) for the secret scan.
# Each step is recorded in quality-steps.json in the runner temp folder, for pr-report.ps1.
# PR_TITLE (set on pull requests) is checked against Conventional Commits.
$ErrorActionPreference = 'Stop'

$reportDir = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
$stepsPath = Join-Path $reportDir 'quality-steps.json'
$steps = [System.Collections.Generic.List[object]]::new()

function Save-Steps { $steps | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $stepsPath -Encoding utf8 }

function Invoke-Step([string]$Name, [scriptblock]$Action) {
    Write-Host "==> $Name"
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $global:LASTEXITCODE = 0
    try {
        & $Action
        if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit code $LASTEXITCODE)." }
    } catch {
        $steps.Add([pscustomobject]@{ name = $Name; passed = $false; seconds = [math]::Round($timer.Elapsed.TotalSeconds, 1); message = $_.Exception.Message })
        Save-Steps
        throw
    }
    $steps.Add([pscustomobject]@{ name = $Name; passed = $true; seconds = [math]::Round($timer.Elapsed.TotalSeconds, 1); message = '' })
    Save-Steps
}

# Lint tools pinned in tools/tools.json. Their folders go first on PATH.
if (Test-Path -LiteralPath '.standards/tools/install-tools.ps1') {
    $toolDirs = @(pwsh -NoProfile -File .standards/tools/install-tools.ps1)
    if ($toolDirs.Count -gt 0) { $env:PATH = (($toolDirs + $env:PATH) -join [IO.Path]::PathSeparator) }
}

if ($env:PR_TITLE) {
    Invoke-Step 'PR title follows Conventional Commits' {
        $pattern = '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9][a-z0-9-]*\))?!?: \S.{0,71}$'
        if ($env:PR_TITLE -notmatch $pattern) {
            throw "PR title must be type(scope): subject, with a subject of at most 72 characters. Got: $env:PR_TITLE"
        }
    }
}

Invoke-Step 'Synced standards match standards.json' { pwsh -NoProfile -File .standards/sync.ps1 -Verify }

Invoke-Step 'Secret scan (gitleaks, full history)' {
    gitleaks git --redact --no-banner --config .gitleaks.toml
}

Invoke-Step 'No merge conflict markers in tracked files' {
    $hits = @(git grep -nE '^(<{7}( |$)|>{7}( |$)|={7}$)' -- .)
    $global:LASTEXITCODE = 0   # git grep exits 1 when nothing matches, which is the passing case
    if ($hits.Count -gt 0) {
        $hits | ForEach-Object { Write-Host $_ }
        throw 'Merge conflict markers found in tracked files.'
    }
}

Invoke-Step 'Workflow lint (actionlint)' {
    actionlint
}

$dockerfiles = @(git ls-files | Where-Object { (Split-Path $_ -Leaf) -eq 'Dockerfile' })
foreach ($dockerfile in $dockerfiles) {
    Invoke-Step "Dockerfile lint ($dockerfile)" { hadolint $dockerfile }
}

if (Test-Path -LiteralPath '.standards/checks/dotnet-checks.ps1') {
    Invoke-Step '.NET checks (format, build, test)' { pwsh -NoProfile -File .standards/checks/dotnet-checks.ps1 }
}
if (Test-Path -LiteralPath '.standards/checks/coverage-gate.ps1') {
    # On a pull request, COVERAGE_BASE_DIR is a checkout of the base branch: the change must not be below it.
    Invoke-Step 'Branch coverage (minimum 80%, not below the PR base)' { pwsh -NoProfile -File .standards/checks/coverage-gate.ps1 -BaseDir "$env:COVERAGE_BASE_DIR" }
}
if (Test-Path -LiteralPath '.standards/checks/web-checks.ps1') {
    Invoke-Step 'Web checks (Prettier, Stylelint, ESLint)' { pwsh -NoProfile -File .standards/checks/web-checks.ps1 }
}

Write-Host 'All quality gates passed.'