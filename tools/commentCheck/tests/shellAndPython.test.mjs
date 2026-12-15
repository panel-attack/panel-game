import assert from "node:assert/strict";
import { test } from "node:test";
import { findKeepProblem, findUnjudged } from "../lib/judgeComments.mjs";
import { DEFAULT_SETTINGS, describe, describeUnjudged, findAdded, findInFile, makeDiff } from "./helpers.mjs";

test("shell comments are found, but not hashes in words or directives", () => {
  const comments = findAdded(makeDiff("tools/check.sh", "@@ -0,0 +1,8 @@", [
    "+#!/bin/sh", "+# Checks the staged files", "+echo \"# not this\" '# nor this' \\# ${#files} $# a#b",
    "+count=0 # the files seen", "+# shellcheck disable=SC2086", "+for file in $files; do", "+  # each file once",
    "+done",
  ]));
  assert.equal(describe(comments), "tools/check.sh:2 # Checks the staged files, tools/check.sh:4 # the files seen, "
    + "tools/check.sh:7 # each file once");
});

test("Python comments are found, but not hashes in strings or directives", () => {
  const comments = findAdded(makeDiff("tools/deny.py", "@@ -0,0 +1,6 @@", [
    "+#!/usr/bin/env python3", "+# Refuses a command", "+pattern = r\"#[^\\n]*\" + '#' + \"\\\"#\"",
    "+import re  # noqa: F401", "+command = input()  # the whole command", "+# -*- coding: utf-8 -*-",
  ]));
  assert.equal(describe(comments), "tools/deny.py:2 # Refuses a command, tools/deny.py:5 # the whole command");
});

test("commented-out shell and Python code is marked", () => {
  const shell = findAdded(makeDiff("build.sh", "@@ -0,0 +1,7 @@", [
    "+# count=0", "+x=1", "+# if [ -z \"$x\" ]; then", "+x=2", "+# fi", "+x=3", "+# if the build fails, run it again",
  ]));
  assert.equal(describe(shell), "build.sh:1 # count=0 (code), build.sh:3 # if [ -z \"$x\" ]; then (code), "
    + "build.sh:5 # fi (code), build.sh:7 # if the build fails, run it again");
  const python = findAdded(makeDiff("tools/deny.py", "@@ -0,0 +1,9 @@", [
    "+# import json", "+x = 1", "+# print(command)", "+x = 2", "+# if match:", "+x = 3",
    "+# from the start of the command", "+x = 4", "+# def deny(command):",
  ]));
  assert.equal(describe(python), "tools/deny.py:1 # import json (code), tools/deny.py:3 # print(command) (code), "
    + "tools/deny.py:5 # if match: (code), tools/deny.py:7 # from the start of the command, "
    + "tools/deny.py:9 # def deny(command): (code)");
});

test("short docs above shell and Python functions pass", () => {
  const shell = ["# Writes the diff of the commit", "diffCommit() {", "}", "# Sets the step", "function setStep {", "}",
    "# the hooks folder", "hooks=.git/hooks"];
  const python = ["# Returns the command without its quoted text", "def strip(command):", "    pass",
    "# Draws the garbage", "@cache", "def draw():", "    pass", "# Holds the replays", "class Replays:", "    pass",
    "# the pattern", "PATTERN = 1"];
  const comments = [...findInFile("tools/setup.sh", shell), ...findInFile("tools/deny.py", python)];
  assert.equal(describeUnjudged(comments), "tools/setup.sh:7 # the hooks folder, tools/deny.py:11 # the pattern");
});

test("a shell or Python file header starts under the #! line", () => {
  const shell = ["#!/bin/sh", "# Sets up a clone", "set -e", "# the hooks"];
  const python = ["#!/usr/bin/env python3", "# Refuses a command", "import re"];
  const diff = makeDiff("tools/setup.sh", "@@ -0,0 +1,4 @@", shell.map((line) => `+${line}`))
    + makeDiff("tools/deny.py", "@@ -1,0 +2 @@", [`+${python[1]}`]);
  const comments = findAdded(diff, {"tools/setup.sh": shell, "tools/deny.py": python});
  assert.equal(describe(comments), "tools/setup.sh:2 # Sets up a clone, tools/setup.sh:4 # the hooks, "
    + "tools/deny.py:2 # Refuses a command");
  assert.equal(findKeepProblem(comments[0], "fileHeader", "how to run it", DEFAULT_SETTINGS), null);
  assert.ok(findKeepProblem(comments[1], "fileHeader", "how to run it", DEFAULT_SETTINGS));
  assert.equal(findKeepProblem(comments[2], "fileHeader", "how to run it", DEFAULT_SETTINGS), null);
});

test("Python docstrings are judged like comments", () => {
  const comments = findInFile("tools/deny.py", [
    "#!/usr/bin/env python3", "\"\"\"Refuses a command.\"\"\"", "import re", "PATTERN = \"\"\"", "# not a comment",
    "\"\"\"", "def deny(command):", "    \"\"\"Returns whether the command starts the game.\"\"\"", "    return True",
    "def explain(", "    command,", "):", "    r\"\"\"One", "    two", "    three", "    four\"\"\"", "class Thing:",
    "    '''Holds things.'''", "x = 1", "\"\"\"a bare string\"\"\"",
  ]);
  const unjudged = findUnjudged(comments, new Map(), DEFAULT_SETTINGS);
  assert.equal(describe(unjudged.map((judgment) => judgment.comment)), "tools/deny.py:2 \"\"\"Refuses a command.\"\"\", "
    + "tools/deny.py:13 r\"\"\"One / two / three / four\"\"\", tools/deny.py:20 \"\"\"a bare string\"\"\"");
  assert.equal(findKeepProblem(unjudged[0].comment, "fileHeader", "how to run it", DEFAULT_SETTINGS), null);
  assert.equal(unjudged[1].comment.docType, "functionDoc");
  assert.equal(unjudged[1].problem, "tooLong");
  assert.ok(findKeepProblem(unjudged[2].comment, "fileHeader", "how to run it", DEFAULT_SETTINGS));
  assert.equal(comments.find((comment) => comment.line === 18).docType, "classDoc");
});

test("a docstring changed in part is judged whole", () => {
  const file = ["\"\"\"Refuses a command", "that starts the game.", "\"\"\"", "import re"];
  const partly = findAdded(makeDiff("tools/deny.py", "@@ -2 +2 @@", ["-that runs the game.", "+that starts the game."]),
    {"tools/deny.py": file});
  const whole = findInFile("tools/deny.py", file);
  assert.equal(describe(partly), "tools/deny.py:1 \"\"\"Refuses a command / that starts the game. / \"\"\"");
  assert.equal(partly[0].id, whole[0].id);
});

test("strings and heredocs spanning lines hold no comments", () => {
  const python = findInFile("tools/deny.py", ["call(", "    \"\"\"an argument\"\"\",", "    \"\"\"another\"\"\"", ")",
    "x = (1 +", "  2)", "\"\"\"a bare string\"\"\"", "y = \"\"\"# not a comment", "\"\"\" # a comment after it"]);
  const shell = findInFile("tools/setup.sh", ["cat > hook <<'EOF'", "#!/bin/sh", "# inside the heredoc", "EOF",
    "cat <<<x # a here-string's comment"]);
  assert.equal(describe([...python, ...shell]), "tools/deny.py:7 \"\"\"a bare string\"\"\", "
    + "tools/deny.py:9 # a comment after it, tools/setup.sh:5 # a here-string's comment");
});

test("only real heredocs hide lines", () => {
  const comments = findInFile("tools/build.sh", ["echo \"use <<EOF here\"", "# after a quoted marker", "y=$((1 << n))",
    "# after a shift", "x=1", "(( n > 1 )) && cat <<EOF", "# heredoc text", "EOF", "# after the heredoc"]);
  assert.equal(describe(comments), "tools/build.sh:2 # after a quoted marker, tools/build.sh:4 # after a shift, "
    + "tools/build.sh:9 # after the heredoc");
});

test("Python prose with an equals sign is not code", () => {
  const comments = findAdded(makeDiff("tools/deny.py", "@@ -0,0 +1,4 @@", [
    "+# total = the widths of every column", "+x = 1", "+# total = sum(widths)", "+y = 2",
  ]));
  assert.equal(describe(comments), "tools/deny.py:1 # total = the widths of every column, "
    + "tools/deny.py:3 # total = sum(widths) (code)");
});

test("docstrings under brackets in strings or continued lines pass", () => {
  const comments = findInFile("tools/deny.py", ["def f(x=\")\"):", "    \"\"\"Returns x.\"\"\"", "    return x",
    "y = \\", "    \"\"\"a value\"\"\"", "z = 1"]);
  assert.equal(describeUnjudged(comments), "");
});

test("other files are left alone", () => {
  const comments = findAdded(makeDiff(".github/workflows/checks.yml", "@@ -0,0 +1 @@", ["+# the checks"]));
  assert.equal(describe(comments), "");
});

test("shell heredocs and ANSI-C strings hold no comments", () => {
  const comments = findInFile("tools/build.sh", ["cat <<\\EOF", "# inside an escaped heredoc", "EOF",
    "cat <<-\"END\"", "\t# inside a quoted heredoc", "\tEND", "cat <<EOF", "EOF", "# after an empty heredoc",
    "x=$'it\\'s # not a comment' # a comment after it"]);
  assert.equal(describe(comments), "tools/build.sh:9 # after an empty heredoc, tools/build.sh:10 # a comment after it");
});

test("Python prefixed and nested strings hold no comments", () => {
  const comments = findInFile("tools/deny.py", ["x = f\"{\"#\"}\" # after an f-string",
    "y = rb'#' # after a raw byte string", "z = f\"{d[\"#\"]}\" # after a nested quote"]);
  assert.equal(describe(comments), "tools/deny.py:1 # after an f-string, tools/deny.py:2 # after a raw byte string, "
    + "tools/deny.py:3 # after a nested quote");
});
