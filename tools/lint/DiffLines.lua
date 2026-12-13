-- Reads the lines a diff adds and removes, for the checks in tools/lint, which look only at what a change brings in.
local DiffLines = {}

---@class DiffLine
---@field path string? the file, from the repository's root; nil for a file the diff deletes
---@field line integer the line in the file after the change; for a removed line, the line it was removed before
---@field text string the line's code, without the diff's + or -
---@field isAdded boolean whether the diff adds the line rather than removes it

-- Returns the lines the diff adds and removes, in the diff's order
---@param diff string the output of git diff -U0
---@return DiffLine[]
function DiffLines.read(diff)
  local lines = {}
  local path
  local line = 0
  -- a file's --- and +++ lines come between its diff line and its first hunk; past that, a line starting with them is a
  -- removed or added line, such as a removed comment
  local isInFileHeader = false
  for text in (diff .. "\n"):gmatch("([^\n]*)\n") do
    if text:find("^diff ") then
      isInFileHeader = true
      path = nil
    elseif isInFileHeader and text:find("^%+%+%+ ") then
      path = text:match("^%+%+%+ b/(.+)$")
    elseif text:find("^@@ ") then
      isInFileHeader = false
      line = tonumber(text:match("^@@ %-%d+,?%d* %+(%d+)"))
    elseif isInFileHeader then
      -- the --- line and the mode, index and rename lines say nothing a check needs
    elseif text:find("^%+") then
      lines[#lines + 1] = {path = path, line = line, text = text:sub(2), isAdded = true}
      line = line + 1
    elseif text:find("^%-") then
      lines[#lines + 1] = {path = path, line = line, text = text:sub(2), isAdded = false}
    elseif text:find("^ ") then
      line = line + 1
    end
  end
  return lines
end

-- Lua files written outside this project, which keep their own style
local WRITTEN_ELSEWHERE_PATHS = {
  "^client/lib/", "^server/lib/", "^updater/", "^%.vscode/", "^common/lib/dkjson%.lua$", "^common/lib/socket",
  "^common/lib/csprng%.lua$", "^common/lib/jprof/", "^common/lib/import%.lua$", "^common/lib/class%.lua$",
  "^server/simplecsv%.lua$", "^server/stridx%.lua$",
}

---@param path string a file, from the repository's root
---@return boolean # whether the file was written outside this project, so the checks leave it alone
function DiffLines.isWrittenElsewhere(path)
  for _, pattern in ipairs(WRITTEN_ELSEWHERE_PATHS) do
    if path:find(pattern) then
      return true
    end
  end
  return false
end

return DiffLines
