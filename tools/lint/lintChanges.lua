-- Reads a git diff -U0 on standard input and names what it adds that breaks the rules in CONTRIBUTING.md the checks in
-- tools/lint enforce: function names, and assignments that chain and and or.
--   luajit tools/lint/lintChanges.lua            exits 1 when it adds any, for the pre-commit hook
--   luajit tools/lint/lintChanges.lua --github   writes them as GitHub warnings and exits 0, for pull requests
package.path = (arg[0]:match("^(.*)/") or ".") .. "/?.lua;" .. package.path
local FunctionNameLint = require("FunctionNameLint")
local LogicChainLint = require("LogicChainLint")

local isForGithub = arg[1] == "--github"
local diff = io.read("*a")
local checks = {
  {title = "Function name", findProblems = FunctionNameLint.findProblems},
  {title = "Logic chain", findProblems = LogicChainLint.findProblems},
}

local problemCount = 0
for _, check in ipairs(checks) do
  for _, problem in ipairs(check.findProblems(diff)) do
    problemCount = problemCount + 1
    if isForGithub then
      io.stdout:write(string.format("::warning file=%s,line=%d,title=%s::%s\n", problem.path, problem.line, check.title,
        problem.message))
    else
      io.stderr:write(string.format("%s:%d: %s\n", problem.path, problem.line, problem.message))
    end
  end
end

if problemCount > 0 and not isForGithub then
  io.stderr:write("lint: " .. problemCount .. " new lines break the rules in CONTRIBUTING.md; fix them, or commit with "
    .. "--no-verify to skip the check\n")
  os.exit(1)
end
