local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local LayoutSolver = require("client.src.ui.LayoutSolver")
local Theme = require("client.src.mods.Theme")
local ReadyCheck = require("client.src.scenes.characterSelect.ReadyCheck")

local FONT_SIZE = 13

---@class ReadyMarkOptions : UiElementOptions
---@field player Player

-- A check over a small Ready while another player is ready, and nothing until then. Its room stays the same, so nothing beside it
-- moves when they get ready.
---@class ReadyMark : UiElement
---@field player Player
---@field label Label
---@field check ReadyCheck
---@overload fun(options: ReadyMarkOptions): ReadyMark
local ReadyMark = class(
---@param self ReadyMark
---@param options ReadyMarkOptions
function(self, options)
  self.player = options.player
  self.check = ReadyCheck({})
  self.label = ui.Label({text = loc("ready"), translate = false, fontSize = FONT_SIZE},
                        Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.ACCENT)
  local width = LayoutSolver.toEvenPointsUp(math.max(ReadyCheck.SIZE, (self.label:measureContentWidth())))
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(width), vertical = Layout.FIT})
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:addChild(self.check)
  self:addChild(self.label)
  self:showReady()
  self.player:connectSignal("wantsReadyChanged", self, self.showReady)
end, ui.UiElement)
ReadyMark.TYPE = "ReadyMark"

function ReadyMark:showReady()
  local isReady = self.player.settings.wantsReady == true
  self.check.isReady = isReady
  self.check:setVisibility(isReady)
  self.label:setVisibility(isReady)
end

return ReadyMark
