#!/bin/sh
# Refuses a commit that adds code breaking the rules tools/lint checks, such as function names. Run by the pre-commit hook
# tools/hooks/setup.sh installs; a commit made with --no-verify skips it.
cd "$(git rev-parse --show-toplevel)" || exit 0
lint=tools/lint/lintChanges.lua
interpreter=
for candidate in luajit lua lua5.1 lua5.4 lua5.3 lua5.2; do
  if command -v "$candidate" > /dev/null 2>&1; then
    interpreter=$candidate
    break
  fi
done
if [ -z "$interpreter" ]; then
  echo "lint: not checked, as neither luajit nor lua is installed"
  exit 0
fi
git diff --cached -U0 -M --diff-filter=AMR -- '*.lua' | "$interpreter" "$lint"
