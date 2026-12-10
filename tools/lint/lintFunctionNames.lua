-- Reads a git diff -U0 on standard input and names each function it adds that breaks the naming rules in AGENTS.md.
--   luajit tools/lint/lintFunctionNames.lua            exits 1 when one does, for the pre-commit hook
--   luajit tools/lint/lintFunctionNames.lua --github   writes them as GitHub warnings and exits 0, for pull requests
package.path = (arg[0]:match("^(.*)/") or ".") .. "/?.lua;" .. package.path
local FunctionNameLint = require("FunctionNameLint")

local isForGithub = arg[1] == "--github"
local problems = FunctionNameLint.findProblems(io.read("*a"))

for _, problem in ipairs(problems) do
  if isForGithub then
    io.stdout:write(string.format("::warning file=%s,line=%d,title=Function name::%s %s\n", problem.path, problem.line,
      problem.name, problem.message))
  else
    io.stderr:write(string.format("%s:%d: %s %s\n", problem.path, problem.line, problem.name, problem.message))
  end
end

if #problems > 0 and not isForGithub then
  io.stderr:write("function names: " .. #problems .. " new functions break the naming rules in AGENTS.md; rename them, "
    .. "or commit with --no-verify to skip the check\n")
  os.exit(1)
end
