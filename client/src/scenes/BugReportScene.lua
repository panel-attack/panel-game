local Scene = require("client.src.scenes.Scene")
local BugReportReviewScene = require("client.src.scenes.BugReportReviewScene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")
local BugReport = require("client.src.BugReport")
local inputManager = require("client.src.inputManager")

local COLUMN_WIDTH = 760
local TYPING_HINT_ACTIONS = {"typingDone"}

---@class BugReportSceneParams
---@field reportedScene Scene the scene the player was in, whose name and match the report holds
---@field frame love.graphics.Texture? the frame its screenshot shows, the last one drawn when nil
---@field keysHeldToOpen string[]? the keys of the hold that opened it, none when nil

-- What a bug report is about, filled in by BugReportScene and shown and sent by BugReportReviewScene
---@class BugReportDraft
---@field description string what the player wrote
---@field reportedScene Scene?
---@field screenshotPng love.FileData? the screen when the report was opened, nil when there is none or the player removed it
---@field screenshotImage love.Texture? the screenshot as the review shows it

-- Where a player describes a bug, before BugReportReviewScene shows them everything the report sends and sends it.
---@class BugReportScene : Scene
---@field draft BugReportDraft
---@field descriptionField InputField typed into from the start
---@field keysHeldToOpen string[]? the keys typing waits for to be let go, as a held letter goes on typing; nil once typing started
---@field isDoneTyping boolean whether return or escape was pressed in the field since the last update
---@overload fun(sceneParams: BugReportSceneParams): BugReportScene
local BugReportScene = class(
---@param self BugReportScene
---@param sceneParams BugReportSceneParams
function(self, sceneParams)
  self.music = "inherit"
  self:setMenuBackground()
  self.isDoneTyping = false
  self.keysHeldToOpen = sceneParams.keysHeldToOpen or {}
  self.draft = {description = "", reportedScene = sceneParams.reportedScene}
  if not sceneParams.reportedScene.showsSecrets then
    self:takeScreenshot(sceneParams.frame or GAME.globalCanvas)
  end
  self:load()
end, Scene)

BugReportScene.name = "BugReportScene"

---@param frame love.graphics.Texture
function BugReportScene:takeScreenshot(frame)
  local png, pixels = BugReport.takeScreenshot(function(scale)
    return BugReport.readFrame(frame, scale)
  end)
  if png and pixels then
    self.draft.screenshotPng = png
    self.draft.screenshotImage = love.graphics.newImage(pixels)
  end
end

function BugReportScene:load()
  -- the press of the key that ends typing still reaches the menu in the same update, so typing ends after it
  local function finishTyping()
    self.isDoneTyping = true
  end
  self.descriptionField = ui.InputField({
    filter = ui.InputField.Filter.NONE,
    charLimit = BugReport.DESCRIPTION_MAXIMUM_LENGTH,
    wrapsText = true,
    onConfirm = finishTyping,
    onCancel = finishTyping,
  })

  local card = ui.MenuCard.createForText()
  card:addChild(ui.MenuCard.createParagraph({text = "bug_report_prompt"}))
  self.page = ui.MenuPage({card = card, mostWidth = COLUMN_WIDTH, rows = {
    {title = "bug_report_describe", createItem = function(options)
      ---@cast options FieldMenuItemOptions
      options.field = self.descriptionField
      options.typingHintActions = TYPING_HINT_ACTIONS
      return ui.FieldMenuItem(options)
    end},
    {title = "bug_report_review", opens = function()
      self.draft.description = self.descriptionField.value
      return BugReportReviewScene({draft = self.draft, onSentAndLeft = function()
        self.navigationStack:popFrom(self)
      end})
    end},
  }, onBack = function()
    self.navigationStack:pop()
  end})
  self:showPage()
  self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
end

---@return string
function BugReportScene:getTitle()
  return loc("op_report_bug")
end

-- Starts typing into the description once the keys that opened the report are let go
function BugReportScene:startTypingWhenKeysAreUp()
  for _, key in ipairs(self.keysHeldToOpen) do
    if inputManager.allKeys.isPressed[key] then
      return
    end
  end
  self.keysHeldToOpen = nil
  self.descriptionField:startEditing()
end

---@param dt number
function BugReportScene:updateSelf(dt)
  if self.keysHeldToOpen then
    self:startTypingWhenKeysAreUp()
  end
  if self.isDoneTyping then
    self.isDoneTyping = false
    self.descriptionField:stopEditing()
  end
end

function BugReportScene:onLeave()
  self.descriptionField:stopEditing()
end

return BugReportScene
