# Claude Code PostToolUse hook: formats a C# file after the agent edits it. Never blocks the agent.
$ErrorActionPreference = 'SilentlyContinue'
$payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
$file = [string]$payload.tool_input.file_path
if ($file -notlike '*.cs' -or -not (Test-Path -LiteralPath $file)) { exit 0 }

$solution = Get-ChildItem -File | Where-Object { $_.Extension -in '.slnx', '.sln' } | Select-Object -First 1
if (-not $solution) { exit 0 }

dotnet format $solution.FullName --include $file --no-restore *> $null
exit 0
