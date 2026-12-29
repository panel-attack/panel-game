local class = require("common.lib.class")
local Notification = require("client.src.ui.Notification")
local Layout = require("client.src.ui.Layout")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local TOP_MARGIN = 56
local BAR_HEIGHT = 6
local PADDING_X = 18
local PADDING_Y = 10
local BAR_GAP = 8

-- A notification's card at the top center of the screen with a bar that fills while a player holds the buttons of a shortcut.
-- Whoever times the hold adds it, sets its progress and detaches it.
---@class HoldProgressCard : Notification
---@field progress number how far the hold is, from 0 to 1
---@overload fun(options: NotificationOptions): HoldProgressCard
local HoldProgressCard = class(
  ---@param self HoldProgressCard
  ---@param options NotificationOptions
  function(self, options)
    self.progress = 0
    self:setLayoutRule("floating", Layout.floatAt("centerTop", 0, TOP_MARGIN))
    self:setLayoutRule("padding", {
      left = PADDING_X, right = PADDING_X, top = PADDING_Y, bottom = BAR_GAP + BAR_HEIGHT + PADDING_Y
    })
  end,
  Notification
)

-- Draws the card and the bar under its label
function HoldProgressCard:drawSelf()
  Notification.drawSelf(self)
  local width = self.layoutRect.width - 2 * PADDING_X
  local y = self.layoutRect.height - PADDING_Y - BAR_HEIGHT
  GraphicsUtil.drawRectangle("fill", PADDING_X, y, width, BAR_HEIGHT, 0, 0, 0, 0.5)
  GraphicsUtil.drawRectangle("fill", PADDING_X, y, width * self.progress, BAR_HEIGHT, 1, 1, 1, 1)
end

return HoldProgressCard
