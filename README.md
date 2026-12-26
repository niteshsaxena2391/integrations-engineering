# integrations-engineering

Shared engineering standards for application repos. It holds the rules for style, analysis, tests,
git hooks, secret scanning and AI agent behaviour, so each application repo does not keep its own copy.

Application repos copy the files from a tagged version of this repo into themselves. After that they
do not need this repo to build, test or run.

## What belongs here, and what does not

**Belongs here:** editor and analyzer settings, hook scripts, lint configs, agent rules, reusable CI
workflows (planned), and the sync script.

**Never put here:** secrets, client IDs, tenant IDs, subscription IDs, resource group or registry names,
connection strings, or any code specific to one application. Those belong in each application repo's
own GitHub variables or local settings.

## Layout

```
README.md              this file
CHANGELOG.md           what changed in each version
manifest.json          profiles, and the files each profile installs
sync.ps1               installs or upgrades a repo to a tagged version (planned)
profiles/
  common/              shared by every repo: .editorconfig, .gitattributes, gitleaks config,
                       commit-msg check, AGENTS.md, agent hook scripts (planned)
  dotnet/              .NET repos: global.json, Directory.Build.props, dotnet tool manifest,
                       checks script (planned)
  web-assets/          front-end lint: Prettier, Stylelint, ESLint configs (planned)
.github/workflows/     reusable CI workflows (planned, not built yet)
```

## Profiles

| Profile | Used by | Installs |
|---|---|---|
| `common` | every repo | editor settings, line endings, secret scan config, commit message check, agent rules |
| `dotnet` | .NET API or web application repos | SDK pin, analyzer settings, format and build checks, Husky.Net hooks |
| `web-assets` | web application repos with CSS or JS | Prettier, Stylelint and ESLint for CSS, JS and Razor CSS/JS |

A new stack (for example Node API or Python) is a new profile. Add it to `manifest.json` and document it here.

## Prerequisites

Install once per machine:

| Tool | Needed for | Install (Windows) |
|---|---|---|
| .NET 11 SDK | build, format, tests | `winget install Microsoft.DotNet.SDK.11` |
| Git | everything | `winget install Git.Git` |
| Node.js LTS | `web-assets` profile | `winget install OpenJS.NodeJS.LTS` |
| Gitleaks | secret scan on commit | `winget install Gitleaks.Gitleaks` |
| actionlint | GitHub workflow lint | `winget install rhysd.actionlint` |
| hadolint | Dockerfile lint | `winget install hadolint.hadolint` |

If a hook cannot find one of these tools, it stops and prints the install command.

## Adding the standards to an application repo

1. Create `standards.json` in the repo root:

   ```json
   { "version": "v1.0.0", "profiles": ["common", "dotnet"] }
   ```

2. Run `sync.ps1` from this repo, pointing it at the application repo (planned). It copies the files
   for the named profiles into the repo and writes `standards.lock.json` with a hash of each file.
3. Commit the synced files, `standards.json` and `standards.lock.json` together.
4. Install the git hooks: `dotnet restore` does this automatically (planned).

## Upgrading an application repo

1. Change `version` in `standards.json` to the new tag.
2. Run `sync.ps1` again and review the diff.
3. Fix anything the new rules report, in a separate commit.
4. Commit.

## The checks

| Check | When | Rejects |
|---|---|---|
| Synced files unchanged | pre-commit | a synced file edited by hand (hash differs from `standards.lock.json`) |
| Secret scan (Gitleaks) | pre-commit | keys, passwords or connection strings in staged changes |
| Format (`dotnet format --verify-no-changes`) | pre-commit | C# not matching `.editorconfig` |
| Lint (CSS/JS/workflow/Dockerfile) | pre-commit | staged files with lint errors |
| Build | pre-commit | any build warning, since warnings are errors |
| Tests | pre-commit | failing tests |
| Commit message | commit-msg | messages not in `type(scope): subject` form |

To fix a failure, read the message it prints, fix the code, and commit again. Do not skip the hook with
`--no-verify`. Hooks check; they do not rewrite files, so run `dotnet format` yourself when format fails.

## Repo-specific extensions

Shared files are overwritten on sync. Put local changes here instead:

| Need | Where |
|---|---|
| Different style in one folder | a nested `.editorconfig` |
| Extra build settings | `Directory.Build.local.props`, imported by the shared props |
| Extra commit checks | `.husky/local.ps1`, run by the shared checks script |
| Agent notes for one repo | the repo's `AGENTS.md`, which points to the synced `.standards/AGENTS.md` |

## Changing a rule

1. Edit the rule in this repo.
2. Add an entry to `CHANGELOG.md`.
3. Tag a new version.
4. Sync the application repos to that tag, and commit the result in each.

**Versioning:**
- Patch (`v1.0.1`): a fix that changes no rule's outcome.
- Minor (`v1.1.0`): a new rule or a new profile, with existing code still passing.
- Major (`v2.0.0`): a rule that makes existing code fail, or a change to the sync format.

## Agent rules and limits

AI agents follow `AGENTS.md`. The agent settings also format an edited file and refuse commands that skip
hooks (`--no-verify`, `HUSKY=0`, changes to `core.hooksPath`).

Local checks can be skipped. A clone that never ran `dotnet restore` has no hooks, and a person can
bypass them. Local checks reduce mistakes; they do not enforce anything. Enforcement comes from the CI
workflow and branch protection, which are the next phase.

## Status

- [x] Repo scaffold and this README
- [ ] `manifest.json`, `CHANGELOG.md`
- [ ] `common`, `dotnet`, `web-assets` profiles
- [ ] `sync.ps1`
- [ ] Reusable CI workflow (next phase)
- [ ] First tag `v1.0.0` (waiting for approval)
