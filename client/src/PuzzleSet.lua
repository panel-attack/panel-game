local class = require("common.lib.class")
local FileUtils = require("client.src.FileUtils")
local Puzzle = require("common.engine.Puzzle")
local logger = require("common.lib.logger")
local tableUtils = require("common.lib.tableUtils")

-- A puzzle set is a set of puzzles, typically they have a common difficulty or theme.
---@class PuzzleSet
---@field setName string
---@field description string
---@field localizedSetName string
---@field localizedDescription string
---@field puzzles Puzzle[]
---@field puzzleSets PuzzleSet[]
---@field fileSource string?
local PuzzleSet = class(
function(self, setName, description, puzzles, puzzleSets)
  self.setName = setName
  self.description = description or ""
  self.puzzles = puzzles or {}
  self.puzzleSets = puzzleSets or {}
  self.localizedSetName = loc(setName)
  self.localizedDescription = self.description ~= "" and loc(self.description) or ""
end)

-- Puzzle set properties
PuzzleSet.PUZZLE_SET_PROPERTY = {
  NAME = "Set Name",
  DESCRIPTION = "Description",
  PUZZLES = "Puzzles",
  PUZZLE_SETS = "Puzzle Sets"
}

PuzzleSet.ROOT_PROPERTY = {
  VERSION = "Version",
  PUZZLE_SETS = "Puzzle Sets"
}

PuzzleSet.CURRENT_VERSION = 4

-- Warns why a file or part of it can't be loaded, adding the warning to the problems list when there is one
---@param problems string[]?
---@param warning string
local function addProblem(problems, warning)
  logger.warn(warning)
  if problems then
    problems[#problems + 1] = warning
  end
end

local validPuzzleSetProperties = {}
for _, property in pairs(PuzzleSet.PUZZLE_SET_PROPERTY) do
  validPuzzleSetProperties[property] = true
end

function PuzzleSet.isValidPuzzleSetProperty(property)
  return validPuzzleSetProperties[property] == true
end

-- Walk down the hierarchy to find the first puzzle set with a fileSource
-- Returns the puzzle set with fileSource and the adjusted path
---@param rootPuzzleSet PuzzleSet The root puzzle set to start from
---@param indices integer[] Array of indices representing the path down the hierarchy
---@return PuzzleSet puzzleSetWithFileSource The first puzzle set found with a fileSource, the root when none has one
---@return integer[] adjustedPath The remaining path after the fileSource puzzle set
function PuzzleSet.findPuzzleSetWithFileSource(rootPuzzleSet, indices)
  local currentPuzzleSet = rootPuzzleSet
  local adjustedPath = {}
  
  for i, pathIndex in ipairs(indices) do
    if currentPuzzleSet.puzzleSets and currentPuzzleSet.puzzleSets[pathIndex] and currentPuzzleSet.puzzleSets[pathIndex].fileSource then
      currentPuzzleSet = currentPuzzleSet.puzzleSets[pathIndex]
      for j = i + 1, #indices do
        adjustedPath[#adjustedPath + 1] = indices[j]
      end
      return currentPuzzleSet, adjustedPath
    elseif currentPuzzleSet.puzzleSets and currentPuzzleSet.puzzleSets[pathIndex] then
      currentPuzzleSet = currentPuzzleSet.puzzleSets[pathIndex]
    else
      break
    end
  end
  
  return rootPuzzleSet, indices
end

-- Helper functions for consistent key ordering
---@return string[]
function PuzzleSet.getPuzzleSetKeyOrder()
  return {
    PuzzleSet.PUZZLE_SET_PROPERTY.NAME,
    PuzzleSet.PUZZLE_SET_PROPERTY.DESCRIPTION,
    PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES,
    PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS
  }
end

---@return string[]
function PuzzleSet.getRootKeyOrder()
  return {
    PuzzleSet.ROOT_PROPERTY.VERSION,
    PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS
  }
end

PuzzleSet.keyOrder = {
  PuzzleSet.ROOT_PROPERTY.VERSION,
  
  PuzzleSet.PUZZLE_SET_PROPERTY.NAME,
  PuzzleSet.PUZZLE_SET_PROPERTY.DESCRIPTION,
  PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES,
  PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS,
  
  Puzzle.PUZZLE_PROPERTY.TYPE,
  Puzzle.PUZZLE_PROPERTY.START_TIMING,
  Puzzle.PUZZLE_PROPERTY.MOVES,
  Puzzle.PUZZLE_PROPERTY.STOP,
  Puzzle.PUZZLE_PROPERTY.SHAKE,
  Puzzle.PUZZLE_PROPERTY.STACK,
  Puzzle.PUZZLE_PROPERTY.PANEL_BUFFER,
  Puzzle.PUZZLE_PROPERTY.GARBAGE_PANEL_BUFFER,
  Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT,
  Puzzle.PUZZLE_PROPERTY.HELP_DESCRIPTION,
  Puzzle.PUZZLE_PROPERTY.SOLUTION,
  Puzzle.PUZZLE_PROPERTY.OLD_UUIDS,

  Puzzle.CURSOR_PROPERTY.COLUMN,
  Puzzle.CURSOR_PROPERTY.ROW
}

-- Returns the puzzle sets in the file, leaving out each puzzle that can't be read or played
---@param filePath string
---@param problems string[]? the list a warning for each puzzle or set left out, or for a file that can't be read, is added to
---@return PuzzleSet[]
function PuzzleSet.loadFromFile(filePath, problems)
  local data, failure, decodeError = FileUtils.readJsonFile(filePath)
  local puzzleSets = {}

  if failure == "decode" then
    addProblem(problems, "it isn't valid JSON: " .. tostring(decodeError))
  elseif data then
    local loaders = {[4] = PuzzleSet.loadV4, [3] = PuzzleSet.loadV3}
    local version = data[PuzzleSet.ROOT_PROPERTY.VERSION]
    local loader = loaders[version]
    if (loader or version == 2) and type(data[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS]) ~= "table" then
      addProblem(problems, "it has no " .. PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS .. " list")
    elseif loader then
      for _, puzzleSetData in pairs(data[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS]) do
        local loadedSet = loader(puzzleSetData, problems)
        if loadedSet then
          puzzleSets[#puzzleSets + 1] = loadedSet
        end
      end
    elseif data[PuzzleSet.ROOT_PROPERTY.VERSION] == 2 then
      for _, puzzleSetData in pairs(data[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS]) do
        puzzleSets[#puzzleSets + 1] = PuzzleSet.loadV2(puzzleSetData, problems)
      end
    elseif data[PuzzleSet.ROOT_PROPERTY.VERSION] and type(data[PuzzleSet.ROOT_PROPERTY.VERSION]) == "number" then
      addProblem(problems, "its " .. PuzzleSet.ROOT_PROPERTY.VERSION .. " " .. version .. " isn't one the game reads")
    else
      -- old file format compatibility
      -- the old file format actually has NO markers to identify it as a puzzle which means that we just have to try and import
      local successCounter = 0
      local result, error = pcall(function()
        for setName, puzzleSet in pairs(data) do
          if type(setName) == "string" and type(puzzleSet) == "table" then
            local v1Set = PuzzleSet.loadV1(setName, puzzleSet, problems)
            if v1Set then
              puzzleSets[#puzzleSets + 1] = v1Set
              successCounter = successCounter + 1
            end
          end
        end
      end)

      if successCounter == 0 then
        addProblem(problems, "it has no puzzle the game can read")
      elseif result == false then
        addProblem(problems, "it stopped being read partway: " .. tostring(error))
      end
    end
  end

  for _, puzzleSet in ipairs(puzzleSets) do
    puzzleSet.fileSource = filePath
  end

  return puzzleSets
end

-- Reads a set of the old format, a list of stacks and swap limits, hiding the puzzles that are invalid
---@param problems string[]? the list a warning for each puzzle left out is added to
---@return PuzzleSet?
function PuzzleSet.loadV1(setName, puzzleSetData, problems)
  local puzzles = {}
  for fileIndex, puzzleData in pairs(puzzleSetData) do
    if type(puzzleData) == "table" and #puzzleData >= 2 and type(puzzleData[1]) == "string" and type(puzzleData[2]) == "number" then
      local args = {
        puzzleType = Puzzle.PUZZLE_TYPES.moves,
        startTiming = Puzzle.START_TIMINGS.countdown,
        moves = puzzleData[2],
        stack = puzzleData[1]
      }
      local puzzle = Puzzle(args)
      if PuzzleSet.validatePuzzleForSet(puzzle, setName, fileIndex, problems) then
        puzzles[#puzzles + 1] = puzzle
      end
    end
  end

  if #puzzles > 0 then
    return PuzzleSet(setName, nil, puzzles)
  end
end

-- Reads a version 2 set, hiding the puzzles that are invalid
---@param problems string[]? the list a warning for each puzzle left out is added to
---@return PuzzleSet
function PuzzleSet.loadV2(puzzleSetData, problems)
  local puzzleSetName = puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.NAME]
  local puzzles = {}
  for fileIndex, puzzleData in ipairs(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES]) do
    local args = {
      puzzleType = puzzleData[Puzzle.PUZZLE_PROPERTY.TYPE],
      startTiming = puzzleData["Do Countdown"] and Puzzle.START_TIMINGS.countdown or Puzzle.START_TIMINGS.immediately,
      moves = puzzleData[Puzzle.PUZZLE_PROPERTY.MOVES],
      stack = puzzleData[Puzzle.PUZZLE_PROPERTY.STACK],
      stopTime = puzzleData[Puzzle.PUZZLE_PROPERTY.STOP],
      shakeTime = puzzleData[Puzzle.PUZZLE_PROPERTY.SHAKE]
    }
    local puzzle = Puzzle(args)
    puzzle.fileIndex = fileIndex
    if PuzzleSet.validatePuzzleForSet(puzzle, puzzleSetName, fileIndex, problems) then
      puzzles[#puzzles + 1] = puzzle
    end
  end

  return PuzzleSet(puzzleSetName, nil, puzzles)
end

-- Says why a puzzle in a file is not being loaded, naming the entry to go and fix
---@param puzzleSetName string
---@param fileIndex integer where the puzzle sits in the file
---@param reason string
---@param problems string[]? the list the warning is added to
local function warnPuzzleHidden(puzzleSetName, fileIndex, reason, problems)
  addProblem(problems, "Hiding puzzle " .. fileIndex .. " of set " .. tostring(puzzleSetName) .. " because " .. reason)
end

-- Whether the value is a string, for checking every entry of a goal list
---@param value any
---@return boolean
local function isString(value)
  return type(value) == "string"
end

-- The puzzle type as the Puzzle takes it: the goal list of a version 4 file, or the one-word type of a version 3 file
---@param puzzleTypeValue any
---@param version integer
---@return {goals: string[]?, puzzleType: string?}? typeArgs nil if the value is not what the version writes
local function puzzleTypeArgs(puzzleTypeValue, version)
  if version >= 4 then
    -- a file spells every goal as text, so a list holding anything else is not one it could have written
    local isGoalList = type(puzzleTypeValue) == "table" and tableUtils.trueForAll(puzzleTypeValue, isString)
    return isGoalList and {goals = puzzleTypeValue} or nil
  end
  return type(puzzleTypeValue) == "string" and {puzzleType = string.lower(puzzleTypeValue)} or nil
end

-- Checks that an entry says enough to build a puzzle from, warning about and hiding one that does not;
-- the loader works on its stack and type right away, so an entry missing one has to be hidden before it is read
---@param puzzleData table
---@param puzzleSetName string
---@param fileIndex integer where the puzzle sits in the file
---@param version integer the file version, which says how the Puzzle Type is written
---@param problems string[]? the list the warning is added to
---@return {goals: string[]?, puzzleType: string?}? typeArgs the puzzle type as the Puzzle takes it, nil for an entry that was hidden
local function readableEntryTypeArgs(puzzleData, puzzleSetName, fileIndex, version, problems)
  for _, property in ipairs({Puzzle.PUZZLE_PROPERTY.TYPE, Puzzle.PUZZLE_PROPERTY.STACK}) do
    if puzzleData[property] == nil then
      warnPuzzleHidden(puzzleSetName, fileIndex, "it has no " .. property, problems)
      return nil
    end
  end
  if type(puzzleData[Puzzle.PUZZLE_PROPERTY.STACK]) ~= "string" then
    warnPuzzleHidden(puzzleSetName, fileIndex, "its " .. Puzzle.PUZZLE_PROPERTY.STACK .. " is not text", problems)
    return nil
  end

  local typeArgs = puzzleTypeArgs(puzzleData[Puzzle.PUZZLE_PROPERTY.TYPE], version)
  if not typeArgs then
    warnPuzzleHidden(puzzleSetName, fileIndex, "its " .. Puzzle.PUZZLE_PROPERTY.TYPE .. " is not "
      .. (version >= 4 and "a list of goals" or "one of " .. Puzzle.puzzleTypeNames()), problems)
  end

  return typeArgs
end

-- Validates a puzzle read from a file, warning about and hiding one that fails so the rest of the set still loads
---@param puzzle Puzzle
---@param puzzleSetName string
---@param fileIndex integer where the puzzle sits in the file, so the warning names the entry to go and fix
---@param problems string[]? the list the warning is added to
---@return boolean valid
function PuzzleSet.validatePuzzleForSet(puzzle, puzzleSetName, fileIndex, problems)
  local valid, validationProblems = puzzle:validate()
  if not valid then
    warnPuzzleHidden(puzzleSetName, fileIndex, "it is invalid:" .. validationProblems, problems)
  end
  return valid
end

-- Whether the set and every set inside it uses only properties the game reads, and if not, which set has which one
---@param puzzleSetData table
---@return boolean valid
---@return string? unsupportedProperty which set, puzzle or cursor has which property the game doesn't read
function PuzzleSet.validateV3Properties(puzzleSetData)
  local setName = tostring(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.NAME])
  for key, _ in pairs(puzzleSetData) do
    if not PuzzleSet.isValidPuzzleSetProperty(key) then
      return false, "set " .. setName .. " has the unsupported property " .. tostring(key)
    end
  end
  
  for _, puzzleData in pairs(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES] or {}) do
    for key, _ in pairs(puzzleData) do
      if not Puzzle.isValidPuzzleProperty(key) then
        return false, "a puzzle in set " .. setName .. " has the unsupported property " .. tostring(key)
      end
    end
    
    if puzzleData[Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT] then
      for key, _ in pairs(puzzleData[Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT]) do
        if not Puzzle.isValidCursorProperty(key) then
          return false, "a puzzle's cursor in set " .. setName .. " has the unsupported property " .. tostring(key)
        end
      end
    end
  end
  
  for _, nestedPuzzleSetData in pairs(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS] or {}) do
    local valid, unsupportedProperty = PuzzleSet.validateV3Properties(nestedPuzzleSetData)
    if not valid then
      return false, unsupportedProperty
    end
  end
  
  return true
end

-- Reads one puzzle entry of a version 3 or 4 file, warning about and skipping one the game cannot load so
-- that the rest of the set still comes in
---@param puzzleData table
---@param puzzleSetName string
---@param fileIndex integer which entry of the set in the file this is, so a warning names the one to go and fix
---@param version integer the file version: 4 lists goals, 3 names one type
---@param problems string[]? the list a warning for a hidden entry is added to
---@return Puzzle? puzzle nil for an entry that was hidden
function PuzzleSet.readPuzzle(puzzleData, puzzleSetName, fileIndex, version, problems)
  local typeArgs = readableEntryTypeArgs(puzzleData, puzzleSetName, fileIndex, version, problems)
  if not typeArgs then
    return nil
  end

  local args = {
    goals = typeArgs.goals,
    puzzleType = typeArgs.puzzleType,
    moves = puzzleData[Puzzle.PUZZLE_PROPERTY.MOVES],
    stack = puzzleData[Puzzle.PUZZLE_PROPERTY.STACK],
    stopTime = puzzleData[Puzzle.PUZZLE_PROPERTY.STOP],
    shakeTime = puzzleData[Puzzle.PUZZLE_PROPERTY.SHAKE],
    panelBuffer = puzzleData[Puzzle.PUZZLE_PROPERTY.PANEL_BUFFER],
    garbagePanelBuffer = puzzleData[Puzzle.PUZZLE_PROPERTY.GARBAGE_PANEL_BUFFER],
    solution = puzzleData[Puzzle.PUZZLE_PROPERTY.SOLUTION],
    helpDescription = puzzleData[Puzzle.PUZZLE_PROPERTY.HELP_DESCRIPTION],
    oldUUIDs = puzzleData[Puzzle.PUZZLE_PROPERTY.OLD_UUIDS]
  }
  if puzzleData[Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT] then
    args.cursorStartLeft = {row = puzzleData[Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT].Row, column = puzzleData[Puzzle.PUZZLE_PROPERTY.CURSOR_START_LEFT].Column}
  end

  -- an absent timing is nil, which leaves the puzzle to its default; one that is there but unreadable is
  -- the file asking for something the game does not have, and defaulting it would play the wrong puzzle
  local fileStartTiming = puzzleData[Puzzle.PUZZLE_PROPERTY.START_TIMING]
  args.startTiming = Puzzle.startTimingFromFile(fileStartTiming)
  if fileStartTiming ~= nil and args.startTiming == nil then
    warnPuzzleHidden(puzzleSetName, fileIndex,
      "StartTiming '" .. tostring(fileStartTiming) .. "' is not one of " .. Puzzle.startTimingSpellings(), problems)
    return nil
  end

  local puzzle = Puzzle(args)
  puzzle.fileIndex = fileIndex
  if not PuzzleSet.validatePuzzleForSet(puzzle, puzzleSetName, fileIndex, problems) then
    return nil
  end

  return puzzle
end

-- Reads a version 3 set: a puzzle's type is one word
---@param puzzleSetData table
---@param problems string[]? the list a warning for each puzzle left out is added to
---@return PuzzleSet?
function PuzzleSet.loadV3(puzzleSetData, problems)
  return PuzzleSet.loadSet(puzzleSetData, 3, problems)
end

-- Reads a version 4 set: a puzzle's type is the list of goals it asks for
---@param puzzleSetData table
---@param problems string[]? the list a warning for each puzzle left out is added to
---@return PuzzleSet?
function PuzzleSet.loadV4(puzzleSetData, problems)
  return PuzzleSet.loadSet(puzzleSetData, 4, problems)
end

-- Reads a set of the given file version, hiding the puzzles that cannot be read
---@param puzzleSetData table
---@param version integer the file version, 3 or 4
---@param problems string[]? the list a warning for each puzzle left out is added to
---@return PuzzleSet?
function PuzzleSet.loadSet(puzzleSetData, version, problems)
  local valid, unsupportedProperty = PuzzleSet.validateV3Properties(puzzleSetData)
  if not valid then
    addProblem(problems, "Hiding set " .. tostring(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.NAME]) .. " because " .. unsupportedProperty)
    return nil
  end

  local puzzleSetName = puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.NAME]
  local puzzleSetDescription = puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.DESCRIPTION] or nil
  local puzzleSet = PuzzleSet(puzzleSetName, puzzleSetDescription, {}, {})

  for fileIndex, puzzleData in ipairs(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES] or {}) do
    local puzzle = PuzzleSet.readPuzzle(puzzleData, puzzleSetName, fileIndex, version, problems)
    if puzzle then
      puzzleSet.puzzles[#puzzleSet.puzzles + 1] = puzzle
    end
  end
  for _, currentPuzzleSet in pairs(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS] or {}) do
    local loadedSet = PuzzleSet.loadSet(currentPuzzleSet, version, problems)
    if loadedSet then
      puzzleSet.puzzleSets[#puzzleSet.puzzleSets + 1] = loadedSet
    end
  end

  return puzzleSet
end

-- Get a puzzle by index
---@param index integer
---@return Puzzle
-- Returns the puzzle at the given index with bounds checking
function PuzzleSet:getPuzzle(index)
  if not index or type(index) ~= "number" or index < 1 or index > #self.puzzles then
    error("Invalid puzzle index: " .. tostring(index) .. ". Must be between 1 and " .. #self.puzzles)
  end
  return self.puzzles[index]
end

-- Navigates down the hierarchy to find a nested puzzle set using an array of indices
---@param puzzleSetIndices integer[]
---@return PuzzleSet? # nil when no set is at the indices
function PuzzleSet:getPuzzleSetFromIndices(puzzleSetIndices)  
  local puzzleSet = self

  for i = 1, #puzzleSetIndices do
    local index = puzzleSetIndices[i]
    if puzzleSet.puzzleSets and puzzleSet.puzzleSets[index] then
      puzzleSet = puzzleSet.puzzleSets[index]
    else
      return nil
    end
  end
  
  return puzzleSet
end

-- Gets a specific puzzle by navigating to a nested puzzle set and then selecting the puzzle index
function PuzzleSet:getPuzzleFromIndices(puzzleSetIndices, puzzleIndex)
  local puzzleSet = self:getPuzzleSetFromIndices(puzzleSetIndices)
  
  if puzzleSet and puzzleSet.puzzles and puzzleSet.puzzles[puzzleIndex] then
    return puzzleSet.puzzles[puzzleIndex]
  end
  
  return nil
end

-- Check if all puzzles in this set have been completed
-- This includes both direct puzzles and all puzzles in nested puzzle sets
---@return boolean
function PuzzleSet:isCompleted()
  local hasContent = false
  
  if self.puzzles and #self.puzzles > 0 then
    hasContent = true
    for _, puzzle in ipairs(self.puzzles) do
      if not puzzle.puzzleEverBeaten then
        return false
      end
    end
  end
  
  if self.puzzleSets and #self.puzzleSets > 0 then
    hasContent = true
    for _, nestedPuzzleSet in ipairs(self.puzzleSets) do
      if not nestedPuzzleSet:isCompleted() then
        return false
      end
    end
  end
  
  return hasContent
end

-- Check if this puzzle set has some but not all puzzles completed
-- This includes both direct puzzles and all puzzles in nested puzzle sets
---@return boolean
function PuzzleSet:isPartiallyCompleted()
  if self:isCompleted() then
    return false
  end
  
  local hasContent = false
  local hasCompletedContent = false
  
  if self.puzzles and #self.puzzles > 0 then
    hasContent = true
    for _, puzzle in ipairs(self.puzzles) do
      if puzzle.puzzleEverBeaten then
        hasCompletedContent = true
        break
      end
    end
  end
  
  if self.puzzleSets and #self.puzzleSets > 0 then
    hasContent = true
    for _, nestedPuzzleSet in ipairs(self.puzzleSets) do
      if nestedPuzzleSet:isCompleted() or nestedPuzzleSet:isPartiallyCompleted() then
        hasCompletedContent = true
        break
      end
    end
  end
  
  return hasContent and hasCompletedContent
end

-- Update a puzzle at the specified index
---@param index integer
---@param newPuzzle Puzzle
function PuzzleSet:updatePuzzle(index, newPuzzle)
  if not index or type(index) ~= "number" or index < 1 or index > #self.puzzles then
    error("Invalid puzzle index: " .. tostring(index) .. ". Must be between 1 and " .. #self.puzzles)
  end
  if not newPuzzle then
    error("Cannot update puzzle: newPuzzle cannot be nil")
  end
  self.puzzles[index] = newPuzzle
end

local function puzzleSetToSaveData(puzzleSet)
  local puzzleSetData = {
    [PuzzleSet.PUZZLE_SET_PROPERTY.NAME] = puzzleSet.setName,
    [PuzzleSet.PUZZLE_SET_PROPERTY.DESCRIPTION] = puzzleSet.description,
    [PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES] = {}
  }
  
  for i, puzzle in ipairs(puzzleSet.puzzles) do
    puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES][i] = puzzle:getSaveData()
  end
  
  if puzzleSet.puzzleSets and #puzzleSet.puzzleSets > 0 then
    puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS] = {}
    for i, nestedPuzzleSet in ipairs(puzzleSet.puzzleSets) do
      puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS][i] = puzzleSetToSaveData(nestedPuzzleSet)
    end
  end
  
  return puzzleSetData
end

-- Generate JSON data structure
---@return table
function PuzzleSet:generateSaveData()
  if not self.setName or self.setName == "" then
    error("Cannot generate save data: setName is required")
  end
  
  local data = {
    [PuzzleSet.ROOT_PROPERTY.VERSION] = PuzzleSet.CURRENT_VERSION,
    [PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS] = {
      puzzleSetToSaveData(self)
    }
  }
  
  return data
end

-- Save only this specific puzzle within its source file, preserving other puzzles and puzzle sets in the same file
---@param targetPuzzleSet PuzzleSet The puzzle set containing the target puzzle
---@param puzzleIndex integer The index of the puzzle to update within the target puzzle set
---@param updatedPuzzle Puzzle The updated puzzle to save
function PuzzleSet:saveTargetPuzzleToFile(targetPuzzleSet, puzzleIndex, updatedPuzzle)
  local fileSource = self.fileSource
  if not fileSource then
    error("Cannot save puzzle set: no file source specified")
  end
  if not targetPuzzleSet then
    error("Cannot save puzzle: targetPuzzleSet cannot be nil")
  end
  if not puzzleIndex or type(puzzleIndex) ~= "number" or puzzleIndex < 1 then
    error("Cannot save puzzle: puzzleIndex must be a positive number")
  end
  if not updatedPuzzle then
    error("Cannot save puzzle: updatedPuzzle cannot be nil")
  end
  
  local originalData = FileUtils.readJsonFile(fileSource)
  if not originalData then
    error("Cannot load original file data from: " .. fileSource)
  end
  
  local updated = self:updatePuzzleInFileData(originalData, targetPuzzleSet, puzzleIndex, updatedPuzzle)
  if not updated then
    logger.warn("Cannot save solution to old puzzle format, please upgrade your puzzles to the latest file format")
    return
  end

  local directory, filename = fileSource:match("^(.+)/([^/]+)$")
  if not directory or not filename then
    directory = ""
    filename = fileSource
  end

  local encodeArgs = {
    indent = true,
    pretty = true,
    keyorder = PuzzleSet.keyOrder
  }
  FileUtils.writeJson(directory, filename, originalData, encodeArgs)
end


-- Helper method to find and update a specific puzzle within the JSON file data
---@param fileData table The JSON data structure from the file
---@param targetPuzzleSet PuzzleSet The puzzle set containing the target puzzle
---@param puzzleIndex integer The index of the puzzle to update within the target puzzle set
---@param updatedPuzzle Puzzle The updated puzzle data
---@return boolean success Whether the puzzle set was found and puzzle was updated
function PuzzleSet:updatePuzzleInFileData(fileData, targetPuzzleSet, puzzleIndex, updatedPuzzle)
  if not fileData[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS] then
    return false
  end
  
  -- a version 3 file names one type, and keeps doing so
  local fileVersion = tonumber(fileData[PuzzleSet.ROOT_PROPERTY.VERSION]) or PuzzleSet.CURRENT_VERSION
  local puzzleData = updatedPuzzle:getSaveData(fileVersion < 4)

  -- a puzzle the loader hid is still in the file, so the entry to write is the one the puzzle was
  -- read from rather than its position in the set
  local fileIndex = updatedPuzzle.fileIndex or puzzleIndex

  return self:updatePuzzleInDataArray(fileData[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS], targetPuzzleSet, fileIndex, puzzleData)
end

-- Helper to recursively search for a puzzle set and update a specific puzzle within it
---@param puzzleSetsArray table Array of puzzle set data
---@param targetPuzzleSet PuzzleSet The puzzle set containing the target puzzle
---@param puzzleIndex integer The index of the puzzle to update within the target puzzle set
---@param puzzleData table The puzzle data to replace
---@return boolean success Whether the puzzle set was found and puzzle was updated
function PuzzleSet:updatePuzzleInDataArray(puzzleSetsArray, targetPuzzleSet, puzzleIndex, puzzleData)
  for i, puzzleSetData in ipairs(puzzleSetsArray) do
    if puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.NAME] == targetPuzzleSet.setName then
      if puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES] and puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES][puzzleIndex] then
        puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLES][puzzleIndex] = puzzleData
        return true
      else
        return false
      end
    end
    
    if puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS] then
      if self:updatePuzzleInDataArray(puzzleSetData[PuzzleSet.PUZZLE_SET_PROPERTY.PUZZLE_SETS], targetPuzzleSet, puzzleIndex, puzzleData) then
        return true
      end
    end
  end
  
  return false
end

return PuzzleSet