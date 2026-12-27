#!/usr/bin/env bash
# Bumps the patch version of the shared standards after a push to main.
# Steps: find the latest vX.Y.Z tag, write the next patch into CHANGELOG.md,
# commit on main, tag the commit, and push both.
# Run from the repo root, with full history and tags (fetch-depth: 0).
set -euo pipefail

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

last=$(git tag -l 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | head -n 1)

if [ -z "$last" ]; then
  next="v1.0.0"
  range="HEAD"
else
  if ! [[ "$last" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    echo "Latest tag '$last' is not vX.Y.Z" >&2
    exit 1
  fi
  major="${BASH_REMATCH[1]}"
  minor="${BASH_REMATCH[2]}"
  patch="${BASH_REMATCH[3]}"
  next="v${major}.${minor}.$((patch + 1))"
  range="${last}..HEAD"
fi

if git rev-parse -q --verify "refs/tags/${next}" >/dev/null; then
  echo "Tag ${next} already exists" >&2
  exit 1
fi

notes=$(git log --no-merges --format='- %s' "$range")
if [ -z "$notes" ]; then
  notes="- Version bump with no new commits."
fi

notes_file=$(mktemp)
tmp_file=$(mktemp)
trap 'rm -f "$notes_file" "$tmp_file"' EXIT
printf '%s\n' "$notes" > "$notes_file"

# Insert the new section above the first existing "## v" heading.
# If there is none, append it at the end.
awk -v hdr="## ${next}" -v notes="$notes_file" '
  function emit(   line) {
    print hdr
    print ""
    while ((getline line < notes) > 0) print line
    close(notes)
    print ""
  }
  !done && /^## v/ { emit(); done = 1 }
  { print }
  END { if (!done) { print ""; emit() } }
' CHANGELOG.md > "$tmp_file"
mv "$tmp_file" CHANGELOG.md

git add CHANGELOG.md
git commit -m "chore(release): ${next}"
git tag -a "$next" -m "$next"

git push origin HEAD:refs/heads/main
git push origin "refs/tags/${next}"

echo "Released ${next} at $(git rev-parse --short HEAD)"
