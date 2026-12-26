# Changelog

All notable changes to the shared standards. Versions follow the rules in README.md.

## Unreleased

- Added the `common`, `dotnet` and `web-assets` profiles.
- Added `sync.ps1`, which copies the profile files into an application repo and writes
  `standards.lock.json`. It runs from the .NET restore step, and can also check that synced
  files are unchanged.
- Added the pre-commit and commit-message checks, the agent hooks and agent rules.
