# Claude Code PreToolUse hook: blocks shell commands that would bypass the git hooks.
# Claude Code sends the tool call as JSON on stdin. Exit code 2 blocks the call and shows the message to the agent.
$ErrorActionPreference = 'Stop'
$payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
$command = [string]$payload.tool_input.command

$blocked = @(
    @{ Pattern = '--no-verify';            Reason = '--no-verify skips the git hooks' },
    @{ Pattern = 'git\s+commit\b.*\s-n(\s|$)'; Reason = 'git commit -n skips the git hooks' },
    @{ Pattern = 'HUSKY\s*=\s*0';          Reason = 'HUSKY=0 turns off the restore-time sync and hook install' },
    @{ Pattern = 'core\.hooksPath';        Reason = 'changing core.hooksPath bypasses the checks' }
)

foreach ($rule in $blocked) {
    if ($command -match $rule.Pattern) {
        [Console]::Error.WriteLine("Blocked: $($rule.Reason). Fix the failing check instead. See .standards/AGENTS.md.")
        exit 2
    }
}
exit 0
