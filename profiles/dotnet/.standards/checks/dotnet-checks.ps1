# .NET checks for the pre-commit hook and CI: format, build (warnings are errors), tests.
$ErrorActionPreference = 'Stop'

$solution = Get-ChildItem -File | Where-Object { $_.Extension -in '.slnx', '.sln' } | Select-Object -First 1
if (-not $solution) {
    Write-Host 'No solution file in the repo root; skipping .NET checks.'
    exit 0
}

Write-Host '==> dotnet format (verify)'
dotnet format $solution.FullName --verify-no-changes --no-restore
if ($LASTEXITCODE -ne 0) { throw "Formatting differs from .editorconfig. Fix with: dotnet format $($solution.Name)" }

Write-Host '==> dotnet build'
dotnet build $solution.FullName --configuration Release --no-restore
if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }

Write-Host '==> dotnet test'
dotnet test $solution.FullName --configuration Release --no-build
if ($LASTEXITCODE -ne 0) { throw 'Tests failed.' }
