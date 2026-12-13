#!/bin/sh
# Refuses a commit message that dropped or left empty a section of the commit template, .gitmessage. The sections are
# what a reviewer reads in the pull request, and a commit made with -m or --amend never opens the template, so the check
# runs on every message. Run by the commit-msg hook tools/setup.sh installs, with the message's file; a commit made
# with --no-verify skips it.
messageFile="$1"
[ -f "$messageFile" ] || exit 0
cd "$(git rev-parse --show-toplevel)" || exit 0

[ -f "$(git rev-parse --git-path MERGE_HEAD)" ] && exit 0

template=.gitmessage
[ -f "$template" ] || exit 0

# the template's headings, joined with | as awk -v takes no newlines
headings=$(grep '^##[[:space:]]' "$template" | sed 's/^##[[:space:]]*//;s/[[:space:]]*$//' | tr '\n' '|' | sed 's/|$//')
[ -n "$headings" ] || exit 0

commentChar=$(git config --get core.commentChar)
case "$commentChar" in
  ""|auto) commentChar='#' ;;
esac

# git commit -v puts the diff under a scissors line, which cleanup cuts the message at
problems=$(sed "/^[$commentChar] -* >8 -*\$/,\$d" "$messageFile" | grep -v "^[$commentChar]" | awk -v headings="$headings" '
function normalize(line) {
  sub(/^[[:space:]]*[#*]*[[:space:]]*/, "", line)
  sub(/[[:space:]]*$/, "", line)
  return line
}
BEGIN {
  headingCount = split(headings, headingNames, "|")
}
{
  line[NR] = normalize($0)
  raw[NR] = $0
}
END {
  for (h = 1; h <= headingCount; h++) {
    isHeading[headingNames[h]] = 1
  }
  if (raw[1] ~ /^(Merge |Revert |fixup!|squash!|amend!)/) {
    exit 0
  }
  for (h = 1; h <= headingCount; h++) {
    headingLine = 0
    for (i = 1; i <= NR; i++) {
      if (line[i] == headingNames[h]) {
        headingLine = i
        break
      }
    }
    if (headingLine == 0) {
      print "  missing section: " headingNames[h]
      continue
    }
    hasText = 0
    for (i = headingLine + 1; i <= NR; i++) {
      if (isHeading[line[i]]) {
        break
      }
      if (line[i] != "") {
        hasText = 1
        break
      }
    }
    if (!hasText) {
      print "  empty section: " headingNames[h]
    }
  }
}
')

if [ -n "$problems" ]; then
  echo "commit-msg: the message does not follow $template"
  echo "$problems"
  echo "commit-msg: fill the sections in; bypass only with git commit --no-verify"
  exit 1
fi
