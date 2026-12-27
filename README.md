# integrations-engineering

Shared engineering standards for application repos: editor and analyzer settings, lint and format
configs, git hooks, secret scanning, and rules for AI agents and people working in those repos.

Each application repo declares which profiles it uses in `standards.json`. The files for those profiles
are copied into the repo during restore, so the repo can be built, tested and run without this repo
being present. Reusable CI workflows are planned for the next phase.

## What belongs here, and what does not

**Belongs here:** editor and analyzer settings, hook and check scripts, lint configs, agent rules,
the sync script, and (planned) reusable CI workflows. Nothing here is specific to one application.

**Never put here:** secrets, client IDs, tenant IDs, subscription IDs, resource group or registry names,
connection strings, or application code. Those belong in each application repo's own GitHub variables
or local settings.

## Layout

```
README.md                          this file
CHANGELOG.md                       what changed in each version
manifest.json                      profiles, and the files each profile installs
profiles/
  common/                          every repo
    .editorconfig                  editor and C# style rules
    .gitattributes                 LF line endings
    .gitleaks.toml                 secret-scan config
    .husky/task-runner.json        runs the pre-commit and commit-msg checks
    .claude/settings.json          Claude Code hooks for agents
    .standards/sync.ps1            the sync engine (see below)
    .standards/AGENTS.md           rules for agents and people
    .standards/checks/             run-pre-commit.ps1, commit-msg.ps1
    .standards/hooks/              agent hooks: block hook bypasses, format edited C# files
  dotnet/                          .NET repos
    global.json                    pins the .NET SDK
    Directory.Build.props          analyzers, warnings as errors, restore-time sync and hook install
    .config/dotnet-tools.json      Husky.Net
    .standards/checks/dotnet-checks.ps1   format, build and test
  web-assets/                      repos with CSS or JavaScript
    .standards/web/                Prettier, Stylelint and ESLint configs and their package.json
    .standards/checks/web-checks.ps1
.github/workflows/                 reusable CI workflows (planned)
```

A file's source is `profiles/<profile>/<path>`, and it is copied to `<path>` in the application repo.
For example, `profiles/common/.editorconfig` becomes `.editorconfig`.

## Profiles

| Profile | Used by | Installs |
|---|---|---|
| `common` | every repo | editor settings, line endings, secret scan, commit message check, agent rules and hooks, sync engine |
| `dotnet` | .NET repos | SDK pin, analyzer settings, format, build and test checks, Husky.Net hooks |
| `web-assets` | repos with CSS or JS | Prettier, Stylelint and ESLint, installed into `.standards/web` |

`dotnet` and `web-assets` require `common`, and the sync adds required profiles automatically.

A new stack (for example Node API or Python) is a new profile: add a folder under `profiles/`, list its
files in `manifest.json`, and document it here.

## Prerequisites

Install once per machine. Windows commands are shown; the tools are cross-platform.

| Tool | Needed for | Install (Windows) |
|---|---|---|
| PowerShell 7 | every check script | `winget install Microsoft.PowerShell` |
| Git | sync, hooks | `winget install Git.Git` |
| .NET 11 SDK | `dotnet` profile | `winget install Microsoft.DotNet.SDK.11` |
| Node.js LTS | `web-assets` profile | `winget install OpenJS.NodeJS.LTS` |
| Gitleaks | secret scan | `winget install Gitleaks.Gitleaks` |
| actionlint | workflow lint | `winget install rhysd.actionlint` |
| hadolint | Dockerfile lint | `winget install hadolint.hadolint` |

If a check cannot find one of these tools, it stops and prints the install command.

**Installed by restore, nothing to do by hand:** the Husky.Net hook tool (`dotnet tool restore`, from `.config/dotnet-tools.json`), and the web lint tools (Prettier, Stylelint, ESLint, via `npm install` into `.standards/web`).

**Required before restore:** PowerShell 7 (the restore sync runs `pwsh`, so restore fails without it), the .NET SDK named in `global.json`, and Git. Node.js is needed for the web lint tools. Restore still succeeds without it, but the web checks then stop with an install message.

**Gitleaks, actionlint and hadolint** are installed by restore on Windows. `tools/install-tools.ps1` downloads each pinned release (versions in `tools/tools.json`) from its GitHub release, checks the SHA-256 against the release's checksum file, and caches it in `%LOCALAPPDATA%\integrations-engineering\tools`. The pre-commit check puts those folders on PATH. A checksum mismatch stops the install and installs nothing. If the download fails (offline), restore warns and the pre-commit check reports the missing tool.

You can also install them yourself, with a package manager:
- winget: `winget install Gitleaks.Gitleaks`, `winget install rhysd.actionlint`, `winget install hadolint.hadolint`
- Chocolatey: `choco install gitleaks actionlint hadolint`. The Chocolatey hadolint package is 2.15.1, older than the 2.17.0 that restore pins.

No upstream project publishes these tools to NuGet or npm.

## Adding the standards to an application repo

1. Create `standards.json` in the application repo root:

   ```json
   { "version": "v1.0.0", "profiles": ["common", "dotnet"] }
   ```

2. Add `.standards/web/node_modules/` to the repo's `.gitignore` if the repo uses the `web-assets` profile.
   The `dotnet` restore step installs the web lint tools there, and they must not be committed.
3. Run `dotnet restore`. The restore step runs the sync, which fetches the tag, copies the files, and
   writes `standards.lock.json`. It also installs the git hooks.
4. Review and commit `standards.json`, `standards.lock.json` and the synced files together.

Nothing else is needed. Cloning and building the repo later does not require this repo, because the
synced files are committed.

## How sync works

`profiles/common/.standards/sync.ps1` runs from the restore step (`Directory.Build.props`):

- It reads `standards.json` and compares it with `standards.lock.json`. If the version, profile list or
  any file hash differs, it syncs. Otherwise it does nothing.
- To fetch, it clones this repo at the tag into a per-user cache (`%LOCALAPPDATA%\integrations-engineering\<tag>`).
- It copies the profile files and writes the lock with a SHA-256 hash of each file.
- Synced files are written with LF line endings. Hashes are taken over the LF text, so a Windows checkout with
  CRLF (git `autocrlf`) and a Linux checkout give the same hash.
- It removes files that an earlier version wrote and the new version no longer ships.
- With `-Verify`, it only checks, and fails if a synced file was edited by hand. The pre-commit check
  calls it this way.
- A hand edit to a synced file is reverted on the next restore, with a warning. Make the change here instead.

Restore skips the sync and hook install when the environment variable `HUSKY=0` is set. Dockerfiles and
CI set it, because they have no git hooks.

## Upgrading an application repo

1. Change `version` in `standards.json` to the new tag.
2. Run `dotnet restore`, then review the diff.
3. Fix anything the new rules report, in a separate commit.
4. Commit.

## The checks

| Check | When | Rejects |
|---|---|---|
| Synced standards unchanged | pre-commit | a synced file edited by hand, or a lock that does not match `standards.json` |
| Secret scan (Gitleaks) | pre-commit | keys, passwords or connection strings in staged changes |
| Workflow lint (actionlint) | pre-commit, when a workflow is staged | invalid GitHub workflow files |
| Dockerfile lint (hadolint) | pre-commit, when a Dockerfile is staged | Dockerfile problems |
| Format (`dotnet format --verify-no-changes`) | pre-commit, `dotnet` profile | C# that does not match `.editorconfig` |
| Build | pre-commit, `dotnet` profile | any warning, since warnings are errors |
| Tests | pre-commit, `dotnet` profile | failing tests |
| Prettier, Stylelint, ESLint | pre-commit, `web-assets` profile | formatting and lint problems in CSS and JS |
| Commit message | commit-msg | messages not in `type(scope): subject` form |

To fix a failure, read the message, fix the code, and commit again. Do not skip the hook with
`--no-verify`. The checks report problems and do not rewrite files, so run
`dotnet format <solution>` yourself when format fails.

## Repo-specific extensions

Synced files are overwritten on sync. Put local changes here instead:

| Need | Where |
|---|---|
| Different style in one folder | a nested `.editorconfig` |
| Extra build settings | `Directory.Build.local.props`, imported last so it can override the shared props |
| Extra pre-commit checks | `.husky/local.ps1`, run after the shared checks |
| Agent rules for one repo | the repo's own `AGENTS.md`, which points to the synced `.standards/AGENTS.md` |
| Extra lint or format rules | a rule in the repo's own config, if the shared config is too strict for it |

## Changing a rule

1. Edit the file in `profiles/<profile>/` in this repo.
2. Push to `main`. CI (`.github/workflows/version-bump.yml`) bumps the version, adds a `CHANGELOG.md` section, commits, and tags the commit. Do not bump or tag by hand.
3. Update `standards.json` in each application repo to the new tag, run restore, and commit.

**Version rule:** every push to `main` bumps the version. For now, every bump is a patch (`v1.0.1`, then `v1.0.2`).
CI works out the next version from the latest `vX.Y.Z` tag. The CHANGELOG section lists the commit subjects since that tag, so write clear commit subjects.
A push that does not change a shipped file still bumps the patch, so the tag always matches `main`.
Choosing minor and major bumps moves to pull requests later, and is decided there.

**Why the rule matters:** sync decides what to copy by comparing the version and file hashes. If a file
changes without a version bump, application repos keep the old copy and the change is not picked up.

**Semantic versioning, for when PRs take over:**
- Patch (`v1.0.1`): a fix that changes no check's outcome for code that already passes.
- Minor (`v1.1.0`): a new rule, check or profile, where existing code still passes.
- Major (`v2.0.0`): a rule that makes existing code fail, or a change to the sync format or the lock file.

## Agent rules and limits

AI agents read `.standards/AGENTS.md`. The synced `.claude/settings.json` also formats an edited C# file
after each edit, and blocks shell commands that skip hooks (`--no-verify`, `git commit -n`, `HUSKY=0`,
changes to `core.hooksPath`).

Local checks can be skipped. A clone that has not run `dotnet restore` has no hooks, and a person can
bypass them. Local checks reduce mistakes; they do not enforce anything. Enforcement comes from the CI
workflow and branch protection, which are the next phase.

## Status

- [x] Repo scaffold, README, manifest and changelog
- [x] `common`, `dotnet` and `web-assets` profile files
- [x] `sync.ps1`, tested locally against a scratch repo (copy, verify, hand-edit detection, repair)
- [x] Fetch from GitHub by tag, tested in `munson-api` with `v1.0.0`
- [x] Husky.Net install and restore targets, tested in `munson-api` (pre-commit checks pass; rejects a fake secret and a badly formatted file)
- [ ] Reusable CI workflow (next phase)
- [x] Tag `v1.0.0`
- [ ] Tag `v1.0.1` (in progress)
