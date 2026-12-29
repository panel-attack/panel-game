local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")
local system = require("client.src.system")
local json = require("common.lib.dkjson")

local PREFIX_OF_IGNORED_DIRECTORIES = "__"
-- how much of an undecodable file is logged, enough to recognise it without copying a large file into the log
local LOGGED_CONTENT_LENGTH = 200
-- how many times its file size a sound may decode to before loadSoundData stops decoding it
local MAX_DECODED_TO_FILE_SIZE_RATIO = 500

-- Collection of functions for file operations
local fileUtils = {}

fileUtils.SUPPORTED_IMAGE_FORMATS = {".png", ".jpg", ".jpeg"}
fileUtils.SUPPORTED_SOUND_FORMATS = {".mp3", ".ogg", ".wav", ".flac", ".699", ".amf", ".ams", ".dbm", ".dmf", ".dsm", ".far", ".it", ".j2b", ".mdl", ".med", ".mod", ".mt2", ".mtm", ".okt", ".psm", ".s3m", ".stm", ".ult", ".umx", ".xm"}

-- Wrapper for love.filesystem.exists that handles version compatibility
-- In LÖVE 11.x, uses getInfo() to avoid deprecation warning
-- In LÖVE 12.x+, uses exists() which is no longer deprecated
---@param path string
---@return boolean
function fileUtils.exists(path)
  if system.meetsLoveVersionRequirement(12, 0) then
    return love.filesystem.exists(path)
  else
    return love.filesystem.getInfo(path) ~= nil
  end
end

-- Opens the file at a sandbox path in the given mode
-- LÖVE 12 renamed love.filesystem.newFile to openFile and made the mode required
---@param path string
---@param mode love.FileMode
---@return love.File?
---@return string? errorMessage
function fileUtils.openFile(path, mode)
  if system.meetsLoveVersionRequirement(12, 0) then
    return love.filesystem.openFile(path, mode)
  else
    return love.filesystem.newFile(path, mode)
  end
end

-- returns the directory items with a default filter and an optional filetype filter
-- by default, filters out everything starting with __ and Mac's .DS_Store file
-- optionally the result can be filtered to return only "file" or "directory" items
---@param path string
---@param fileType ("file" | "directory")?
function fileUtils.getFilteredDirectoryItems(path, fileType)
  local results = {}

  local directoryList = love.filesystem.getDirectoryItems(path)
  for _, file in ipairs(directoryList) do

    local startOfFile = string.sub(file, 0, string.len(PREFIX_OF_IGNORED_DIRECTORIES))
   -- macOS sometimes puts these files in folders without warning, they are never useful for PA, so filter them.
    if startOfFile ~= PREFIX_OF_IGNORED_DIRECTORIES and file ~= ".DS_Store" then
      if not fileType or love.filesystem.getInfo(path .. "/" .. file, fileType) then
        results[#results+1] = file
      end
    end
  end

  return results
end

-- Returns the names of the folder's folders and of its files with the extension, filtered as getFilteredDirectoryItems does; only
-- the other items are looked up, so a folder of many such files lists quickly
---@param path string
---@param extension string such as ".json"
---@return string[] folders
---@return string[] files
function fileUtils.getFoldersAndFiles(path, extension)
  local folders, files = {}, {}
  for _, name in ipairs(fileUtils.getFilteredDirectoryItems(path)) do
    if name:sub(-#extension) == extension then
      files[#files + 1] = name
    else
      local info = love.filesystem.getInfo(path .. "/" .. name)
      if info and info.type == "directory" then
        folders[#folders + 1] = name
      end
    end
  end
  return folders, files
end

-- Returns every file in the folder and in its folders, filtered as getFilteredDirectoryItems does, each as the folder it is in and
-- its name; given an extension, only the files with it, found as getFoldersAndFiles finds them so a folder of many lists quickly
---@param path string
---@param extension string?
---@return {directory: string, filename: string}[]
function fileUtils.getFilteredFilesRecursive(path, extension)
  local folders, files
  if extension then
    folders, files = fileUtils.getFoldersAndFiles(path, extension)
  else
    folders, files = fileUtils.getFilteredDirectoryItems(path, "directory"), fileUtils.getFilteredDirectoryItems(path, "file")
  end
  local results = {}
  for _, filename in ipairs(files) do
    results[#results + 1] = {directory = path, filename = filename}
  end
  for _, folder in ipairs(folders) do
    for _, record in ipairs(fileUtils.getFilteredFilesRecursive(path .. "/" .. folder, extension)) do
      results[#results + 1] = record
    end
  end
  return results
end

function fileUtils.getFileNameWithoutExtension(filename)
  return filename:gsub("%..*", "")
end

-- copies a file from the given source to the given destination
function fileUtils.copyFile(source, destination)
  local source_file, sizeError = love.filesystem.read(source)
  if source_file == nil then
    return false, sizeError
  end
  local success, error = love.filesystem.write(destination, source_file)
  return success, error
end

-- copies a file from the given source to the given destination
function fileUtils.recursiveCopy(source, destination, yields)
  local lfs = love.filesystem
  local names = lfs.getDirectoryItems(source)
  local temp
  for i, name in ipairs(names) do
    local info = lfs.getInfo(source .. "/" .. name)
    if info and info.type == "directory" then
      logger.trace("calling recursive_copy(source" .. "/" .. name .. ", " .. destination .. "/" .. name .. ")")
      fileUtils.recursiveCopy(source .. "/" .. name, destination .. "/" .. name, yields)
    elseif info and info.type == "file" then
      local destination_info = lfs.getInfo(destination)
      if not destination_info or destination_info.type ~= "directory" then
        love.filesystem.createDirectory(destination)
      end
      logger.trace("copying file:  " .. source .. "/" .. name .. " to " .. destination .. "/" .. name)

      local success, message = fileUtils.copyFile(source .. "/" .. name, destination .. "/" .. name)

      if not success then
        logger.warn(message)
      end
    else
      logger.warn("name:  " .. name .. " isn't a directory or file?")
    end
  end

  if yields then
    coroutine.yield("Copied\n" .. source .. "\nto\n" .. destination)
  end
end

-- Deletes any file matching the target name from the file tree recursively
function fileUtils.recursiveRemoveFiles(folder, targetName)
  local lfs = love.filesystem
  local filesTable = lfs.getDirectoryItems(folder)
  for _, fileName in ipairs(filesTable) do
    local file = folder .. "/" .. fileName
    local info = lfs.getInfo(file)
    if info then
      if info.type == "directory" then
        fileUtils.recursiveRemoveFiles(file, targetName)
      elseif info.type == "file" and fileName == targetName then
        love.filesystem.remove(file)
      end
    end
  end
end

--- Reads JSON from a file object, opening it for reading unless it is already open, and closing it after reading.
---@param file love.File
---@return table? # nil if the file could not be read or deserialization failed
---@return ("read"|"decode")? failure
---@return string? decodeError why the text isn't JSON, for a failure to decode
function fileUtils.readJsonFromFile(file)
  local filename = file:getFilename()
  if not file:isOpen() then
    local opened, openError = file:open("r")
    if not opened then
      logger.warn("Could not open file " .. filename .. ": " .. tostring(openError))
      return nil, "read"
    end
  end
  local fileContent, info = file:read()
  local closed, closeError = file:close()
  if not closed then
    logger.warn("Could not close file " .. filename .. ": " .. tostring(closeError))
    return nil, "read"
  end

  if not fileContent then
    logger.warn("Could not read file " .. filename .. ": " .. tostring(info))
    return nil, "read"
  end
  local value, _, errorMsg = json.decode(fileContent)
  if errorMsg then
    logger.error("Error reading " .. filename .. ":\n" .. errorMsg .. ":\n" .. fileContent:sub(1, LOGGED_CONTENT_LENGTH))
    return nil, "decode", errorMsg
  end
  ---@cast value table
  return value
end

--- Reads JSON at a sandbox path using the same decoder as dropped files.
---@param path string
---@return table?
---@return ("read"|"decode")? failure
---@return string? decodeError why the text isn't JSON, for a failure to decode
function fileUtils.readJsonFile(path)
  if not fileUtils.exists(path) then
    logger.debug("No file at specified path " .. path)
    return nil, "read"
  end
  local file, openError = fileUtils.openFile(path, "r")
  if not file then
    logger.warn("Could not open file " .. path .. ": " .. tostring(openError))
    return nil, "read"
  end
  return fileUtils.readJsonFromFile(file)
end

--returns a source, or nil if it could not find a file
---@param path_and_filename string
---@param streamed boolean?
---@return love.Source?
function fileUtils.loadSoundFromSupportExtensions(path_and_filename, streamed)
  for k, extension in ipairs(fileUtils.SUPPORTED_SOUND_FORMATS) do
    if fileUtils.exists(path_and_filename .. extension) then
      return love.audio.newSource(path_and_filename .. extension, streamed and "stream" or "static")
    end
  end
  return nil
end

---@param path string the path to the file without the filename itself
---@param exactFilename string the filename including extension
---@return love.SoundData?
function fileUtils.loadSoundData(path, exactFilename)
  local fullPath = path .. "/" .. exactFilename
  local info = love.filesystem.getInfo(fullPath)
  if info then
    local buffersize = 4096
    local decoder = love.sound.newDecoder(fullPath, buffersize)
    local sampleRate = decoder:getSampleRate()
    local chunks = {}
    local channelCount = decoder:getChannelCount()
    local chunk = decoder:decode()
    -- far beyond what audio compression reaches, so only a broken file hits the limit
    local chunkLimit = math.ceil(info.size / buffersize) * MAX_DECODED_TO_FILE_SIZE_RATIO
    local totalSampleCount = 0
    while chunk and #chunks <= chunkLimit do
      totalSampleCount = totalSampleCount + chunk:getSampleCount()
      chunks[#chunks + 1] = chunk
      chunk = decoder:decode()
    end

    if chunk and #chunks > chunkLimit then
      error("Failed to load " .. fullPath ..
            "\ndata seems to loop infinitely")
    end

    local soundData = love.sound.newSoundData(totalSampleCount, sampleRate, decoder:getBitDepth(), channelCount)
    local position = 0
    if system.meetsLoveVersionRequirement(12, 0) then
      for i, chunk in ipairs(chunks) do
        local sampleCount = chunk:getSampleCount()
        soundData:copyFrom(chunk, 0, sampleCount, position)
        position = position + sampleCount
      end
    else
      for i, chunk in ipairs(chunks) do
        for j = 0, chunk:getSampleCount() - 1 do
          for channel = 1, channelCount do
            local sample = chunk:getSample(j, channel)
            soundData:setSample(position, channel, sample)
          end
          position = position + 1
        end
      end
    end

    return soundData
  end
end

-- returns a new sound effect if it can be found, else returns nil
---@param sound_name string the file name without extension we're looking for
---@param dirs_to_check string[] the directories that are searched for the file
---@param streamed boolean? true if the source should be loaded as a stream, false/nil if static
---@return love.Source?
function fileUtils.findSound(sound_name, dirs_to_check, streamed)
  streamed = streamed or false
  local found_source
  for k, dir in ipairs(dirs_to_check) do
    found_source = fileUtils.loadSoundFromSupportExtensions(dir .. sound_name, streamed)
    if found_source then
      return found_source
    end
  end
  return nil
end

---@param soundName string
---@param path string
---@return string? soundNameWithExtension
function fileUtils.getSoundFileName(soundName, path)
  local p = path .. "/" .. soundName
  for _, extension in pairs(fileUtils.SUPPORTED_SOUND_FORMATS) do
    if fileUtils.exists(p .. extension) then
      return soundName .. extension
    end
  end
end

-- Returns the folder and the file name saveReplay writes the replay to
---@param replay ReplayV3
---@return string folder
---@return string fileName
local function replayLocation(replay)
  return replay:generatePath("/"), replay:generateFileName() .. ".json"
end

-- Returns the path of the file saveReplay writes the replay to
---@param replay ReplayV3
---@return string
function fileUtils.getReplayPath(replay)
  local folder, fileName = replayLocation(replay)
  return folder .. "/" .. fileName
end

---@param replay ReplayV3
function fileUtils.saveReplay(replay)
  local folder, fileName = replayLocation(replay)
  GAME.lastReplayPath = folder .. "/" .. fileName
  fileUtils.writeJson(folder, fileName, replay, replay.keyOrder)
end

---@param files string[]
---@param pattern string
---@param validExtensions string[]
---@param separator string?
---@return string[] # files filtered down to only strings matching the specified pattern, separator and valid extension list
function fileUtils.getMatchingFiles(files, pattern, validExtensions, separator)
  separator = separator or ""
  local stringLen = string.len(pattern)
  local matchedFiles = tableUtils.filter(files,
  function(file)
    local startIndex, endIndex = string.find(file, pattern, nil, true)
    if not startIndex then
      return false
    elseif startIndex > 1 then
      return false
    else
      local goodExtension
      -- this check is doubly good because it enforces lower case extensions even on windows
      for i, extension in ipairs(validExtensions) do
        local length = extension:len()
        if file:sub(-length) == extension then
          goodExtension = extension
          break
        end
      end
      if not goodExtension then
        return false
      else
        local middlePart = file:sub(stringLen + 1)
        middlePart = middlePart:sub(1, - goodExtension:len() - 1)
        if middlePart:len() == 0 then
          return true
        else
          local sepLen = separator:len()
          if middlePart:sub(1, sepLen) ~= separator then
            return false
          else
            local numberPart = middlePart:sub(sepLen + 1)
            -- we need to string.match on top of casting tonumber because of Lua accepting scientific notation strings as numbers
            if string.match(numberPart, "%d+") == numberPart and tonumber(numberPart) then
              -- there are really only digits that form a number in the number part
              return true
            else
              return false
            end
          end
        end
      end
    end
  end)

  return matchedFiles
end

---@param path string
---@param data string
function fileUtils.write(path, filename, data)
  love.filesystem.createDirectory(path)
  local success, message = love.filesystem.write(path .. "/" .. filename, data)
  if not success then
    error("Failed to write to " .. path .. " : " .. message)
  end
end

-- Custom JSON prettifier that provides enhanced formatting beyond DKJson's standard indent option
-- Key differences from DKJson's built-in indent:
-- 1. Always adds newlines after opening braces/brackets (DKJson may keep simple objects on one line)
-- 2. Special handling for arrays after colons - places arrays on new indented lines
-- 3. Custom whitespace management - strips original spacing and applies consistent 2-space indentation
-- 4. More aggressive line breaking for better readability of complex nested structures
-- 5. Handles colon spacing differently - uses ': ' for values but ':\n' + indent for arrays
-- This is used when encodeArgs.pretty and encodeArgs.indent are both true to provide
-- more readable output than DKJson's standard formatting
---@param jsonString string The compact JSON string (typically from json.encode) to format
---@return string The formatted JSON string with enhanced indentation and line breaks
local function prettifyJson(jsonString)
  local result = {}
  local i = 1
  local len = #jsonString
  local inString = false
  local escaped = false
  local indentLevel = 0
  
  -- Helper function to generate indentation string
  local function getIndentation()
    return string.rep("  ", indentLevel)
  end
  
  while i <= len do
    local char = jsonString:sub(i, i)
    
    if escaped then
      escaped = false
    elseif char == '\\' and inString then
      escaped = true
    elseif char == '"' then
      inString = not inString
    elseif not inString then
      if char == '{' then
        table.insert(result, char)
        indentLevel = indentLevel + 1
        table.insert(result, '\n' .. getIndentation())
        i = i + 1
        goto continue
      elseif char == '[' then
        table.insert(result, char)
        indentLevel = indentLevel + 1
        table.insert(result, '\n' .. getIndentation())
        i = i + 1
        goto continue
      elseif char == '}' or char == ']' then
        indentLevel = indentLevel - 1
        table.insert(result, '\n' .. getIndentation() .. char)
        i = i + 1
        goto continue
      elseif char == ',' then
        table.insert(result, char)
        table.insert(result, '\n' .. getIndentation())
        i = i + 1
        goto continue
      elseif char == ':' then
        local j = i + 1
        local nextNonSpace = nil
        while j <= len do
          local nextChar = jsonString:sub(j, j)
          if nextChar ~= ' ' and nextChar ~= '\t' and nextChar ~= '\n' then
            nextNonSpace = nextChar
            break
          end
          j = j + 1
        end
        
        if nextNonSpace == '[' then
          table.insert(result, ':\n' .. getIndentation())
        else
          table.insert(result, ': ')
        end
        i = i + 1
        goto continue
      elseif char == '\n' or char == '\t' or char == ' ' then
        -- Skip whitespace from the original JSON since we manage our own formatting
        i = i + 1
        goto continue
      end
    end
    
    table.insert(result, char)
    i = i + 1
    ::continue::
  end
  
  return table.concat(result)
end

-- encodes the table into json and writes it to the filename at the given path
-- throws an error on failure so it should be assumed the write always succeeds
---@param path string
---@param filename string
---@param tab table
---@param encodeArgs ({indent: boolean, pretty: boolean, keyorder: string[], level: integer} | nil)
function fileUtils.writeJson(path, filename, tab, encodeArgs)
  local encoded = json.encode(tab, encodeArgs)
  ---@cast encoded string # json.encode always returns a string if the second argument does not contain the buffer field
  if encodeArgs and encodeArgs.pretty and encodeArgs.indent then
    encoded = prettifyJson(encoded)
  end
  fileUtils.write(path, filename, encoded)
end

fileUtils.prettifyJson = prettifyJson

return fileUtils