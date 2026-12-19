local ui = require("client.src.ui")
local logger = require("common.lib.logger")

-- Returns a group of buttons for the values with the given one selected, and the values its onChange was called with
---@param values string[]
---@param selectedIndex integer
---@return ButtonGroup group
---@return string[] changes
local function groupOf(values, selectedIndex)
  local buttons = {}
  for i, value in ipairs(values) do
    buttons[i] = ui.TextButton({label = ui.Label.createBody({text = value, translate = false})})
  end
  local changes = {}
  local group = ui.ButtonGroup({
    buttons = buttons,
    values = values,
    selectedIndex = selectedIndex,
    onChange = function(group, value) changes[#changes + 1] = value end,
  })
  return group, changes
end

local function testRemovingTheSelectedButtonSelectsTheOneTakingItsPlace()
  local group, changes = groupOf({"a", "b", "c"}, 2)

  group:removeButtonByValue("b")

  assert(group.value == "c", "the button after it is selected, not " .. tostring(group.value))
  assert(#changes == 1 and changes[1] == "c", "onChange reports the new value")
  logger.trace("passed test testRemovingTheSelectedButtonSelectsTheOneTakingItsPlace")
end

local function testRemovingTheLastSelectedButtonSelectsTheOneBeforeIt()
  local group, changes = groupOf({"a", "b", "c"}, 3)

  group:removeButtonByValue("c")

  assert(group.value == "b", "the button before it is selected, not " .. tostring(group.value))
  assert(#changes == 1 and changes[1] == "b", "onChange reports the new value")
  logger.trace("passed test testRemovingTheLastSelectedButtonSelectsTheOneBeforeIt")
end

local function testRemovingAnotherButtonKeepsTheSelection()
  local group, changes = groupOf({"a", "b", "c"}, 2)

  group:removeButtonByValue("a")

  assert(group.value == "b", "the selected button stays selected, not " .. tostring(group.value))
  assert(group.buttons[group.selectedIndex].label.text == "b", "the selected index follows the button")
  assert(#changes == 0, "the value did not change")
  logger.trace("passed test testRemovingAnotherButtonKeepsTheSelection")
end

logger.info("running ButtonGroupTests")
testRemovingTheSelectedButtonSelectsTheOneTakingItsPlace()
testRemovingTheLastSelectedButtonSelectsTheOneBeforeIt()
testRemovingAnotherButtonKeepsTheSelection()
