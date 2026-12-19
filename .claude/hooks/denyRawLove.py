#!/usr/bin/env python3
"""PreToolUse hook: a Bash command that starts love directly is refused, with the alternative."""
import json
import re
import sys

HEREDOC = re.compile(r"<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n.*?\n\s*\1\s*(\n|$)", re.DOTALL)
QUOTED = re.compile(r'"[^"]*"|\'[^\']*\'')
COMMAND_START = r"(?:^|[;&|(])\s*(?:(?:then|do|else|\{|!)\s+)?"
QUOTED_COMMAND_WORD = re.compile(r"(" + COMMAND_START + r"|\s-a\s+)([\"'])([^\"'\s]+)\2", re.MULTILINE)
LOVE_COMMAND = re.compile(
    COMMAND_START + r"(?:(?:\w+=\S*|nohup|exec|env|time|command|sudo)\s+)*(?:\S*/)?love(?:11)?(?:\s|$)"
    r"|" + COMMAND_START + r"open\s[^;&|\n]*(?:-a\s+love(?:11)?(?:\s|$)|[\s/]love\.app)",
    re.MULTILINE)


def startsLove(command):
    """Returns whether the command starts love, outside heredoc bodies and quoted text."""
    commands = QUOTED_COMMAND_WORD.sub(r"\1\3", HEREDOC.sub("\n", command))
    return LOVE_COMMAND.search(QUOTED.sub("", commands)) is not None


if __name__ == "__main__":
    if startsLove(json.load(sys.stdin).get("tool_input", {}).get("command", "")):
        print("Do not run love directly: it saves into the player's profile. Use panelAttackControl instead\n"
              "(test, verifyReplays, launch, run, cpu/missions, cpu/vsSelf, cpu/tournament, cpu/watch, ...).\n"
              "See panelAttackControl list.", file=sys.stderr)
        sys.exit(2)
