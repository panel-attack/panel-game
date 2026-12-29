-- Splits a line of Lua into its code and its comment, for the checks in tools/lint.
local LuaLine = {}

-- Returns the line's code with its strings, long strings included, blanked, and the comment after it
---@param text string a line of Lua
---@return string code
---@return string comment from its dashes on, empty when the line has none
function LuaLine.split(text)
  local code = {}
  local i = 1
  while i <= #text do
    local character = text:sub(i, i)
    if character == "\"" or character == "'" then
      local stringStart = i
      i = i + 1
      while i <= #text and text:sub(i, i) ~= character do
        if text:sub(i, i) == "\\" then
          i = i + 2
        else
          i = i + 1
        end
      end
      code[#code + 1] = string.rep(" ", math.min(i, #text) - stringStart + 1)
    elseif text:find("^%[=*%[", i) then
      local _, closeEnd = text:find("]" .. text:match("^%[(=*)%[", i) .. "]", i, true)
      if not closeEnd then
        break
      end
      code[#code + 1] = string.rep(" ", closeEnd - i + 1)
      i = closeEnd
    elseif text:sub(i, i + 1) == "--" then
      return table.concat(code), text:sub(i)
    else
      code[#code + 1] = character
    end
    i = i + 1
  end
  return table.concat(code), ""
end

return LuaLine
