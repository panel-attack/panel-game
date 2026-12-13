#!/bin/sh
# Makes git run the checks in tools/lint on the code each commit adds, in this clone and all its worktrees:
#   sh tools/hooks/setup.sh
# A pre-commit hook of your own is kept, with the checks added as its first step; running this again changes nothing.
cd "$(git rev-parse --show-toplevel)" || exit 1
hooksDirectory=$(git config core.hooksPath)
if [ -z "$hooksDirectory" ]; then
  hooksDirectory=$(git rev-parse --git-path hooks)
fi
hook="$hooksDirectory/pre-commit"
# the hook is shared by every worktree of the clone; a branch from before checkChanges.sh runs the function name check
# it has instead, and one from before that goes on unchecked
step='hooks="$(git rev-parse --show-toplevel)/tools/hooks"; if [ -f "$hooks/checkChanges.sh" ]; then sh "$hooks/checkChanges.sh" || exit 1; elif [ -f "$hooks/checkFunctionNames.sh" ]; then sh "$hooks/checkFunctionNames.sh" || exit 1; fi'

mkdir -p "$hooksDirectory"
if [ ! -f "$hook" ]; then
  printf '#!/bin/sh\n%s\n' "$step" > "$hook"
  echo "Made $hook, which runs the lint checks"
elif grep -q "checkChanges.sh" "$hook"; then
  echo "$hook already runs the lint checks"
elif grep -q "checkFunctionNames.sh" "$hook"; then
  # the step an earlier version of this script added, which ran only the function name check
  awk -v step="$step" '/checkFunctionNames\.sh/ { print step; next } { print }' "$hook" > "$hook.new" && mv "$hook.new" "$hook"
  echo "Moved $hook to the lint checks, which include the function name check"
else
  # the step goes after the first line, which names the shell
  awk -v step="$step" 'NR == 1 { print; print step; next } { print }' "$hook" > "$hook.new" && mv "$hook.new" "$hook"
  echo "Added the lint checks to the start of $hook"
fi
chmod +x "$hook"

if ! command -v luajit > /dev/null 2>&1 && ! command -v lua > /dev/null 2>&1; then
  echo "Install luajit or lua for the check to run; until then commits go on unchecked"
fi
