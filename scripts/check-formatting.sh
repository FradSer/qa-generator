#!/usr/bin/env bash
# Keep pre-existing formatting drift out of functional patches. Fail on every
# newly unformatted file, including a clean file edited in this change.
set -euo pipefail
base=${BASE:-HEAD}
if [[ "$base" =~ ^0+$ ]]; then
  base=$(git rev-parse HEAD^)
fi
git rev-parse --verify --quiet "$base^{commit}" >/dev/null
while IFS= read -r -d '' file; do
  case "$file" in
    *.ts|*.tsx|*.js|*.mjs|*.cjs|*.css|*.json|*.md|*.yml|*.yaml) ;;
    *) continue ;;
  esac
  if node_modules/.bin/prettier --check "./$file"; then
    continue
  else
    status=$?
  fi
  if (( status != 1 )) || ! git cat-file -e "$base:$file" 2>/dev/null; then
    exit "$status"
  fi
  if git show "$base:$file" | node_modules/.bin/prettier --check --stdin-filepath "$file"; then
    exit 1
  else
    [[ $? == 1 ]] || exit 2
  fi
  echo "Formatting drift predates this change in $file"
done < <(git diff --name-only --diff-filter=AMR -z "$base" HEAD)
