#!/bin/sh
# Refuses a commit that adds a comment nobody judged by Comments in CONTRIBUTING.md. The hooks tools/setup.sh installs
# run it:
#   sh tools/hooks/checkComments.sh: lists the staged change's unjudged comments
#   sh tools/hooks/checkComments.sh keep [--in <commit>] <id> <fileHeader|outsideConstraint> "<reason>": keeps one
#   sh tools/hooks/checkComments.sh rewritten: lists those of the commits a rebase made, read as post-rewrite gets them
cd "$(git rev-parse --show-toplevel)" || exit 0
. tools/hooks/findLua.sh
if [ -z "$interpreter" ]; then
  echo "comments: neither luajit nor lua is installed; run sh tools/setup.sh to see how to install one, or commit with --no-verify" >&2
  exit 1
elif ! command -v node > /dev/null 2>&1; then
  echo "comments: node, which finds them with tree-sitter, is not installed; run sh tools/setup.sh to see how to install it, or commit with --no-verify" >&2
  exit 1
fi
gitDirectory=$(git rev-parse --path-format=absolute --git-common-dir)
verdictsPath="$gitDirectory/keptComments"
judge=tools/lint/judgeComments.lua
keepCommand="sh tools/hooks/checkComments.sh keep"

# Writes the diff of the Lua, shell and Python files, the files whose comments are checked
# $@: what git diff compares, such as --cached or two commits
diffCheckedFiles() {
  git diff "$@" -U0 -M --diff-filter=AMR -- '*.lua' '*.sh' '*.py'
}

if [ "$1" = "keep" ] && [ "$2" = "--in" ]; then
  diffCheckedFiles "$3^" "$3" | "$interpreter" "$judge" "$verdictsPath" "$keepCommand" "$3:" keep "$4" "$5" "$6"
elif [ "$1" = "keep" ]; then
  diffCheckedFiles HEAD | "$interpreter" "$judge" "$verdictsPath" "$keepCommand" worktree keep "$2" "$3" "$4"
elif [ "$1" = "rewritten" ]; then
  while read -r _ commit _; do
    diffCheckedFiles "$commit^" "$commit" | "$interpreter" "$judge" "$verdictsPath" "$keepCommand --in $commit" "$commit:" 2> "$gitDirectory/unjudgedComments"
    result=$?
    if [ "$result" = 2 ]; then
      cat "$gitDirectory/unjudgedComments" >&2
      break
    elif [ "$result" != 0 ]; then
      echo "The commit $(git log -1 --format='%h %s' "$commit") adds comments nobody judged:" >&2
      grep -v "^comments: " "$gitDirectory/unjudgedComments" >&2
      isAnyUnjudged=true
    fi
  done
  rm -f "$gitDirectory/unjudgedComments"
  if [ -n "$isAnyUnjudged" ]; then
    echo "comments: the rebase is done, but judge each comment above as Comments in CONTRIBUTING.md says: amend its commit to delete it, or keep it with the command under it, naming its kind" >&2
  fi
elif [ -f "$(git rev-parse --git-path MERGE_HEAD)" ]; then
  echo "comments: not checked, as a merge brings comments its own commits added"
else
  diffCheckedFiles --cached | "$interpreter" "$judge" "$verdictsPath" "$keepCommand" :
fi
