local PuzzleSet = require("client.src.PuzzleSet")
local Puzzle = require("common.engine.Puzzle")
local json = require('common.lib.dkjson')
local FileUtils = require('client.src.FileUtils')
local class = require("common.lib.class")

local PuzzleSetTests = class(function() end)

function PuzzleSetTests.updatePuzzleValid()
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 5, stack = "1254216999999952"})
  local puzzle2 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 3, stack = "2134567890123456"})
  local puzzleSet = PuzzleSet("Test Set", "Test description", {puzzle1})
  
  local newPuzzle = Puzzle({puzzleType = "chain", startTiming = "countdown", moves = 1, stack = "9876543210987654"})
  puzzleSet:updatePuzzle(1, newPuzzle)
  
  local updatedPuzzle = puzzleSet:getPuzzle(1)
  assert(updatedPuzzle.puzzleType == "chain")
  assert(updatedPuzzle.startTiming == "countdown")
  assert(updatedPuzzle.moves == 1)
  assert(updatedPuzzle.stack == "9876543210987654")
end

function PuzzleSetTests.generateSaveDataValid()
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 5, stack = "1254216999999952"})
  local puzzle2 = Puzzle({goals = {"x2"}, startTiming = "countdown", moves = 3, stack = "2134567890123456",
                          cursorStartLeft = {row = 2, column = 3}})
  local puzzleSet = PuzzleSet("Test Set", "A test description", {puzzle1, puzzle2})
  
  local data = puzzleSet:generateSaveData()
  
  assert(data.Version == 4)
  assert(data["Puzzle Sets"] ~= nil)
  assert(#data["Puzzle Sets"] == 1)
  
  local puzzleSetData = data["Puzzle Sets"][1]
  assert(puzzleSetData["Set Name"] == "Test Set")
  assert(puzzleSetData["Description"] == "A test description")
  assert(puzzleSetData["Puzzles"] ~= nil)
  assert(#puzzleSetData["Puzzles"] == 2)
  
  local puzzleData1 = puzzleSetData["Puzzles"][1]
  assert(#puzzleData1["Puzzle Type"] == 1 and puzzleData1["Puzzle Type"][1] == "Empty Board")
  assert(puzzleData1["StartTiming"] == "Immediately")
  assert(puzzleData1["Moves"] == 5)
  assert(puzzleData1["Stack"] == "1254216999999952")
  assert(puzzleData1["CursorStartLeft"] == nil)
  
  local puzzleData2 = puzzleSetData["Puzzles"][2]
  assert(#puzzleData2["Puzzle Type"] == 1 and puzzleData2["Puzzle Type"][1] == "x2")
  assert(puzzleData2["StartTiming"] == "Countdown")
  assert(puzzleData2["Moves"] == 3)
  assert(puzzleData2["Stack"] == "2134567890123456")
  assert(puzzleData2["CursorStartLeft"] ~= nil)
  assert(puzzleData2["CursorStartLeft"].Row == 2)
  assert(puzzleData2["CursorStartLeft"].Column == 3)
end

-- a goal list has no spelling for the chain rule of version 3 files, so a version 4 file cannot hold such a puzzle
function PuzzleSetTests.generateSaveDataRefusesTheOldChainRule()
  local puzzleSet = PuzzleSet("Test Set", "A test description", {Puzzle({puzzleType = "chain", stack = "011010"})})

  local succeeded, message = pcall(puzzleSet.generateSaveData, puzzleSet)

  assert(not succeeded, "writing it would make a puzzle that no longer loads")
  assert(string.find(tostring(message), "chain", 1, true))
end

function PuzzleSetTests.generateSaveDataNoPuzzles()
  local puzzleSet = PuzzleSet("Test Set", "A test description", {})
  
  local data = puzzleSet:generateSaveData()
  
  assert(data.Version == 4)
  assert(data["Puzzle Sets"] ~= nil)
  assert(#data["Puzzle Sets"] == 1)
  assert(data["Puzzle Sets"][1]["Set Name"] == "Test Set")
  assert(data["Puzzle Sets"][1]["Description"] == "A test description")
  assert(data["Puzzle Sets"][1]["Puzzles"] ~= nil)
  assert(#data["Puzzle Sets"][1]["Puzzles"] == 0)
end

function PuzzleSetTests.generateSaveDataWithOptionalFields()
  local puzzle = Puzzle({
    puzzleType = "clear", 
    startTiming = "firstSwap", 
    moves = 10, 
    stack = "9876543210987654",
    stopTime = 15,
    shakeTime = 8,
    panelBuffer = "111222333",
    garbagePanelBuffer = "444555666"
  })
  local puzzleSet = PuzzleSet("Complex Set", nil, {puzzle})
  
  local data = puzzleSet:generateSaveData()
  local puzzleData = data["Puzzle Sets"][1]["Puzzles"][1]
  
  assert(puzzleData["Stop"] == 15)
  assert(puzzleData["Shake"] == 8)
  assert(puzzleData["PanelBuffer"] == "111222333")
  assert(puzzleData["GarbagePanelBuffer"] == "444555666")
end

function PuzzleSetTests.testJSONValidityRequirement1()
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 1, stack = "2100001200001200"})
  local puzzle2 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 1, stack = "6400006400004600006400006400"})
  local puzzleSet = PuzzleSet("Test Set", "Test description", {puzzle1, puzzle2})
  
  local data = puzzleSet:generateSaveData()
  
  local baseEncoded = json.encode(data, {indent = true, pretty = true, keyorder = PuzzleSet.keyOrder})
  local encoded = FileUtils.prettifyJson(baseEncoded)
  
  -- Test that the JSON is valid by attempting to decode it
  local decoded, pos, err = json.decode(encoded)
  assert(decoded ~= nil, "JSON should be valid and decodable: " .. tostring(err or "unknown error"))
  assert(err == nil, "JSON should not have decode errors: " .. tostring(err))
  
  -- Test that there are no duplicate keys by checking structure integrity
  assert(decoded.Version == 4, "Version should be preserved correctly")
  assert(decoded["Puzzle Sets"] ~= nil, "Puzzle Sets should exist")
  assert(#decoded["Puzzle Sets"] == 1, "Should have exactly one puzzle set")
  assert(decoded["Puzzle Sets"][1]["Puzzles"] ~= nil, "Puzzles should exist")
  assert(#decoded["Puzzle Sets"][1]["Puzzles"] == 2, "Should have exactly two puzzles")
end

function PuzzleSetTests.testUnchangedPuzzlePreservationRequirement3()
  -- Puzzles that were not edited shouldn't be changed when you use the puzzle editor
  -- This tests that when we update one puzzle in a set, the other puzzles remain exactly the same
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 1, stack = "2100001200001200"})
  local puzzle2 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 2, stack = "6400006400004600006400006400"})
  local puzzle3 = Puzzle({goals = {"x2"}, startTiming = "countdown", moves = 3, stack = "1234567890123456"})
  
  local originalPuzzleSet = PuzzleSet("Test Set", "Test description", {puzzle1, puzzle2, puzzle3})
  
  -- Generate the original save data
  local originalData = originalPuzzleSet:generateSaveData()
  local originalEncoded = json.encode(originalData, {indent = true, pretty = true, keyorder = PuzzleSet.keyOrder})
  
  -- Get the original puzzle data for comparison
  local originalPuzzle1Data = originalData["Puzzle Sets"][1]["Puzzles"][1]
  local originalPuzzle2Data = originalData["Puzzle Sets"][1]["Puzzles"][2]  
  local originalPuzzle3Data = originalData["Puzzle Sets"][1]["Puzzles"][3]
  
  -- Now simulate editing only the second puzzle
  local modifiedPuzzle2 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 5, stack = "9999999999999999"})
  originalPuzzleSet:updatePuzzle(2, modifiedPuzzle2)
  
  -- Generate the new save data
  local newData = originalPuzzleSet:generateSaveData()
  local newEncoded = json.encode(newData, {indent = true, pretty = true, keyorder = PuzzleSet.keyOrder})
  
  -- Get the new puzzle data for comparison
  local newPuzzle1Data = newData["Puzzle Sets"][1]["Puzzles"][1]
  local newPuzzle2Data = newData["Puzzle Sets"][1]["Puzzles"][2]
  local newPuzzle3Data = newData["Puzzle Sets"][1]["Puzzles"][3]
  
  -- Test that puzzle 1 (unchanged) remains exactly the same
  assert(originalPuzzle1Data["Stack"] == newPuzzle1Data["Stack"], "Puzzle 1 stack should be unchanged")
  assert(originalPuzzle1Data["Moves"] == newPuzzle1Data["Moves"], "Puzzle 1 moves should be unchanged")
  assert(originalPuzzle1Data["Puzzle Type"][1] == newPuzzle1Data["Puzzle Type"][1], "Puzzle 1 type should be unchanged")
  assert(originalPuzzle1Data["StartTiming"] == newPuzzle1Data["StartTiming"], "Puzzle 1 start timing should be unchanged")
  
  -- Test that puzzle 3 (unchanged) remains exactly the same
  assert(originalPuzzle3Data["Stack"] == newPuzzle3Data["Stack"], "Puzzle 3 stack should be unchanged")
  assert(originalPuzzle3Data["Moves"] == newPuzzle3Data["Moves"], "Puzzle 3 moves should be unchanged")
  assert(originalPuzzle3Data["Puzzle Type"][1] == newPuzzle3Data["Puzzle Type"][1], "Puzzle 3 type should be unchanged")
  assert(originalPuzzle3Data["StartTiming"] == newPuzzle3Data["StartTiming"], "Puzzle 3 start timing should be unchanged")
  
  -- Test that puzzle 2 (changed) has been updated correctly
  assert(newPuzzle2Data["Stack"] == "9999999999999999", "Puzzle 2 stack should be updated")
  assert(newPuzzle2Data["Moves"] == 5, "Puzzle 2 moves should be updated")
  assert(originalPuzzle2Data["Stack"] ~= newPuzzle2Data["Stack"], "Puzzle 2 stack should be different from original")
  assert(originalPuzzle2Data["Moves"] ~= newPuzzle2Data["Moves"], "Puzzle 2 moves should be different from original")
end

function PuzzleSetTests.testExactJSONFormatting()
  local logger = require("common.lib.logger")
  
  -- Test exact character-for-character formatting
  local puzzle = Puzzle({goals = {"Empty Board", "x2"}, startTiming = "immediately", moves = 1,
                         stack = string.rep("0", 66) .. "060660"})
  local puzzleSet = PuzzleSet("Test Set", "Test description", {puzzle})
  
  local data = puzzleSet:generateSaveData()
  local encoded = json.encode(data, {indent = true, pretty = true, keyorder = PuzzleSet.keyOrder})
  local prettified = FileUtils.prettifyJson(encoded)
  
  -- Define the exact expected format
  local expected = [[{
  "Version": 4,
  "Puzzle Sets":
  [
    {
      "Set Name": "Test Set",
      "Description": "Test description",
      "Puzzles":
      [
        {
          "Puzzle Type":
          [
            "Empty Board",
            "x2"
          ],
          "StartTiming": "Immediately",
          "Moves": 1,
          "Stack": "000000000000000000000000000000000000000000000000000000000000000000060660"
        }
      ]
    }
  ]
}]]
  
  -- Character by character comparison
  assert(prettified == expected, "JSON formatting should match exactly")
end

function PuzzleSetTests.testLoadV3WithoutStartTiming()
  -- Test that loading a v3 puzzle without StartTiming works
  local puzzleSetData = {
    ["Set Name"] = "Test Set",
    ["Description"] = "Test description",
    ["Puzzles"] = {
      {
        ["Puzzle Type"] = "moves",
        ["Moves"] = 5,
        ["Stack"] = "1254216999999952"
      }
    }
  }

  local result = PuzzleSet.loadV3(puzzleSetData)
  assert(result ~= nil, "Should have loaded puzzle set")
  assert(#result.puzzles == 1, "Should have one puzzle")
end

-- a hidden puzzle is still in the file, so the puzzles after it sit further down there than they do
-- in the set; saving by the set position would write over a puzzle the player never opened
function PuzzleSetTests.testSavingAPuzzleAfterAHiddenOneWritesTheEntryItCameFrom()
  local fileData = {
    [PuzzleSet.ROOT_PROPERTY.VERSION] = 3,
    [PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS] = {
      {
        ["Set Name"] = "Test Set",
        ["Puzzles"] = {
          {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "12542169f9999952"},
          {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "1254216999999952"}
        }
      }
    }
  }
  local set = PuzzleSet.loadV3(fileData[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS][1])
  assert(set and #set.puzzles == 1, "the invalid first puzzle is hidden")

  local edited = Puzzle.newPuzzleWithPuzzleString("1254216999999953", set.puzzles[1])
  local root = PuzzleSet("root", nil, {}, {set})
  assert(root:updatePuzzleInFileData(fileData, set, 1, edited), "the puzzle should be found in the file")

  local writtenPuzzles = fileData[PuzzleSet.ROOT_PROPERTY.PUZZLE_SETS][1]["Puzzles"]
  assert(writtenPuzzles[1]["Stack"] == "12542169f9999952", "the hidden puzzle is left alone, got " .. writtenPuzzles[1]["Stack"])
  assert(writtenPuzzles[2]["Stack"] == "1254216999999953", "the edit lands on the entry it came from, got " .. writtenPuzzles[2]["Stack"])
end

function PuzzleSetTests.testLoadV3HidesInvalidPuzzles()
  local puzzleSetData = {
    ["Set Name"] = "Test Set",
    ["Puzzles"] = {
      -- the second is the first with one character swapped for an illegal one, so an f is all that
      -- separates a puzzle that loads from one that does not; the third is invalid a second way
      {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "1254216999999952"},
      {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "12542169f9999952"},
      {["Puzzle Type"] = "garbageGoal", ["Moves"] = 5, ["Stack"] = "1254216999999953"}
    }
  }

  local result = PuzzleSet.loadV3(puzzleSetData)
  assert(result ~= nil, "Should have loaded puzzle set")
  assert(#result.puzzles == 1, "invalid puzzles are hidden, expected 1 but got " .. #result.puzzles)
  -- every entry has its own stack, so this says which one survived rather than only how many did
  assert(result.puzzles[1].stack == "1254216999999952", "the valid puzzle is the one kept, got " .. result.puzzles[1].stack)
end

-- A puzzle with nothing to play is as much a mistake in the file as an invalid one, so it is hidden
-- rather than read, because reading it means handing the constructor a nil to build a puzzle out of
function PuzzleSetTests.testLoadV3HidesAPuzzleWithoutAPuzzleType()
  local set = PuzzleSet.loadV3({["Set Name"] = "Test Set", ["Puzzles"] = {
    {["Moves"] = 5, ["Stack"] = "1254216999999952"},
    {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "1254216999999953"}
  }})
  assert(set and #set.puzzles == 1, "the puzzle without a type is hidden and the other still loads")
  assert(set.puzzles[1].stack == "1254216999999953", "the puzzle that survived is the one with a type")
end

function PuzzleSetTests.testLoadV3HidesAPuzzleWithoutAStack()
  local set = PuzzleSet.loadV3({["Set Name"] = "Test Set", ["Puzzles"] = {
    {["Puzzle Type"] = "moves", ["Moves"] = 5},
    {["Puzzle Type"] = "moves", ["Moves"] = 5, ["Stack"] = "1254216999999953"}
  }})
  assert(set and #set.puzzles == 1, "the puzzle without a stack is hidden and the other still loads")
  assert(set.puzzles[1].stack == "1254216999999953", "the puzzle that survived is the one with a stack")
end

-- counts the puzzles in the raw file data so a puzzle the loader hid for failing validation is noticed
local function countPuzzlesInData(puzzleSetData)
  local count = #(puzzleSetData["Puzzles"] or {})
  for _, child in ipairs(puzzleSetData["Puzzle Sets"] or {}) do
    count = count + countPuzzlesInData(child)
  end
  return count
end

local function countPuzzlesInSet(puzzleSet)
  local count = #puzzleSet.puzzles
  for _, child in ipairs(puzzleSet.puzzleSets) do
    count = count + countPuzzlesInSet(child)
  end
  return count
end

function PuzzleSetTests.testEveryBundledPuzzleValidates()
  local path = "client/assets/default_data/puzzles/Puzzles.json"
  local data = FileUtils.readJsonFile(path)
  assert(data, "bundled puzzle file should load")
  local expected = countPuzzlesInData(data)
  local loaded = 0
  for _, puzzleSet in ipairs(PuzzleSet.loadFromFile(path)) do
    loaded = loaded + countPuzzlesInSet(puzzleSet)
  end
  assert(expected > 200, "expected the bundled puzzles, found " .. expected)
  assert(loaded == expected, "every bundled puzzle should validate, " .. expected - loaded .. " of " .. expected .. " were hidden")
end

local function clearPuzzleWithStartTiming(startTiming)
  return {["Set Name"] = "Test Set", ["Puzzles"] = {
    {
      ["Puzzle Type"] = "clear",
      ["Stack"] = "[====]112122",
      ["GarbagePanelBuffer"] = "999999",
      ["StartTiming"] = startTiming,
      ["CursorStartLeft"] = {["Row"] = 1, ["Column"] = 3}
    }
  }}
end

-- files were saved as firstSwap and so on, while the loader since 292f5fda looked for First Swap, so both are read
function PuzzleSetTests.testBothStartTimingSpellingsAreRead()
  local function load(startTiming)
    return assert(PuzzleSet.loadV3(clearPuzzleWithStartTiming(startTiming))).puzzles[1].startTiming
  end

  assert(load("firstSwap") == Puzzle.START_TIMINGS.firstSwap, "firstSwap is read")
  assert(load("countdown") == Puzzle.START_TIMINGS.countdown, "countdown is read")
  assert(load("immediately") == Puzzle.START_TIMINGS.immediately, "immediately is read")
  assert(load("First Swap") == Puzzle.START_TIMINGS.firstSwap, "First Swap is read")
  assert(load("First Input") == Puzzle.START_TIMINGS.firstInput, "First Input is read")
  assert(load("Countdown") == Puzzle.START_TIMINGS.countdown, "Countdown is read")
  assert(load("Immediately") == Puzzle.START_TIMINGS.immediately, "Immediately is read")
  assert(load(nil) == Puzzle.START_TIMINGS.firstInput, "a clear puzzle with a cursor defaults to firstInput")
end

-- a value that is not a start timing is a mistake in the file, not a puzzle that should quietly play by its default
function PuzzleSetTests.testAPuzzleWithAnUnknownStartTimingIsHidden()
  local set = PuzzleSet.loadV3(clearPuzzleWithStartTiming("Unknown"))
  assert(set and #set.puzzles == 0, "a puzzle with an unknown StartTiming should not load")
end

-- every clear puzzle is won by running past its buffer, whether the file gives it one or not
local function clearPuzzleData(stack, buffer)
  return {["Set Name"] = "Test Set", ["Puzzles"] = {
    {["Puzzle Type"] = "clear", ["Stack"] = stack, ["GarbagePanelBuffer"] = buffer}
  }}
end

function PuzzleSetTests.testAClearPuzzleWithoutABufferIsWonByRunningPastIt()
  local twoRowsOfGarbage = "[==========]112122"
  local set = PuzzleSet.loadV3(clearPuzzleData(twoRowsOfGarbage, nil))
  assert(set and #set.puzzles == 1, "a clear puzzle without a buffer loads")
  local rules = set.puzzles[1]:toGameMode().matchRules
  assert(rules.stackWinConditions["GARBAGE_BUFFER_EXCEEDED"] == 0, "its first revealed row runs past the buffer")
  assert(rules.stackWinConditions["MATCHABLE_GARBAGE_PANELS"] == nil, "hitting every block is no longer a puzzle goal")
end

function PuzzleSetTests.testAClearPuzzleWithABufferIsWonByRunningPastIt()
  local twoRowsOfGarbage = "[==========]112122"
  local short = PuzzleSet.loadV3(clearPuzzleData(twoRowsOfGarbage, "1234"))
  assert(short)
  assert(short.puzzles[1].garbageBuffer == "1234", "the buffer is kept")
  local rules = short.puzzles[1]:toGameMode().matchRules
  assert(rules.stackWinConditions["GARBAGE_BUFFER_EXCEEDED"] == 0, "a buffer is what the puzzle asks for")
  assert(rules.stackWinConditions["MATCHABLE_GARBAGE_PANELS"] == nil, "the board itself is not the goal")
end

-- Version 2 had no garbage buffer at all, so its clear puzzles are won on their first revealed row
function PuzzleSetTests.testLoadV2ClearPuzzlesAreWonByRunningPastTheBuffer()
PuzzleSetTests.testOldUUIDsAreReadAndSavedBackWithoutChangingTheUUID()
  local set = PuzzleSet.loadV2({["Set Name"] = "Test Set", ["Puzzles"] = {
    {["Puzzle Type"] = "clear", ["Stack"] = "[==========]112122", ["Moves"] = 0}
  }})
  assert(#set.puzzles == 1, "a version 2 clear puzzle still loads")
  local rules = set.puzzles[1]:toGameMode().matchRules
  assert(rules.stackWinConditions["GARBAGE_BUFFER_EXCEEDED"] == 0, "version 2 clear puzzles use the same rule")
end

-- a puzzle lists the UUIDs it had before its data changed, which do not count towards its own
function PuzzleSetTests.testOldUUIDsAreReadAndSavedBackWithoutChangingTheUUID()
  local entry = {["Puzzle Type"] = "moves", ["Moves"] = 1, ["Stack"] = "1111111111111111"}
  local plain = assert(PuzzleSet.loadV3({["Set Name"] = "Test Set", ["Puzzles"] = {entry}})).puzzles[1]
  entry["Old UUIDs"] = {"first", "second"}
  local puzzle = assert(PuzzleSet.loadV3({["Set Name"] = "Test Set", ["Puzzles"] = {entry}})).puzzles[1]

  local oldUUIDs = assert(puzzle.oldUUIDs)
  assert(oldUUIDs[1] == "first" and oldUUIDs[2] == "second", "the old UUIDs are read")
  assert(puzzle.UUID == plain.UUID, "the old UUIDs are not part of the puzzle's own")
  assert(puzzle:getSaveData()["Old UUIDs"] == puzzle.oldUUIDs, "the old UUIDs are saved back")
end

local function goalPuzzleData(puzzleType)
  return {["Set Name"] = "Test Set", ["Puzzles"] = {
    {["Puzzle Type"] = puzzleType, ["Moves"] = 2, ["Stack"] = "011010"}
  }}
end

function PuzzleSetTests.testLoadV4ReadsAGoalList()
  local set = PuzzleSet.loadV4(goalPuzzleData({"Empty Board", "x4", "+6", "+6"}))
  assert(set and #set.puzzles == 1)
  assert(table.concat(set.puzzles[1]:goalsToFile(), ",") == "Empty Board,x4,+6,+6")
end

function PuzzleSetTests.testLoadV4HidesAPuzzleWithSomethingThatIsNotAGoal()
  local unknownGoal = PuzzleSet.loadV4(goalPuzzleData({"x4", "big chain"}))
  assert(unknownGoal and #unknownGoal.puzzles == 0)
  local oneWordType = PuzzleSet.loadV4(goalPuzzleData("moves"))
  assert(oneWordType and #oneWordType.puzzles == 0, "a version 4 puzzle type is a list")
end

-- a goal is written as text, so an object in the list is not a goal whatever fields it has
function PuzzleSetTests.testLoadV4HidesAPuzzleWithAGoalWrittenAsAnObject()
  for _, goal in ipairs({{kind = "chain"}, {}, {kind = "legacyChain"}}) do
    local set = PuzzleSet.loadV4(goalPuzzleData({"Empty Board", goal}))
    assert(set and #set.puzzles == 0)
  end
end

function PuzzleSetTests.testLoadV3KeepsReadingTheOneWordType()
  local set = PuzzleSet.loadV3(goalPuzzleData("Chain"))
  assert(set and #set.puzzles == 1)
  assert(set.puzzles[1].goals[1].kind == "legacyChain")
  local goalList = PuzzleSet.loadV3(goalPuzzleData({"x4"}))
  assert(goalList and #goalList.puzzles == 0, "a version 3 puzzle type is one word")
end

-- a version 3 file is read by games that do not know goal lists, so a puzzle saved into one keeps its one word type
function PuzzleSetTests.testSavingIntoAVersion3FileKeepsTheOneWordType()
  local puzzle = Puzzle({puzzleType = "chain", stack = "011010"})
  local set = PuzzleSet("Test Set", nil, {puzzle})
  local version3File = {["Version"] = 3, ["Puzzle Sets"] = {goalPuzzleData("chain")}}
  local version4File = {["Version"] = 4, ["Puzzle Sets"] = {goalPuzzleData({"Empty Board"})}}

  assert(set:updatePuzzleInFileData(version3File, set, 1, puzzle))
  assert(set:updatePuzzleInFileData(version4File, set, 1, Puzzle({goals = {"x2"}, stack = "011010"})))

  assert(version3File["Puzzle Sets"][1]["Puzzles"][1]["Puzzle Type"] == "chain")
  assert(version4File["Puzzle Sets"][1]["Puzzles"][1]["Puzzle Type"][1] == "x2")
end

-- the editor rewrites the whole file, so every key a bundled puzzle carries needs a place in the order,
-- or it lands wherever the table happens to iterate it
function PuzzleSetTests.testSavingKeepsTheHelpSolutionAndOldUUIDsInTheOrderTheBundledFileUses()
  local puzzleData = {
    ["Old UUIDs"] = {"a"},
    ["Solution"] = "A1",
    ["Help Description"] = "help",
    ["Stack"] = "011010",
    ["Moves"] = 1,
    ["StartTiming"] = "Immediately",
    ["Puzzle Type"] = {"Empty Board"}
  }
  local encoded = json.encode(puzzleData, {indent = true, pretty = true, keyorder = PuzzleSet.keyOrder})

  local stackAt = encoded:find('"Stack"', 1, true)
  local helpAt = encoded:find('"Help Description"', 1, true)
  local solutionAt = encoded:find('"Solution"', 1, true)
  local oldUUIDsAt = encoded:find('"Old UUIDs"', 1, true)
  assert(stackAt < helpAt and helpAt < solutionAt and solutionAt < oldUUIDsAt, encoded)
end

-- Run the tests
PuzzleSetTests.updatePuzzleValid()
PuzzleSetTests.generateSaveDataValid()
PuzzleSetTests.generateSaveDataRefusesTheOldChainRule()
PuzzleSetTests.generateSaveDataNoPuzzles()
PuzzleSetTests.generateSaveDataWithOptionalFields()
PuzzleSetTests.testJSONValidityRequirement1()
PuzzleSetTests.testUnchangedPuzzlePreservationRequirement3()
PuzzleSetTests.testExactJSONFormatting()
PuzzleSetTests.testLoadV3WithoutStartTiming()
PuzzleSetTests.testLoadV3HidesInvalidPuzzles()
PuzzleSetTests.testLoadV3HidesAPuzzleWithoutAPuzzleType()
PuzzleSetTests.testLoadV3HidesAPuzzleWithoutAStack()
PuzzleSetTests.testSavingAPuzzleAfterAHiddenOneWritesTheEntryItCameFrom()
PuzzleSetTests.testEveryBundledPuzzleValidates()
PuzzleSetTests.testBothStartTimingSpellingsAreRead()
PuzzleSetTests.testAPuzzleWithAnUnknownStartTimingIsHidden()
PuzzleSetTests.testAClearPuzzleWithoutABufferIsWonByRunningPastIt()
PuzzleSetTests.testAClearPuzzleWithABufferIsWonByRunningPastIt()
PuzzleSetTests.testLoadV2ClearPuzzlesAreWonByRunningPastTheBuffer()
PuzzleSetTests.testLoadV4ReadsAGoalList()
PuzzleSetTests.testLoadV4HidesAPuzzleWithSomethingThatIsNotAGoal()
PuzzleSetTests.testLoadV4HidesAPuzzleWithAGoalWrittenAsAnObject()
PuzzleSetTests.testLoadV3KeepsReadingTheOneWordType()
PuzzleSetTests.testSavingIntoAVersion3FileKeepsTheOneWordType()
PuzzleSetTests.testSavingKeepsTheHelpSolutionAndOldUUIDsInTheOrderTheBundledFileUses()

return PuzzleSetTests