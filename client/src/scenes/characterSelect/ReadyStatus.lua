local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local LayoutSolver = require("client.src.ui.LayoutSolver")
local Theme = require("client.src.mods.Theme")
local ReadyCheck = require("client.src.scenes.characterSelect.ReadyCheck")

local FONT_SIZE = 20
local CHECK_ROOM = ReadyCheck.GAP_AFTER_TEXT + ReadyCheck.SIZE

---@param text string already translated
---@param fontSize integer
---@return Label
local function createLabel(text, fontSize)
  return ui.Label({text = text, translate = false, fontSize = fontSize}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.DIMMED)
end

-- Returns the largest font size either text fits the width in, and the width of the longer one in it
---@param mostWidth number
---@return integer fontSize
---@return number width
local function fitTexts(mostWidth)
  local notReady, ready = loc("ss_not_ready"), loc("ready")
  local label = createLabel("", FONT_SIZE)
  local _, notReadySize = label:fitFont(notReady, mostWidth)
  local _, readySize = label:fitFont(ready, mostWidth - CHECK_ROOM)
  local fontSize = math.min(notReadySize, readySize)
  local notReadyWidth = createLabel(notReady, fontSize):measureContentWidth()
  local readyWidth = createLabel(ready, fontSize):measureContentWidth() + CHECK_ROOM
  return fontSize, LayoutSolver.toEvenPointsUp(math.max(notReadyWidth, readyWidth))
end

---@class ReadyStatusOptions : UiElementOptions
---@field player Player
---@field mostWidth number the width its texts are made small enough for

-- Whether another player is ready, always as large as the larger of its two texts, so nothing beside it moves when they get ready.
---@class ReadyStatus : UiElement
---@field player Player
---@field label Label
---@field check ReadyCheck
---@overload fun(options: ReadyStatusOptions): ReadyStatus
local ReadyStatus = class(
---@param self ReadyStatus
---@param options ReadyStatusOptions
function(self, options)
  self.player = options.player
  local fontSize, width = fitTexts(options.mostWidth)
  self.label = createLabel("", fontSize)
  self.check = ReadyCheck({layoutRules = {floating = Layout.OUT_OF_FLOW}})
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(width), vertical = Layout.fit(ReadyCheck.SIZE)})
  self:setLayoutRule("childGap", ReadyCheck.GAP_AFTER_TEXT)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:addChild(self.label)
  self:addChild(self.check)
  self:showReady()
  self.player:connectSignal("wantsReadyChanged", self, self.showReady)
end, ui.UiElement)
ReadyStatus.TYPE = "ReadyStatus"

function ReadyStatus:showReady()
  local isReady = self.player.settings.wantsReady == true
  self.check.isReady = isReady
  if isReady then
    self.label:setText(loc("ready"), nil, false)
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.ACCENT)
  else
    self.label:setText(loc("ss_not_ready"), nil, false)
    self.label:setTextColorName(Theme.TEXT_COLOR_NAMES.DIMMED)
  end
  self.check:setHiddenAndFloating(not isReady)
end

return ReadyStatus
