-- Lists the comments a git diff -U0 on standard input adds that nobody judged, exiting 1 if any and 2 if node couldn't
-- run findComments.mjs, or keeps one:
--   luajit tools/lint/judgeComments.lua <verdicts file> <keep command> <files> [keep <id> <kind> <reason>]
-- The keep command is what the listing says to run. Files is where the changed files are read: worktree, or a git
-- object prefix such as : for the staged files or <commit>: for a commit's.
package.path = (arg[0]:match("^(.*)/") or ".") .. "/?.lua;" .. package.path
local CommentLint = require("CommentLint")

local verdictsPath = arg[1]
local keepCommand = arg[2]
local filesSource = arg[3]

---@param path string
---@return string[]?
local function readFileLines(path)
  local file
  if filesSource == "worktree" then
    file = io.open(path, "r")
  else
    file = io.popen("git show " .. CommentLint.escapeForShell(filesSource .. path) .. " 2>/dev/null", "r")
  end
  if not file then
    return nil
  end
  local lines = {}
  for line in file:lines() do
    lines[#lines + 1] = line
  end
  file:close()
  return lines
end

local comments = CommentLint.findAddedComments(io.read("*a"), readFileLines)
if not comments then
  io.stderr:write("comments: node couldn't run tools/lint/findComments.mjs; run sh tools/setup.sh to see why, or commit "
    .. "with --no-verify\n")
  os.exit(2)
end

---@return string
local function readVerdictsFile()
  local file = io.open(verdictsPath, "r")
  if not file then
    return ""
  end
  local text = file:read("*a")
  file:close()
  return text
end

---@param id string
---@param kind string
---@param reason string
local function keepComment(id, kind, reason)
  for _, comment in ipairs(comments) do
    if comment.id == id then
      local problem = CommentLint.findKeepProblem(comment, kind, reason)
      if problem then
        io.stderr:write("Not kept: " .. problem .. "\n")
        os.exit(1)
      end
      local file = assert(io.open(verdictsPath, "a"))
      file:write(CommentLint.formatVerdict(comment, kind, reason))
      file:close()
      io.stdout:write("Kept " .. comment.path .. ":" .. comment.line .. "\n")
      return
    end
  end
  io.stderr:write("No comment this change adds has the id " .. id .. "\n")
  os.exit(1)
end

local function listUnjudged()
  local unjudged = CommentLint.findUnjudged(comments, CommentLint.readVerdicts(readVerdictsFile()))
  for _, comment in ipairs(unjudged) do
    io.stderr:write(comment.path .. ":" .. comment.line .. "\n")
    for _, line in ipairs(comment.lines) do
      io.stderr:write("    " .. line .. "\n")
    end
    if comment.isCode then
      io.stderr:write("  is commented-out code, which git keeps once it is deleted\n")
    elseif comment.isDoc and not comment.isShortDoc then
      io.stderr:write("  is a doc of " .. #comment.lines .. " lines: shorten it to three lines or fewer\n")
    else
      local kinds = table.concat(CommentLint.KEEPABLE_KINDS, "|")
      io.stderr:write("  keep it: " .. keepCommand .. " " .. comment.id .. " <" .. kinds
        .. "> \"<how the game would suffer if this comment were removed>\"\n")
    end
  end
  if #unjudged > 0 then
    io.stderr:write("comments: " .. #unjudged .. " new comments aren't judged yet. Class and function docs of three "
      .. "lines or fewer need nothing; keep another only as a file header or a constraint from outside the game, as "
      .. "Comments in CONTRIBUTING.md says. Delete the rest, moving what they say into a name, the commit message or an "
      .. "issue. Keep one only when removing it would hurt the game, with the command under it, naming its kind and "
      .. "the reason it is necessary: what a reader would get wrong without it. Or commit with --no-verify to skip the "
      .. "check\n")
    os.exit(1)
  end
end

if arg[4] == "keep" then
  keepComment(arg[5] or "", arg[6] or "", arg[7] or "")
else
  listUnjudged()
end
