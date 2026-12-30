# Changelog

All notable changes to the shared standards. Every push to `main` bumps the version. Patch only, for now;
minor and major are decided in pull requests (see README, "Version rule").

## v1.0.9

- feat(dotnet): pin the Azure Functions SDK version in global.json

## v1.0.8

- feat(checks): quality report on the PR, PR title and conflict marker checks

## v1.0.7

- feat(checks): branch coverage gate for CI

## v1.0.6

- fix(sync): silence detached HEAD advice when cloning the tag
- fix(hooks): run pre-commit and commit-msg hooks on commit

## v1.0.5

- feat(tools): install lint tools on Linux and add CI quality gates

## v1.0.4

- docs: document restore-installed linters and Chocolatey install
- fix(hooks): put installed lint tools on PATH in pre-commit
- feat(dotnet): run lint tool install during restore
- feat(tools): install pinned gitleaks, actionlint and hadolint on restore

## v1.0.3

- style(profiles): format JSON files with Prettier
- feat(web-assets): ship ignore files and fix lint config
- fix(sync): write and hash LF line endings

## v1.0.2

- ci: bump patch version and tag on every push to main

## v1.0.1

- `dotnet` restore targets now run on `dotnet restore`, not only on `msbuild -t:Restore`.
- `sync.ps1` works without `-Target`: it uses the repo above the script, or the current folder.
- Documentation generation is on, so IDE0005 (unused usings) runs during build. CS1591 is suppressed.

## v1.0.0

- Added the `common`, `dotnet` and `web-assets` profiles.
- Added `sync.ps1`, which copies the profile files into an application repo and writes
  `standards.lock.json`. It runs from the .NET restore step, and can also check that synced
  files are unchanged.
- Added the pre-commit and commit-message checks, the agent hooks and agent rules.
