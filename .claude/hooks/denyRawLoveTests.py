#!/usr/bin/env python3
"""Run from the repository's root: python3 .claude/hooks/denyRawLoveTests.py"""
import sys

sys.path.insert(0, ".claude/hooks")
from denyRawLove import startsLove

STARTS_LOVE = [
    "love .",
    "cd x && love .",
    "echo hi\nlove .",
    "cat > f <<END\ntext\nEND\nlove .",
    "/Applications/love.app/Contents/MacOS/love .",
    "open -n -a love .",
    "nohup love . &",
    "VAR=1 love .",
    "exec love11 .",
    '"/Applications/love.app/Contents/MacOS/love" .',
    'open -a "love" .',
    "if x; then love .; fi",
    "{ love .; }",
    "open /Applications/love.app --args .",
]
LEAVES_LOVE_ALONE = [
    "cat > f <<'END'\nlove .\ncd x && love .\nEND\nls",
    'grep "love ." f',
    "panelAttackControl test",
    "lovely",
    "cd ../love-repo && make",
    "ls /Applications/love.app",
    "git log | grep love",
    'echo "then love"',
]
wrong = [command for command in STARTS_LOVE if not startsLove(command)]
wrong += [command for command in LEAVES_LOVE_ALONE if startsLove(command)]
for command in wrong:
    print("wrong:", repr(command))
testCount = len(STARTS_LOVE) + len(LEAVES_LOVE_ALONE)
print(f"{testCount - len(wrong)} of {testCount} love hook tests passed")
sys.exit(1 if wrong else 0)
