<#
.SYNOPSIS
    Branch coverage gate: the tree must reach the minimum, and must not be below the PR base.
.DESCRIPTION
    Runs the solution's tests with coverage (XPlat Code Coverage, Cobertura, settings from coverlet.runsettings).
    Branch coverage is covered branches / valid branches, summed over all test reports.
    -BaseDir: a checkout of the PR's base branch. The same measurement runs there, and the tree must not be lower.
    A repo with no test project counts as 0%. Writes a summary to the GitHub job summary when it runs in Actions,
    and the numbers to coverage-result.json in the runner temp folder (read by pr-report.ps1).
#>
[CmdletBinding()]
param(
    [string]$BaseDir = '',
    [double]$Minimum = 80
)

$ErrorActionPreference = 'Stop'
$reportDir = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }

function Get-BranchCoverage([string]$Dir) {
    Push-Location $Dir
    try {
        $testProjects = @(Get-ChildItem -Recurse -File -Filter '*.Tests.csproj' |
            Where-Object { $_.FullName -notmatch '[\\/](bin|obj)[\\/]' })
        if ($testProjects.Count -eq 0) {
            return [pscustomobject]@{ Covered = 0; Valid = 0; Percent = 0.0; TestsPassed = 0; TestsFailed = 0; Note = 'no test project' }
        }

        $solution = Get-ChildItem -File | Where-Object { $_.Extension -in '.slnx', '.sln' } | Select-Object -First 1
        if (-not $solution) { throw "No solution file in $Dir." }

        $results = Join-Path ([IO.Path]::GetTempPath()) ("coverage-" + [guid]::NewGuid())
        $settings = @()
        if (Test-Path -LiteralPath 'coverlet.runsettings') { $settings = @('--settings', 'coverlet.runsettings') }

        $output = dotnet test $solution.FullName -c Release --collect:'XPlat Code Coverage' @settings --results-directory $results 2>&1 | ForEach-Object { "$_" }
        $output | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "Tests failed in $Dir." }

        # One summary line per test assembly: "Passed!  - Failed:     0, Passed:    45, ...".
        $testsPassed = 0
        $testsFailed = 0
        foreach ($line in $output) {
            if ($line -match '(Passed|Failed)!\s+-\s+Failed:\s+(\d+),\s+Passed:\s+(\d+)') {
                $testsFailed += [int]$matches[2]
                $testsPassed += [int]$matches[3]
            }
        }

        $reports = @(Get-ChildItem -LiteralPath $results -Recurse -File -Filter 'coverage.cobertura.xml')
        if ($reports.Count -eq 0) { throw "No coverage report was produced in $Dir." }

        $covered = 0
        $valid = 0
        foreach ($report in $reports) {
            [xml]$xml = Get-Content -LiteralPath $report.FullName -Raw
            $covered += [int]$xml.coverage.'branches-covered'
            $valid += [int]$xml.coverage.'branches-valid'
        }
        $percent = if ($valid -eq 0) { 100.0 } else { [math]::Round(100.0 * $covered / $valid, 2) }
        return [pscustomobject]@{ Covered = $covered; Valid = $valid; Percent = $percent; TestsPassed = $testsPassed; TestsFailed = $testsFailed; Note = '' }
    } finally {
        Pop-Location
    }
}

$head = Get-BranchCoverage (Get-Location).Path
Write-Host "Branch coverage: $($head.Percent)% ($($head.Covered) of $($head.Valid) branches). Minimum: $Minimum%."

$failures = @()
if ($head.Percent -lt $Minimum) {
    $failures += "Branch coverage $($head.Percent)% is below the minimum of $Minimum%."
}

$baseRow = $null
if ($BaseDir) {
    $base = Get-BranchCoverage (Resolve-Path -LiteralPath $BaseDir).Path
    Write-Host "Branch coverage on the PR base: $($base.Percent)% ($($base.Covered) of $($base.Valid) branches)."
    if ($head.Percent -lt $base.Percent) {
        $failures += "Branch coverage $($head.Percent)% is below the PR base's $($base.Percent)%."
    }
    $baseRow = $base
}

[ordered]@{ minimum = $Minimum; head = $head; base = $baseRow; passed = ($failures.Count -eq 0) } |
    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $reportDir 'coverage-result.json') -Encoding utf8

if ($env:GITHUB_STEP_SUMMARY) {
    $rows = @('| Branch coverage | Covered | Valid | Percent |', '|---|---|---|---|')
    $rows += "| This change | $($head.Covered) | $($head.Valid) | $($head.Percent)% |"
    if ($baseRow) { $rows += "| PR base | $($baseRow.Covered) | $($baseRow.Valid) | $($baseRow.Percent)% |" }
    $rows += ''
    $rows += "Minimum: $Minimum%. The change must not be below the PR base."
    Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value ($rows -join "`n")
}

if ($failures.Count -gt 0) { throw ($failures -join ' ') }
Write-Host 'Branch coverage gate passed.'