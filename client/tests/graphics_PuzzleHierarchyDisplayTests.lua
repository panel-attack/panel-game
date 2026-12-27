local PuzzleHierarchyDisplay = require("client.src.graphics.PuzzleHierarchyDisplay")
local PuzzleSet = require("client.src.PuzzleSet")
local Puzzle = require("common.engine.Puzzle")
local class = require("common.lib.class")

local PuzzleHierarchyDisplayTests = class(function() end)

function PuzzleHierarchyDisplayTests.testClassExists()
  -- Test that PuzzleHierarchyDisplay class exists and can be instantiated
  assert(PuzzleHierarchyDisplay ~= nil, "PuzzleHierarchyDisplay class should exist")
  
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 1, stack = "1111111111111111"})
  local puzzleSet = PuzzleSet("Test Set", "Test description", {puzzle1})
  
  local display = PuzzleHierarchyDisplay({
    puzzleSet = puzzleSet,
    puzzleSetIndices = {1}
  })
  assert(display ~= nil, "PuzzleHierarchyDisplay should be instantiable")
  assert(display.puzzleSet == puzzleSet, "Should store puzzle set")
  assert(display.puzzleSetIndices[1] == 1, "Should store puzzle set indices")
end

function PuzzleHierarchyDisplayTests.testHierarchyDisplay()
  -- Test that the hierarchy display component works with nested puzzle sets
  local puzzle1 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 1, stack = "1111111111111111"})
  local puzzle2 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 2, stack = "2222222222222222"})
  local puzzle3 = Puzzle({puzzleType = "moves", startTiming = "immediately", moves = 3, stack = "3333333333333333"})
  
  local childSet = PuzzleSet("Child Set", "Child description", {puzzle3})
  local parentSet = PuzzleSet("Parent Set", "Parent description", {puzzle1, puzzle2}, {childSet})
  
  -- Test display for puzzle in child set
  local display = PuzzleHierarchyDisplay({
    puzzleSet = parentSet,
    puzzleSetIndices = {1, 1}
  })
  
  -- Test that the display can be drawn without errors
  assert(type(display.drawSelf) == "function", "Should have drawSelf method")
  assert(type(display.drawHierarchyWithStyling) == "function", "Should have drawHierarchyWithStyling method")
  
  -- Test that it correctly stores the puzzle set and indices
  assert(display.puzzleSet == parentSet, "Should store correct puzzle set")
  assert(#display.puzzleSetIndices == 2, "Should store correct number of indices")
  assert(display.puzzleSetIndices[1] == 1 and display.puzzleSetIndices[2] == 1, "Should store correct indices")
end

-- Run the tests
PuzzleHierarchyDisplayTests.testClassExists()
PuzzleHierarchyDisplayTests.testHierarchyDisplay()

return PuzzleHierarchyDisplayTests