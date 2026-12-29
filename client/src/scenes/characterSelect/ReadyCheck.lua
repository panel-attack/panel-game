local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")

local DRAW_STATES = {"default", "ready"}
local SIZE = 24

-- The check after or over the word ready, which draws itself when the player gets ready.
---@class ReadyCheck : UiElement
---@field isReady boolean
---@overload fun(options: UiElementOptions): ReadyCheck
local ReadyCheck = class(
---@param self ReadyCheck
function(self)
  self.isReady = false
  self:setLayoutRule("sizing", Layout.fixedSize(SIZE, SIZE))
end, ui.UiElement)
ReadyCheck.TYPE = "ReadyCheck"
ReadyCheck.uiStyle = "ReadyCheck"
ReadyCheck.SIZE = SIZE
ReadyCheck.GAP_AFTER_TEXT = 6

---@return string[]
function ReadyCheck:getAllDrawStates()
  return DRAW_STATES
end

---@return string
function ReadyCheck:getCurrentDrawState()
  return self.isReady and "ready" or "default"
end

return ReadyCheck
