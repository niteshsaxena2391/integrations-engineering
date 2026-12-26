# commit-msg hook: the subject line must follow Conventional Commits, e.g. "feat(api): add review paging".
$ErrorActionPreference = 'Stop'
$messageFile = Join-Path (git rev-parse --git-dir) 'COMMIT_EDITMSG'
$subject = Get-Content -LiteralPath $messageFile |
    Where-Object { $_ -and -not $_.StartsWith('#') } |
    Select-Object -First 1

if (-not $subject -or $subject -match '^(Merge|Revert) ') { exit 0 }

$pattern = '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9][a-z0-9-]*\))?!?: \S.{0,71}$'
if ($subject -notmatch $pattern) {
    [Console]::Error.WriteLine('Commit message must follow Conventional Commits: type(scope): subject')
    [Console]::Error.WriteLine("  Got: $subject")
    [Console]::Error.WriteLine('  Types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert.')
    [Console]::Error.WriteLine('  Scope is optional. Subject is at most 72 characters.')
    exit 1
}
