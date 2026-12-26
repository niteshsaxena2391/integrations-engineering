# Agent and contributor rules

These rules apply to every person and AI agent working in a repo that uses integrations-engineering.
This file is synced from the shared repo. Do not edit it in an application repo.

## Commands

- Restore: `dotnet restore` (also syncs the standards and installs the git hooks)
- Format check: `dotnet format <solution> --verify-no-changes`
- Build and test: `dotnet build <solution>`, `dotnet test <solution>`
- Hooks run on every commit: synced-file check, secret scan, workflow and Dockerfile lint,
  .NET checks, web checks, and repo-specific checks in `.husky/local.ps1`

## Rules

1. Never skip hooks: no `--no-verify`, no `git commit -n`, no `HUSKY=0` outside Dockerfiles and CI, no changes to `core.hooksPath`.
2. Never edit synced files by hand. The files are listed in `standards.lock.json`. A change goes to the shared repo, with a new version, and then the repo syncs.
3. Follow `.editorconfig`. Run `dotnet format` before committing C# changes.
4. Commit messages use Conventional Commits: `type(scope): subject`, for example `feat(api): add review paging`. Types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert. Subject at most 72 characters.
5. Do not commit or push unless the user asks in that message. Pushes to the main branch can trigger deployments.
6. Never commit secrets: keys, passwords, connection strings, tokens. Use environment variables or the platform's secret store.
7. Add or update tests for logic you change. Keep the build free of warnings; warnings are errors.
8. Repo-specific rules go in the repo's own `AGENTS.md`, which is not synced.
