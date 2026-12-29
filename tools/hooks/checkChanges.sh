#!/bin/sh
# Refuses a commit that adds code breaking the rules tools/lint checks, such as function names. Run by the pre-commit hook
# tools/setup.sh installs; a commit made with --no-verify skips it.
cd "$(git rev-parse --show-toplevel)" || exit 0
lint=tools/lint/lintChanges.lua
. tools/hooks/findLua.sh
if [ -z "$interpreter" ]; then
  echo "lint: neither luajit nor lua is installed; run sh tools/setup.sh to see how to install one, or commit with --no-verify" >&2
  exit 1
fi
git diff --cached -U0 -M --diff-filter=AMR -- '*.lua' ':(exclude,attr:linguist-vendored)' \
  ':(exclude,attr:linguist-generated)' | "$interpreter" "$lint"
