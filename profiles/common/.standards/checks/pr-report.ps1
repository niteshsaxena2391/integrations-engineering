<#
.SYNOPSIS
    Posts the quality report as a comment on the pull request. One comment, updated on each run.
.DESCRIPTION
    Reads quality-steps.json (written by ci-checks.ps1) and coverage-result.json (written by coverage-gate.ps1)
    from the runner temp folder, and builds a markdown report. Then creates the PR comment, or updates the
    existing one, found by its hidden marker. Needs GH_TOKEN with pull-requests: write, and PR_NUMBER.
    -DryRun prints the report and posts nothing.
#>
[CmdletBinding()]
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
$marker = '<!-- quality-report -->'
$reportDir = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }
$stepsPath = Join-Path $reportDir 'quality-steps.json'
$coveragePath = Join-Path $reportDir 'coverage-result.json'

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add($marker)
$lines.Add('## Quality report')
$lines.Add('')

$steps = if (Test-Path -LiteralPath $stepsPath) { @(Get-Content -LiteralPath $stepsPath -Raw | ConvertFrom-Json) } else { @() }
$failed = @($steps | Where-Object { -not $_.passed })

if ($steps.Count -eq 0) {
    $lines.Add('**Quality gates did not run.** The job failed before the checks started. See the run log.')
} elseif ($failed.Count -gt 0) {
    $lines.Add("**Failed:** $($failed[0].name). Checks after the first failure did not run.")
} else {
    $lines.Add("**All $($steps.Count) checks passed.**")
}
$lines.Add('')

if ($steps.Count -gt 0) {
    $lines.Add('| Check | Result | Time |')
    $lines.Add('|---|---|---|')
    foreach ($step in $steps) {
        $result = if ($step.passed) { 'Passed' } else { "Failed: $($step.message)".Replace('|', '\|') }
        $icon = if ($step.passed) { '✅' } else { '❌' }
        $lines.Add("| $($step.name) | $icon $result | $($step.seconds)s |")
    }
    $lines.Add('')
}

if (Test-Path -LiteralPath $coveragePath) {
    $coverage = Get-Content -LiteralPath $coveragePath -Raw | ConvertFrom-Json
    $head = $coverage.head
    $base = $coverage.base
    $minimum = $coverage.minimum

    $lines.Add('### Branch coverage')
    $lines.Add('')
    $lines.Add('| | Covered | Valid | Branch coverage |')
    $lines.Add('|---|---:|---:|---:|')
    $lines.Add("| This change | $($head.Covered) | $($head.Valid) | **$($head.Percent)%** |")
    if ($base) {
        $lines.Add("| PR base | $($base.Covered) | $($base.Valid) | $($base.Percent)% |")
    } else {
        $lines.Add('| PR base | not measured | | |')
    }
    $lines.Add('')
    $coverageOk = [bool]$coverage.passed
    $verdict = if ($coverageOk) { '✅ passed' } else { '❌ failed' }
    $lines.Add("Minimum $minimum%, and not below the PR base. Result: $verdict.")
    $lines.Add('')

    $lines.Add('### Tests')
    $lines.Add('')
    $lines.Add('| | Passed | Failed |')
    $lines.Add('|---|---:|---:|')
    $lines.Add("| This change | $($head.TestsPassed) | $($head.TestsFailed) |")
    if ($base) { $lines.Add("| PR base | $($base.TestsPassed) | $($base.TestsFailed) |") }
    $lines.Add('')
}

$runUrl = if ($env:GITHUB_SERVER_URL -and $env:GITHUB_REPOSITORY -and $env:GITHUB_RUN_ID) {
    "$env:GITHUB_SERVER_URL/$env:GITHUB_REPOSITORY/actions/runs/$env:GITHUB_RUN_ID"
} else { '' }
if ($runUrl) { $lines.Add("[Run log and artifacts]($runUrl)") }

$bodyPath = Join-Path $reportDir 'pr-comment.md'
$body = $lines -join "`n"
Set-Content -LiteralPath $bodyPath -Value $body -Encoding utf8

if ($DryRun) {
    Write-Output $body
    exit 0
}

$repo = $env:GITHUB_REPOSITORY
$number = $env:PR_NUMBER
if (-not $repo -or -not $number) { throw 'GITHUB_REPOSITORY and PR_NUMBER must be set to post the report.' }

$existing = gh api "repos/$repo/issues/$number/comments" --paginate --jq ('.[] | select(.body | contains("' + $marker + '")) | .id') |
    Select-Object -First 1
if ($existing) {
    gh api -X PATCH "repos/$repo/issues/comments/$existing" -F "body=@$bodyPath" --silent
    Write-Host "Updated the quality report on PR #$number."
} else {
    gh api -X POST "repos/$repo/issues/$number/comments" -F "body=@$bodyPath" --silent
    Write-Host "Posted the quality report on PR #$number."
}