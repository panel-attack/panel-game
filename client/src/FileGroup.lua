local class = require("common.lib.class")
local FileUtils = require("client.src.FileUtils")

---@return string[]
local function indexMatchingFiles(matchingFiles, pattern, separator)
  table.sort(matchingFiles)
  local indexed = {}
  local patternLength = pattern:len()
  local separatorLength = separator:len()
  local index
  for i, filename in ipairs(matchingFiles) do
    local cut = FileUtils.getFileNameWithoutExtension(filename)
    cut = cut:sub(patternLength + separatorLength + 1)
    if cut:len() == 0 then
      index = 1
    else
      index = tonumber(cut)
    end
    ---@cast index integer
    -- of files sharing an index, such as name2.png and name02.jpg, the first in sort order wins
    if not indexed[index] then
      indexed[index] = filename
    end
  end

  return indexed
end

-- A FileGroup is a group of files matching a certain pattern
-- beyond the pattern they are in particular numbered with integers
-- creating a FileGroup makes all file names belonging to the group available in matchingFiles
-- a concrete assignment of indices has happened in indexedFiles; \n
-- in the process, files that have the same index will get eliminated until only one is left for each index
---@class FileGroup
---@field path string
---@field pattern string The pattern to search for as plain text; luaregex disabled
---@field validExtensions string[]
---@field separator string the separator by which alternative copies separate their index, default ""
---@field matchingFiles string[] the files that got matched during the load process of the FileGroup
---@field indexedFiles string[] the files indexed by their suffix; only one file per index guaranteed
---@overload fun(path: string, pattern: string, validExtensions: string[], separator: string?): FileGroup
local FileGroup = class(
function(self, path, pattern, validExtensions, separator)
  self.path = path
  self.pattern = pattern
  self.validExtensions = validExtensions
  self.separator = separator or ""

  local files = FileUtils.getFilteredDirectoryItems(self.path, "file")
  self.matchingFiles = FileUtils.getMatchingFiles(files, self.pattern, self.validExtensions, self.separator)
  self.indexedFiles = indexMatchingFiles(self.matchingFiles, self.pattern, self.separator)
end)

return FileGroup