-- Reads a git diff -U0 on standard input and names what it adds that breaks the rules in CONTRIBUTING.md the checks in
-- tools/lint enforce: function names, where class descriptions go, lines that chain or mix and and or, casts to a class, and
-- annotations that hide a nil.
--   luajit tools/lint/lintChanges.lua            exits 1 when it adds any, for the pre-commit hook
--   luajit tools/lint/lintChanges.lua --github   writes them as GitHub warnings, and exits 1 only when one hides a nil or casts to
--                                                a class, which it writes as an error, for pull requests
package.path = (arg[0]:match("^(.*)/") or ".") .. "/?.lua;" .. package.path
local ClassCastLint = require("ClassCastLint")
local ClassDescriptionLint = require("ClassDescriptionLint")
local FunctionNameLint = require("FunctionNameLint")
local LogicChainLint = require("LogicChainLint")
local SilencedNilLint = require("SilencedNilLint")

local isForGithub = arg[1] == "--github"
local diff = io.read("*a")
local checks = {
  {title = "Function name", findProblems = FunctionNameLint.findProblems},
  {title = "Class description", findProblems = ClassDescriptionLint.findProblems},
  {title = "Logic chain", findProblems = LogicChainLint.findProblems},
  {title = "Class cast", findProblems = ClassCastLint.findProblems, failsPullRequest = true},
  {title = "Silenced nil", findProblems = SilencedNilLint.findProblems, failsPullRequest = true},
}

local problemCount = 0
local isPullRequestFailed = false
for _, check in ipairs(checks) do
  for _, problem in ipairs(check.findProblems(diff)) do
    problemCount = problemCount + 1
    if isForGithub then
      local level = "warning"
      if check.failsPullRequest then
        level = "error"
        isPullRequestFailed = true
      end
      io.stdout:write(string.format("::%s file=%s,line=%d,title=%s::%s\n", level, problem.path, problem.line, check.title,
        problem.message))
    else
      io.stderr:write(string.format("%s:%d: %s\n", problem.path, problem.line, problem.message))
    end
  end
end

if isPullRequestFailed then
  os.exit(1)
elseif problemCount > 0 and not isForGithub then
  io.stderr:write("lint: " .. problemCount .. " new lines break the rules in CONTRIBUTING.md; fix them, or commit with "
    .. "--no-verify to skip the check\n")
  os.exit(1)
end
