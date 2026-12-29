local BugReportReviewScene = require("client.src.scenes.BugReportReviewScene")
local BugReport = require("client.src.BugReport")
local UIKeyPress = require("client.src.input.UIKeyPress")
local Layout = require("client.src.ui.Layout")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")

-- Runs the test with a review of a long report with a screenshot on a screen of the size
---@param width integer
---@param height integer
---@param test fun(scene: BugReportReviewScene)
local function reviewOnAScreenOf(width, height, test)
  local collect = BugReport.collect
  BugReport.collect = function()
    return {description = ("the board jumped "):rep(2000)}
  end
  local pixels = love.image.newImageData(1280, 720)
  local scene = BugReportReviewScene({draft = {description = "", screenshotPng = pixels:encode("png"),
                                               screenshotImage = love.graphics.newImage(pixels)}, onSentAndLeft = function() end})
  SceneRecorder.runOnStack(scene, function()
    test(scene)
  end, width, height)
  BugReport.collect = collect
end

---@param element UiElement
---@param width integer
---@param height integer
local function assertInsideTheScreen(element, width, height)
  local x, y = element:getScreenPos()
  local right, bottom = x + element.layoutRect.width, y + element.layoutRect.height
  assert(x >= 0 and y >= 0 and right <= width and bottom <= height,
         ("%s should be inside %dx%d, not from %d,%d to %d,%d"):format(element.TYPE or "element", width, height, x, y, right, bottom))
end

local function theAnswersAreSideBySideWithSendSelectedOnEveryScreen()
  for _, size in ipairs({{1280, 720}, {720, 1280}, {390, 844}, {844, 390}}) do
    local width, height = size[1], size[2]
    reviewOnAScreenOf(width, height, function(scene)
      local remove, send = assert(scene.removeScreenshotButton), scene.sendButton
      local removeX, removeY = remove:getScreenPos()
      local sendX, sendY = send:getScreenPos()
      assert(removeY == sendY and removeX + remove.layoutRect.width <= sendX, "Removing the screenshot should be left of sending")
      assert(scene.answers:getControl() == send, "Sending should be selected")
      for _, element in ipairs({remove, send, scene.screenshotContainer, scene.status, scene.reportText}) do
        assertInsideTheScreen(element, width, height)
      end
      assert(scene.reportText.layoutRect.height >= 100, ("The report should have room at %dx%d, not %d"):format(width, height,
             scene.reportText.layoutRect.height))
    end)
  end
end

local function theReportIsUnderTheScreenshotInPortraitAndBesideItOtherwise()
  reviewOnAScreenOf(720, 1280, function(scene)
    local _, sideY = scene.side:getScreenPos()
    local _, reportY = scene.reportText:getScreenPos()
    assert(reportY >= sideY + scene.side.layoutRect.height, "In portrait the report should be under the screenshot")

    GAME:setCanvasSize(1280, 720)
    GAME.navigationStack.parent:setLayoutRule("sizing", Layout.fixedSize(1280, 720))
    SceneRecorder.settle()
    local sideX = scene.side:getScreenPos()
    local reportX = scene.reportText:getScreenPos()
    assert(reportX >= sideX + scene.side.layoutRect.width, "Turned to landscape, the report should be beside the screenshot")
  end)
end

local function upAndDownScrollAndLeftAndRightMoveBetweenTheAnswers()
  reviewOnAScreenOf(1280, 720, function(scene)
    TestInput.dispatchToScene(scene, UIKeyPress.LEFT)
    assert(scene.answers:getControl() == scene.removeScreenshotButton, "Left should select removing the screenshot")
    local _, labelY = scene.reportLabel:getScreenPos()
    TestInput.dispatchToScene(scene, UIKeyPress.DOWN)
    SceneRecorder.settle()
    local _, scrolledY = scene.reportLabel:getScreenPos()
    assert(scrolledY < labelY, "Down should scroll the report")
    assert(scene.answers:getControl() == scene.removeScreenshotButton, "Down should leave the selection where it is")
  end)
end

local function removingTheScreenshotFadesItsAnswerAndSelectsSending()
  reviewOnAScreenOf(1280, 720, function(scene)
    TestInput.dispatchToScene(scene, UIKeyPress.LEFT)
    TestInput.dispatchToScene(scene, UIKeyPress.SELECT)
    assert(scene.draft.screenshotPng == nil, "The screenshot should be left out")
    assert(assert(scene.removeScreenshotButton).isSetBack, "Removing it again should be faded")
    assert(scene.answers:getControl() == scene.sendButton, "Sending should be selected")
    assert(scene.upload == nil, "Nothing should be sent yet")
  end)
end

theAnswersAreSideBySideWithSendSelectedOnEveryScreen()
theReportIsUnderTheScreenshotInPortraitAndBesideItOtherwise()
upAndDownScrollAndLeftAndRightMoveBetweenTheAnswers()
removingTheScreenshotFadesItsAnswerAndSelectsSending()
