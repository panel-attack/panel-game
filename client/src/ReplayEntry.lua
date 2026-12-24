local ReplayV3 = require("common.data.ReplayV3")
local fileUtils = require("client.src.FileUtils")
local Time = require("common.lib.Time")
local utf8 = require("common.lib.utf8Additions")

local hasTableNew, newTable = pcall(require, "table.new")
if not hasTableNew then
  newTable = function()
    return {}
  end
end

local PATH = 1
local PROBLEM = 2
local TIMESTAMP = 3
local MODE = 4
local RANKED = 5
local DURATION = 6
local WINNER_STACK_INDEX = 7
local STAGE_ID = 8
local ENGINE_VERSION = 9
local HAS_BROKEN_GARBAGE = 10
local PLAYER_COUNT = 11
local FIELD_COUNT = 11

local NAME = 0
local PUBLIC_ID = 1
local CHARACTER_ID = 2
local LEVEL = 3
local DIFFICULTY = 4
local STARTING_SPEED = 5
local WINS = 6
local STACK_INDEX = 7
local CHALLENGE_DIFFICULTY = 8
local CHALLENGE_STAGE = 9
local SCORE = 10
local ACTIONS = 11
local GARBAGE_LINES = 12
local PLAYER_FIELD_COUNT = 13

local FRAMES_PER_MINUTE = 60 * 60

-- What a replay file says without the players' inputs, kept as a flat list so a library of a couple hundred thousand replays
-- fits in memory. Its methods read it; a player is counted from 1.
---@class ReplayEntry
local ReplayEntry = {}
ReplayEntry.__index = ReplayEntry

-- Returns the index of the player's field in an entry
---@param playerIndex integer
---@param field integer
---@return integer
local function getPlayerSlot(playerIndex, field)
  return FIELD_COUNT + (playerIndex - 1) * PLAYER_FIELD_COUNT + 1 + field
end

-- Returns the value when it is a string, as a file edited or saved by another program can hold anything
---@param value any
---@return string?
local function keepString(value)
  return type(value) == "string" and value or nil
end

-- Returns the time when it is a number a date can be made of
---@param value any
---@return number?
local function keepTimestamp(value)
  local timestamp = tonumber(value)
  local isNumber = timestamp ~= nil and timestamp == timestamp
  return isNumber and os.date("*t", timestamp) and timestamp or nil
end

-- Returns the mode the replay was played in as its metadata names it, versus for a replay of two players that doesn't say
---@param metadata ReplayMetadata
---@return string?
local function getModeOf(metadata)
  return keepString(metadata.gameModeName) or (#metadata.stacks > 1 and "VS" or nil)
end

local LEAST_CONTINUING_BYTE = 0x80
local MOST_CONTINUING_BYTE = 0xBF

-- Returns the index after the character starting at the index, which takes two bytes for a touch input
---@param inputs string
---@param index integer
---@return integer
local function findNextCharacter(inputs, index)
  repeat
    index = index + 1
    local byte = inputs:byte(index)
  until not byte or byte < LEAST_CONTINUING_BYTE or byte > MOST_CONTINUING_BYTE
  return index
end

local OPEN_PARENTHESIS = string.byte("(")
local CLOSE_PARENTHESIS = string.byte(")")
local ZERO = string.byte("0")
local NINE = string.byte("9")

-- Returns how many frames of input the string holds, compressed as InputCompression writes them or not: in compressed inputs each
-- input is followed by how many frames it repeats, and inputs that are digits are written out in parentheses
---@param inputs string
---@return integer
local function countInputFrames(inputs)
  local frames = 0
  local index = 1
  local length = #inputs
  while index <= length do
    local byte = inputs:byte(index)
    if byte == OPEN_PARENTHESIS then
      local closing = inputs:find(")", index + 1, true)
      if not closing then
        return utf8.len(inputs) or length
      end
      frames = frames + closing - index - 1
      index = closing + 1
    else
      local countStart = findNextCharacter(inputs, index)
      local countEnd = countStart
      while countEnd <= length and inputs:byte(countEnd) >= ZERO and inputs:byte(countEnd) <= NINE do
        countEnd = countEnd + 1
      end
      if countEnd == countStart or byte == CLOSE_PARENTHESIS then
        return utf8.len(inputs) or length
      end
      frames = frames + tonumber(inputs:sub(countStart, countEnd - 1))
      index = countEnd
    end
  end
  return frames
end

-- Returns how many frames the replay's game lasted: what it says, or else the frames of its longest player's inputs
---@param replay ReplayV3
---@return integer?
local function getDurationOf(replay)
  local duration = tonumber(replay.metadata.duration)
  if duration then
    return duration
  end
  local longest
  for _, stack in pairs(replay.stacks or {}) do
    if type(stack.inputs) == "string" then
      local frames = countInputFrames(stack.inputs)
      if not longest or frames > longest then
        longest = frames
      end
    end
  end
  return longest
end

-- Returns the part of a replay file's name that sorts it by age, the name without its engine version, as the game names its files
---@param fileName string
---@return string
function ReplayEntry.getFileAgeKey(fileName)
  return (fileName:gsub("^v%d+%-", ""))
end

local FILE_TIME_PATTERN = "^(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)%-(%d%d)%-(%d%d)"

-- Returns whether the replay file of the first name was saved before that of the second, by their names, a name without a time first
---@param a string
---@param b string
---@return boolean
function ReplayEntry.isOlderFileName(a, b)
  local keyA, keyB = ReplayEntry.getFileAgeKey(a), ReplayEntry.getFileAgeKey(b)
  local hasTimeA, hasTimeB = keyA:find(FILE_TIME_PATTERN) ~= nil, keyB:find(FILE_TIME_PATTERN) ~= nil
  if hasTimeA ~= hasTimeB then
    return hasTimeB
  elseif keyA ~= keyB then
    return keyA < keyB
  end
  return a < b
end

-- Returns the time the replay file's name says it was saved at, as a replay's metadata writes it, nil for a name not saying
---@param fileName string
---@return integer?
function ReplayEntry.getFileTimestamp(fileName)
  local year, month, day, hour, minute, second =
    ReplayEntry.getFileAgeKey(fileName):match(FILE_TIME_PATTERN)
  if not year then
    return nil
  end
  return os.time({year = Time.parseDatePart(year), month = Time.parseDatePart(month), day = Time.parseDatePart(day),
                  hour = Time.parseDatePart(hour), min = Time.parseDatePart(minute), sec = Time.parseDatePart(second)})
end

-- Returns the entry of a replay file that couldn't be read as a replay
---@param path string
---@param problem string
---@return ReplayEntry
function ReplayEntry.createUnreadable(path, problem)
  local entry = newTable(FIELD_COUNT, 0)
  entry[PATH] = path
  entry[PROBLEM] = problem
  entry[PLAYER_COUNT] = 0
  return setmetatable(entry, ReplayEntry)
end

-- Returns the entry of the replay in the file at the path
---@param path string
---@param replay ReplayV3 the replay, upgraded to the current format
---@return ReplayEntry
function ReplayEntry.createFromReplay(path, replay)
  local metadata = replay.metadata
  local players = metadata.stacks or {}
  local entry = newTable(FIELD_COUNT + #players * PLAYER_FIELD_COUNT, 0)
  entry[PATH] = path
  entry[TIMESTAMP] = keepTimestamp(metadata.timestamp)
  entry[MODE] = getModeOf(metadata)
  entry[RANKED] = metadata.ranked == true
  entry[DURATION] = getDurationOf(replay)
  entry[WINNER_STACK_INDEX] = tonumber(metadata.winnerIndex)
  entry[STAGE_ID] = keepString(metadata.stageId)
  entry[ENGINE_VERSION] = replay.engineVersion
  entry[HAS_BROKEN_GARBAGE] = ReplayV3.hasBrokenGarbage(replay)
  entry[PLAYER_COUNT] = #players
  for i, player in ipairs(players) do
    local stack = replay.stacks[player.stackIndex or i]
    local analytics = player.analytics
    entry[getPlayerSlot(i, NAME)] = keepString(player.name)
    local publicId = tonumber(player.publicId)
    if publicId and publicId > 0 then
      entry[getPlayerSlot(i, PUBLIC_ID)] = publicId
    end
    entry[getPlayerSlot(i, CHARACTER_ID)] = keepString(player.characterId)
    entry[getPlayerSlot(i, LEVEL)] = tonumber(player.level)
    entry[getPlayerSlot(i, DIFFICULTY)] = tonumber(player.difficulty)
    local levelData = stack and stack.levelData
    entry[getPlayerSlot(i, STARTING_SPEED)] = levelData and tonumber(levelData.startingSpeed)
    entry[getPlayerSlot(i, WINS)] = tonumber(player.wins)
    entry[getPlayerSlot(i, STACK_INDEX)] = player.stackIndex
    entry[getPlayerSlot(i, CHALLENGE_DIFFICULTY)] = tonumber(player.challengeModeDifficulty)
    entry[getPlayerSlot(i, CHALLENGE_STAGE)] = tonumber(player.stageIndex)
    if type(analytics) == "table" then
      entry[getPlayerSlot(i, SCORE)] = tonumber(analytics.score)
      local swaps = tonumber(analytics.swap_count) or 0
      local moves = tonumber(analytics.move_count) or 0
      entry[getPlayerSlot(i, ACTIONS)] = swaps + moves
      entry[getPlayerSlot(i, GARBAGE_LINES)] = tonumber(analytics.sent_garbage_lines)
    end
  end
  return setmetatable(entry, ReplayEntry)
end

-- Returns the replay in the data, upgraded to the current format and validated, or nothing and why not. One saved before replays kept
-- their time has none, where the upgrade gives it the time now.
---@param data table? a replay's data as its file holds it
---@return ReplayV3?
---@return string? error
function ReplayEntry.readReplay(data)
  local success, replay = pcall(function()
    ---@cast data table
    local replayVersion = tonumber(data.replayVersion) or 1
    local replay = ReplayV3.createFromTable(data, true)
    ReplayV3.validate(replay)
    if replayVersion < 3 and data.timestamp == nil then
      replay.metadata.timestamp = nil
    end
    return replay
  end)
  if not success then
    return nil, tostring(replay)
  end
  return replay
end

-- Returns the entry of the data a replay file holds, an unreadable one when it isn't a replay
---@param path string
---@param data table
---@return ReplayEntry
function ReplayEntry.createFromData(path, data)
  local replay, problem = ReplayEntry.readReplay(data)
  if not replay then
    return ReplayEntry.createUnreadable(path, problem or "not a replay")
  end
  local success, entry = pcall(ReplayEntry.createFromReplay, path, replay)
  if not success then
    return ReplayEntry.createUnreadable(path, tostring(entry))
  end
  return entry
end

-- Returns the entry of the replay file at the path, an unreadable one when it isn't a replay
---@param path string
---@return ReplayEntry
function ReplayEntry.createFromFile(path)
  local data, failure, decodeError = fileUtils.readJsonFile(path)
  if type(data) == "table" then
    return ReplayEntry.createFromData(path, data)
  end
  return ReplayEntry.createUnreadable(path, decodeError or failure or "not a replay")
end

-- Returns the entry of the values a thread sent, copied into a flat array: a channel passes a table without its methods and
-- keeps its numbered fields as a hash, which takes several times the memory
---@param values table
---@return ReplayEntry
function ReplayEntry.restore(values)
  local count = FIELD_COUNT + (values[PLAYER_COUNT] or 0) * PLAYER_FIELD_COUNT
  local entry = newTable(count, 0)
  for i = 1, count do
    entry[i] = values[i]
  end
  return setmetatable(entry, ReplayEntry)
end

---@return string
function ReplayEntry:getPath()
  return self[PATH]
end

-- Returns the path of the folder the replay's file is in
---@return string
function ReplayEntry:getFolder()
  return self[PATH]:match("(.*)/") or ""
end

-- Returns the name of the replay's file
---@return string
function ReplayEntry:getFileName()
  return self[PATH]:match("[^/]*$")
end

-- Returns why the file couldn't be read as a replay, nil for a replay
---@return string?
function ReplayEntry:getProblem()
  return self[PROBLEM]
end

-- Returns when the game started, as replays save it (see to_UTC), nil when the file doesn't say
---@return integer?
function ReplayEntry:getTimestamp()
  return self[TIMESTAMP]
end

-- Returns the mode the game was played in as a replay's metadata names it, versus for a game of two players that doesn't say
---@return string?
function ReplayEntry:getMode()
  return self[MODE]
end

---@return boolean
function ReplayEntry:isRanked()
  return self[RANKED] == true
end

-- Returns how long the game lasted in frames, nil when the replay doesn't say
---@return integer?
function ReplayEntry:getDurationFrames()
  return self[DURATION]
end

---@return string?
function ReplayEntry:getStageId()
  return self[STAGE_ID]
end

-- Returns whether this version of the game can watch the replay
---@return boolean
function ReplayEntry:canBeViewed()
  return ReplayV3.canEngineVersionBeViewed(self[ENGINE_VERSION], self[HAS_BROKEN_GARBAGE] == true)
end

---@return integer
function ReplayEntry:getPlayerCount()
  return self[PLAYER_COUNT]
end

-- Returns the name the replay keeps for the player, nil for none, as a local game without names saves ""
---@param index integer
---@return string?
function ReplayEntry:getPlayerName(index)
  local name = self[getPlayerSlot(index, NAME)]
  return name ~= "" and name or nil
end

-- Returns the public id of the player's account, nil for a player without one, whom the game saves with -1
---@param index integer
---@return integer?
function ReplayEntry:getPlayerPublicId(index)
  return self[getPlayerSlot(index, PUBLIC_ID)]
end

---@param index integer
---@return string?
function ReplayEntry:getPlayerCharacterId(index)
  return self[getPlayerSlot(index, CHARACTER_ID)]
end

---@param index integer
---@return integer?
function ReplayEntry:getPlayerLevel(index)
  return self[getPlayerSlot(index, LEVEL)]
end

-- Returns the classic difficulty the player played at, nil for a player of a level
---@param index integer
---@return integer?
function ReplayEntry:getPlayerDifficulty(index)
  return self[getPlayerSlot(index, DIFFICULTY)]
end

-- Returns the speed the player's stack started at, nil when the replay doesn't say
---@param index integer
---@return integer?
function ReplayEntry:getPlayerStartingSpeed(index)
  return self[getPlayerSlot(index, STARTING_SPEED)]
end

-- Returns the player's wins going into the game, nil when the replay doesn't count them
---@param index integer
---@return integer?
function ReplayEntry:getPlayerWins(index)
  return self[getPlayerSlot(index, WINS)]
end

-- Returns the challenge difficulty a computer's player kept, nil for any other player
---@param index integer
---@return integer?
function ReplayEntry:getPlayerChallengeDifficulty(index)
  return self[getPlayerSlot(index, CHALLENGE_DIFFICULTY)]
end

-- Returns the challenge stage a computer's player kept, nil for any other player
---@param index integer
---@return integer?
function ReplayEntry:getPlayerChallengeStage(index)
  return self[getPlayerSlot(index, CHALLENGE_STAGE)]
end

---@param index integer
---@return integer?
function ReplayEntry:getPlayerScore(index)
  return self[getPlayerSlot(index, SCORE)]
end

-- Returns the player's swaps and moves a minute, nil when the replay doesn't say
---@param index integer
---@return number?
function ReplayEntry:getPlayerActionsPerMinute(index)
  local actions, duration = self[getPlayerSlot(index, ACTIONS)], self[DURATION]
  if actions and duration and duration > 0 then
    return actions / (duration / FRAMES_PER_MINUTE)
  end
end

-- Returns the garbage lines the player sent a minute, nil when the replay doesn't say
---@param index integer
---@return number?
function ReplayEntry:getPlayerGarbagePerMinute(index)
  local lines, duration = self[getPlayerSlot(index, GARBAGE_LINES)], self[DURATION]
  if lines and duration and duration > 0 then
    return lines / (duration / FRAMES_PER_MINUTE)
  end
end

-- Returns the index of the player of the name, nil when no player has it or the name is empty
---@param name string?
---@return integer?
function ReplayEntry:findPlayerNamed(name)
  if not name or name == "" then
    return nil
  end
  for i = 1, self[PLAYER_COUNT] do
    if self:getPlayerName(i) == name then
      return i
    end
  end
end

-- Returns the indices of the players the player of the name played against: every other player, or every player when none
-- has the name
---@param ownName string?
---@return integer[]
function ReplayEntry:getOpponentIndices(ownName)
  local ownIndex = self:findPlayerNamed(ownName)
  local indices = {}
  for i = 1, self[PLAYER_COUNT] do
    if i ~= ownIndex then
      indices[#indices + 1] = i
    end
  end
  return indices
end

-- Returns the players the replay is about: the one of the name, or else every player
---@param ownName string?
---@return integer[]
function ReplayEntry:getFocusedPlayerIndices(ownName)
  local ownIndex = self:findPlayerNamed(ownName)
  if ownIndex then
    return {ownIndex}
  end
  local indices = {}
  for index = 1, self[PLAYER_COUNT] do
    indices[index] = index
  end
  return indices
end

-- Returns the key telling the player apart from others: their public id, or else their name in lowercase; nil for a player with
-- neither
---@param index integer
---@return string?
function ReplayEntry:getPlayerKey(index)
  local publicId = self:getPlayerPublicId(index)
  if publicId then
    return "#" .. publicId
  end
  local name = self:getPlayerName(index)
  return name and "@" .. name:lower() or nil
end

-- Returns whether the player won the game
---@param index integer
---@return boolean
function ReplayEntry:isPlayerWinner(index)
  local winner = self[WINNER_STACK_INDEX]
  return winner ~= nil and winner == self[getPlayerSlot(index, STACK_INDEX)]
end

return ReplayEntry
