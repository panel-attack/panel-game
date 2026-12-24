local BugReportScene = require("client.src.scenes.BugReportScene")
local inputManager = require("client.src.inputManager")
local SceneRecorder = require("client.tests.SceneRecorder")

---@type table
local MAIN_MENU = {name = "MainMenuScene"}

-- Runs the test with a bug report opened after the device was used last
---@param deviceType InputDeviceType
---@param keysHeldToOpen string[]?
---@param test fun(scene: BugReportScene)
local function withBugReport(deviceType, keysHeldToOpen, test)
  local lastDeviceType = inputManager.lastDeviceType
  inputManager.lastDeviceType = deviceType
  local scene = BugReportScene({reportedScene = MAIN_MENU, keysHeldToOpen = keysHeldToOpen})
  SceneRecorder.runOnStack(scene, function()
    test(scene)
  end)
  scene.descriptionField:stopEditing()
  inputManager.lastDeviceType = lastDeviceType
end

local function theDescriptionIsTypedIntoFromTheStart()
  for _, deviceType in ipairs({"keyboard", "controller", "touch"}) do
    withBugReport(deviceType, nil, function(scene)
      SceneRecorder.settle()
      SceneRecorder.settle()
      assert(scene.descriptionField.isEditing, "A report opened with a " .. deviceType .. " should take typing right away")
    end)
  end
end

local function theDescriptionStaysAsLeftAfterTyping()
  withBugReport("keyboard", nil, function(scene)
    SceneRecorder.settle()
    scene.descriptionField:stopEditing()
    SceneRecorder.settle()
    assert(not scene.descriptionField.isEditing, "Typing should not start again by itself once it ended")
  end)
end

-- a held letter or space goes on typing itself
local function typingWaitsForTheKeysThatOpenedTheReport()
  local isPressed = inputManager.allKeys.isPressed
  isPressed.space = 1
  withBugReport("keyboard", {"w", "space"}, function(scene)
    SceneRecorder.settle()
    assert(not scene.descriptionField.isEditing, "Typing should wait while Start is held")
    isPressed.space = nil
    SceneRecorder.settle()
    assert(scene.descriptionField.isEditing, "Typing should start once the keys are let go")
  end)
end

theDescriptionIsTypedIntoFromTheStart()
theDescriptionStaysAsLeftAfterTyping()
typingWaitsForTheKeysThatOpenedTheReport()
