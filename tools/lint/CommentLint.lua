-- Finds the comments a diff adds and records the ones kept, for checkComments.sh.
local DiffLines = require("DiffLines")
local CommentLint = {}

local KEEPABLE_KINDS = {"fileHeader", "outsideConstraint"}
local MOST_LINES_IN_A_SHORT_DOC = 3
local COMMENT_FINDER = (debug.getinfo(1, "S").source:match("^@(.*)[/\\]") or ".") .. "/findComments.mjs"

---@class AddedComment
---@field path string the file, from the repository's root
---@field line integer the comment's first line in the file after the change
---@field lines string[] the comment's lines from its marker, without the code before it
---@field id string the same for the same words in the same file, wherever in it they move
---@field isCode boolean whether the comment is commented-out code
---@field isOnItsOwnLines boolean whether no code shares the comment's lines
---@field isDocstring boolean whether the comment is a Python triple-quoted string standing as a statement
---@field isAtFileStart boolean whether the comment starts on the file's first line, or the one under its #! line
---@field isDoc boolean whether the comment is a class or function doc
---@field isShortDoc boolean whether the comment is a class or function doc of three lines or fewer, which nobody is asked about

-- Returns a hex hash of the text, the same in LuaJIT and Lua 5.4
---@param text string
---@return string
local function hash(text)
  local first, second = 5381, 0
  for i = 1, #text do
    local byte = text:byte(i)
    first = (first * 33 + byte) % 4294967296
    second = (second * 31 + byte) % 65536
  end
  return string.format("%08x%04x", first, second)
end

---@param text string
---@return string # the text as one word for sh
function CommentLint.escapeForShell(text)
  return "'" .. text:gsub("'", "'\\''") .. "'"
end

-- Runs findComments.mjs, which finds the files' comments with tree-sitter, and returns what it prints, in the files'
-- order; nil when node couldn't run it
---@param files {path: string, text: string}[]
---@return AddedComment[]?
local function runTreeSitterCommentFinder(files)
  local inputPath = os.tmpname()
  local input = assert(io.open(inputPath, "wb"))
  for _, file in ipairs(files) do
    input:write(file.path, "\n", #file.text, "\n", file.text)
  end
  input:close()
  local output = assert(io.popen("node " .. CommentLint.escapeForShell(COMMENT_FINDER) .. " < "
    .. CommentLint.escapeForShell(inputPath), "r"))
  local comments = {}
  local current
  local linesLeft = 0
  local isEnded = false
  for text in output:lines() do
    if linesLeft > 0 then
      current.lines[#current.lines + 1] = text
      linesLeft = linesLeft - 1
    elseif text == "end" then
      isEnded = true
    else
      local path, line, flags, lineCount = text:match("^comment\t(.*)\t(%d+)\t(%a*)\t(%d+)$")
      current = {path = path, line = tonumber(line), lines = {}, isOnItsOwnLines = flags:find("o") ~= nil,
        isDocstring = flags:find("s") ~= nil, isDoc = flags:find("d") ~= nil, isCode = flags:find("c") ~= nil,
        isAtFileStart = flags:find("f") ~= nil}
      comments[#comments + 1] = current
      linesLeft = tonumber(lineCount) --[[@as integer]]
    end
  end
  output:close()
  os.remove(inputPath)
  if not isEnded then
    return nil
  end
  return comments
end

---@param comment AddedComment
---@return AddedComment
local function finishComment(comment)
  local words = {}
  for _, text in ipairs(comment.lines) do
    words[#words + 1] = text:gsub("^%s+", "")
  end
  comment.id = hash(comment.path .. "\n" .. table.concat(words, "\n"))
  comment.isShortDoc = comment.isDoc and #comment.lines <= MOST_LINES_IN_A_SHORT_DOC
  return comment
end

-- Returns the comments the diff adds a line of, each whole, other than directives such as annotations; nil when node
-- couldn't run findComments.mjs
---@param diff string the output of git diff -U0
---@param readFileLines fun(path: string): string[]? the lines of a file after the change, nil when it can't be read
---@return AddedComment[]?
function CommentLint.findAddedComments(diff, readFileLines)
  local addedLinesByPath = {}
  local files = {}
  for _, diffLine in ipairs(DiffLines.read(diff)) do
    local path = diffLine.path
    if diffLine.isAdded and path and DiffLines.isWrittenHere(path) then
      if not addedLinesByPath[path] then
        addedLinesByPath[path] = {}
        local fileLines = assert(readFileLines(path), "comments: can't read " .. path .. " to find its comments")
        files[#files + 1] = {path = path, text = table.concat(fileLines, "\n") .. "\n"}
      end
      addedLinesByPath[path][diffLine.line] = true
    end
  end
  local fileComments = runTreeSitterCommentFinder(files)
  if not fileComments then
    return nil
  end
  local added = {}
  for _, comment in ipairs(fileComments) do
    for line = comment.line, comment.line + #comment.lines - 1 do
      if addedLinesByPath[comment.path][line] then
        added[#added + 1] = finishComment(comment)
        break
      end
    end
  end
  return added
end

CommentLint.KEEPABLE_KINDS = KEEPABLE_KINDS

local isKeepableKind = {}
for _, kind in ipairs(KEEPABLE_KINDS) do
  isKeepableKind[kind] = true
end

-- Returns why the comment can't be kept as the kind with the reason, nil when it can
---@param comment AddedComment
---@param kind string
---@param reason string? why the comment is necessary: how the game would suffer if it were removed
---@return string?
function CommentLint.findKeepProblem(comment, kind, reason)
  if not isKeepableKind[kind] then
    return "Comments in CONTRIBUTING.md keeps no " .. kind .. " this way: name one of "
      .. table.concat(KEEPABLE_KINDS, ", ") .. "; class and function docs of three lines or fewer need no keeping"
  elseif comment.isCode then
    return "commented-out code is none of them: delete it, or make what it turns on a debug setting"
  elseif comment.isDoc then
    return "a doc is three lines or fewer: shorten it"
  elseif kind == "fileHeader" and not comment.isAtFileStart then
    return "a file header starts on the file's first line, or the one under its #! line"
  elseif not reason or not reason:find("%S") then
    return "give the reason the comment is necessary: what a reader would get wrong without it, and how the game "
      .. "would suffer if it were removed. If removing it would hurt nothing, delete it"
  end
  return nil
end

-- Returns the line that records a comment as kept, for the file readVerdicts reads
---@param comment AddedComment
---@param kind string one of KEEPABLE_KINDS
---@param reason string why the comment is necessary: how the game would suffer if it were removed
---@return string
function CommentLint.formatVerdict(comment, kind, reason)
  return comment.id .. "\t" .. comment.path .. "\t" .. kind .. "\t" .. reason:gsub("%s+", " ") .. "\n"
end

-- Returns the ids of the comments the text records as kept as one of KEEPABLE_KINDS with a reason
---@param text string lines formatVerdict made
---@return table<string, boolean>
function CommentLint.readVerdicts(text)
  local isKept = {}
  for line in text:gmatch("[^\n]+") do
    local id, kind, reason = line:match("^(%x+)\t[^\t]*\t([^\t]*)\t(.*)$")
    if id and isKeepableKind[kind] and reason:find("%S") then
      isKept[id] = true
    end
  end
  return isKept
end

-- Returns the comments nobody has kept yet, other than class and function docs of three lines or fewer
---@param comments AddedComment[]
---@param isKept table<string, boolean> from readVerdicts
---@return AddedComment[]
function CommentLint.findUnjudged(comments, isKept)
  local unjudged = {}
  for _, comment in ipairs(comments) do
    if not isKept[comment.id] and not comment.isShortDoc then
      unjudged[#unjudged + 1] = comment
    end
  end
  return unjudged
end

return CommentLint
