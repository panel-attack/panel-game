#!/bin/sh
# Sets up a clone and all its worktrees as CONTRIBUTING.md says:
#   sh tools/setup.sh
# Running it again updates the checks and keeps hooks of your own.
cd "$(git rev-parse --show-toplevel)" || exit 1

# Prints the command that installs the programs with this system's package manager, or where to get them
# $@: the programs, as Homebrew names them
printInstallCommand() {
  if command -v brew > /dev/null 2>&1; then
    echo "  brew install $*"
  elif command -v apt-get > /dev/null 2>&1; then
    echo "  sudo apt-get install $*"
  elif command -v dnf > /dev/null 2>&1; then
    echo "  sudo dnf install $*"
  elif command -v pacman > /dev/null 2>&1; then
    echo "  sudo pacman -S $*"
  else
    echo "  $* from your package manager"
  fi
}

. tools/hooks/findLua.sh
if [ -z "$interpreter" ]; then
  echo "The checks run on Lua. Install it, then run this again:"
  printInstallCommand luajit
  exit 1
fi

hooksDirectory=$(git config core.hooksPath)
if [ -z "$hooksDirectory" ]; then
  hooksDirectory=$(git rev-parse --git-path hooks)
fi
mkdir -p "$hooksDirectory"

# Puts a step in a hook in place of the line naming the step's script or file, which an earlier version of this script
# may have written, or else after the hook's first line, which names the shell
# $1: the hook's name; $2: a pattern only the step's line matches; $3: the step; $4: what it does, for the message
setStep() {
  hook="$hooksDirectory/$1"
  if [ ! -f "$hook" ]; then
    printf '#!/bin/sh\n' > "$hook"
  fi
  if grep -q "$2" "$hook"; then
    awk -v pattern="$2" -v step="$3" '$0 ~ pattern { print step; next } { print }' "$hook" > "$hook.new"
  else
    awk -v step="$3" 'NR == 1 { print; print step; next } { print }' "$hook" > "$hook.new"
  fi
  mv "$hook.new" "$hook"
  chmod +x "$hook"
  echo "$hook $4"
}

# the hooks are shared by every worktree of the clone, so each step runs the script of the branch checked out; a branch
# from before checkChanges.sh runs the function name check it has instead, and one from before a check goes on without it
setStep pre-commit 'checkFunctionNames[.]sh' 'hooks="$(git rev-parse --show-toplevel)/tools/hooks"; if [ -f "$hooks/checkChanges.sh" ]; then sh "$hooks/checkChanges.sh" || exit 1; elif [ -f "$hooks/checkFunctionNames.sh" ]; then sh "$hooks/checkFunctionNames.sh" || exit 1; fi' \
  "checks the lint rules"
setStep commit-msg 'checkCommitMessage[.]sh' 'script="$(git rev-parse --show-toplevel)/tools/hooks/checkCommitMessage.sh"; [ ! -f "$script" ] || sh "$script" "$1" || exit 1' \
  "checks that the message keeps the sections of .gitmessage"
setStep prepare-commit-msg '[.]gitmessage' 'template="$(git rev-parse --show-toplevel)/.gitmessage"; [ -n "$2" ] || [ ! -f "$template" ] || { cat "$template" "$1" > "$1.new" && mv "$1.new" "$1"; }' \
  "starts each message from .gitmessage"

git config core.commentChar ";"
echo "Commit messages mark the notes stripped at commit time with ;"

