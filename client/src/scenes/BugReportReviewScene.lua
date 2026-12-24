local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local consts = require("common.engine.consts")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local BugReport = require("client.src.BugReport")
local BugReportUpload = require("client.src.network.BugReportUpload")

local COLUMN_WIDTH = 1100
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local COLUMN_RULES = {sizing = GROWING_SIZING, layoutDirection = "topToBottom", childGap = 24}
local CARD_CONTENT_GAP = 22
local SIDE_GAP = 12
local SIDE_SIZING = {horizontal = Layout.grow(0, 352), vertical = Layout.GROW}
local SCREENSHOT_SIZING = {horizontal = Layout.GROW, vertical = Layout.grow(0, 198)}
local PORTRAIT_SIDE_SIZING = {horizontal = Layout.GROW, vertical = Layout.FIT}
local PORTRAIT_SCREENSHOT_SIZING = {horizontal = Layout.GROW, vertical = Layout.grow(180, 180)}
local REPORT_SIZING = {horizontal = Layout.grow(0), vertical = Layout.grow(0)}
local REPORT_FONT_SIZE = 14
local SERVER_PORT = 49569

---@class BugReportReviewSceneParams
---@field draft BugReportDraft
---@field onSentAndLeft fun() called in place of going back once the server has the report

-- Where a player reads everything a bug report sends, can leave its screenshot out, and sends it to the server.
---@class BugReportReviewScene : Scene
---@field draft BugReportDraft
---@field onSentAndLeft fun()
---@field report table what the report sends
---@field cardContent UiElement the side and the report, beside each other or in portrait under each other
---@field side UiElement the screenshot, the hint and the status
---@field isPortrait boolean? whether the card is laid out for a screen higher than wide
---@field answers ButtonRowMenuItem
---@field sendButton ButtonMenuItem
---@field removeScreenshotButton ButtonMenuItem? nil for a report opened without a screenshot
---@field reportLabel Label the report as readable JSON
---@field reportText ScrollText
---@field screenshotContainer ImageContainer? the screenshot, detached once removed
---@field status Label how sending the report goes
---@field upload BugReportUpload? the upload of the report, from the player sending it
---@field sendingWasDrawn boolean whether the sending message was on screen before the upload's connecting holds up a frame
---@overload fun(sceneParams: BugReportReviewSceneParams): BugReportReviewScene
local BugReportReviewScene = class(
---@param self BugReportReviewScene
---@param sceneParams BugReportReviewSceneParams
function(self, sceneParams)
  self.music = "inherit"
  self:setMenuBackground()
  self.draft = sceneParams.draft
  self.onSentAndLeft = sceneParams.onSentAndLeft
  self.sendingWasDrawn = false
  self:load()
end, Scene)

BugReportReviewScene.name = "BugReportReviewScene"

function BugReportReviewScene:load()
  local column = ui.UiElement({layoutRules = COLUMN_RULES})
  column:addChild(self:createCard())
  column:addChild(self:createAnswers())
  self:fitCardToScreenShape()
  local page = ui.MenuPage({content = column, mostWidth = COLUMN_WIDTH, onBack = function()
    self:leave()
  end})
  self:collectReport()
  self:showPage(page)
  self.uiRoot:focusChild(self.answers, InputSource.anyPlayer)
end

-- Returns the answers under the card: removing the screenshot when there is one, then sending the report, selected
---@return ButtonRowMenuItem
function BugReportReviewScene:createAnswers()
  local answers = {{title = "bug_report_send", onClick = function()
    self:send()
  end}}
  if self.draft.screenshotPng then
    table.insert(answers, 1, {title = "bug_report_remove_screenshot", onClick = function()
      self:removeScreenshot()
    end})
  end
  self.answers = ui.ButtonRowMenuItem.createForQuestion(answers)
  self.answers:setSelected(true)
  self.sendButton = self.answers.buttons[#answers]
  if self.draft.screenshotPng then
    self.removeScreenshotButton = self.answers.buttons[1]
  end
  return self.answers
end

-- Returns the card with the screenshot, the hint and the status in its side and the report scrolling in the rest
---@return MenuCard
function BugReportReviewScene:createCard()
  local card = ui.MenuCard({})
  card:setLayoutRule("sizing", GROWING_SIZING)
  self.cardContent = ui.UiElement({layoutRules = {sizing = GROWING_SIZING, childGap = CARD_CONTENT_GAP}})
  card:addChild(self.cardContent)

  self.side = ui.UiElement({layoutRules = {layoutDirection = "topToBottom", sizing = SIDE_SIZING, childGap = SIDE_GAP}})
  if self.draft.screenshotPng then
    self.screenshotContainer = ui.ImageContainer({image = self.draft.screenshotImage, drawBorders = true,
                                                  layoutRules = {sizing = SCREENSHOT_SIZING}})
    self.side:addChild(self.screenshotContainer)
  end
  self.side:addChild(ui.MenuCard.createParagraph({text = "bug_report_review_hint", fontSize = 17}))
  self.status = ui.MenuCard.createWarning({text = "", translate = false})
  self.side:addChild(self.status)
  self.cardContent:addChild(self.side)

  self.reportLabel = ui.Label.createBody({text = "", translate = false, fontSize = REPORT_FONT_SIZE, wraps = true,
                                          layoutRules = {sizing = {horizontal = Layout.GROW}}})
  self.reportText = ui.ScrollText({label = self.reportLabel, layoutRules = {sizing = REPORT_SIZING}})
  self.cardContent:addChild(self.reportText)
  return card
end

-- Puts the card's side left of the report, or above it on a screen higher than wide
function BugReportReviewScene:fitCardToScreenShape()
  local width, height = GAME:getCanvasSize()
  local isPortrait = height > width
  if isPortrait == self.isPortrait then
    return
  end
  self.isPortrait = isPortrait
  self.cardContent:setLayoutRule("layoutDirection", isPortrait and "topToBottom" or "leftToRight")
  self.side:setLayoutRule("sizing", isPortrait and PORTRAIT_SIDE_SIZING or SIDE_SIZING)
  local screenshotContainer = self.screenshotContainer
  if screenshotContainer then
    screenshotContainer:setLayoutRule("sizing", isPortrait and PORTRAIT_SCREENSHOT_SIZING or SCREENSHOT_SIZING)
  end
end

---@return string
function BugReportReviewScene:getTitle()
  return loc("bug_report_review")
end

-- Gathers the report from what the player wrote and kept, and shows it as it is sent
function BugReportReviewScene:collectReport()
  self.report = BugReport.collect(self.draft.description, self.draft.reportedScene, self.draft.screenshotPng)
  self.reportLabel:setText(BugReport.toReadableJson(self.report), nil, false)
end

-- Leaves the screenshot out of the report, for a player who doesn't want to send what was on screen
function BugReportReviewScene:removeScreenshot()
  local screenshotContainer = self.screenshotContainer
  if not self.draft.screenshotPng or not screenshotContainer or not self:canSend() then
    return
  end
  self.answers:playValidationSfx()
  self.draft.screenshotPng = nil
  self.draft.screenshotImage = nil
  screenshotContainer:detach()
  self:collectReport()
  self.answers:selectButton(#self.answers.buttons)
  self:showWhatCanBeDone()
end

---@return boolean # whether the report isn't being sent and wasn't stored yet, so it is never stored twice
function BugReportReviewScene:canSend()
  local upload = self.upload
  return upload == nil or upload.state == BugReportUpload.States.FAILED
end

-- Fades the answers that do nothing now and names in the hint bar what the player can do
function BugReportReviewScene:showWhatCanBeDone()
  self.sendButton:setSetBack(not self:canSend())
  local removeScreenshotButton = self.removeScreenshotButton
  if removeScreenshotButton then
    removeScreenshotButton:setSetBack(self.draft.screenshotPng == nil or not self:canSend())
  end
  self:tellHintsChanged()
end

---@return HintAction[]
function BugReportReviewScene:getHintActions()
  local actions = Scene.getHintActions(self)
  if self:canSend() then
    actions[#actions + 1] = "open"
  end
  return actions
end

function BugReportReviewScene:send()
  if not self:canSend() then
    return
  end
  self.answers:playValidationSfx()
  self.upload = BugReportUpload(self.report, consts.SERVER_LOCATION, SERVER_PORT)
  self.sendingWasDrawn = false
  self:showStatus("bug_report_sending")
end

-- Shows how sending goes, and the answers as it leaves them
---@param text string localization key
function BugReportReviewScene:showStatus(text)
  self.status:setText(text, nil, true)
  self:showWhatCanBeDone()
end

-- Goes back, unless the report is still being sent
function BugReportReviewScene:leave()
  local upload = self.upload
  if not upload or upload.state == BugReportUpload.States.FAILED then
    self.navigationStack:pop()
  elseif upload.state == BugReportUpload.States.SENT then
    self.onSentAndLeft()
  end
end

-- A back leaves, and up and down scroll the report, as left and right move between the answers
---@param inputSource InputSource
---@param dt number
---@return boolean
function BugReportReviewScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:playCancelSfx()
    self:leave()
    return true
  end
  return self.reportText:handlePress(inputSource, dt)
end

---@param dt number
function BugReportReviewScene:updateSelf(dt)
  self:fitCardToScreenShape()
  local upload = self.upload
  if not upload or upload:isDone() then
    return
  end
  -- connecting can take seconds, so the frame saying the report is sending is drawn first
  if self.sendingWasDrawn then
    upload:update()
    if upload.state == BugReportUpload.States.SENT then
      self:showStatus("bug_report_sent")
    elseif upload.state == BugReportUpload.States.FAILED then
      self:showStatus(upload.failureReason)
    end
  end
  self.sendingWasDrawn = true
end

return BugReportReviewScene
