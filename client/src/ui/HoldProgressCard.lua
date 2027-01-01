local class = require("common.lib.class")
local HoldBar = require("client.src.ui.HoldBar")
local Notification = require("client.src.ui.Notification")
local Layout = require("client.src.ui.Layout")

local TOP_MARGIN = 56
local BAR_GAP = 8

-- A notification's card at the top center of the screen with a bar that fills while a player holds the buttons of a shortcut.
-- Whoever times the hold adds it, sets its progress and detaches it.
---@class HoldProgressCard : Notification
---@field holdBar HoldBar
---@overload fun(options: NotificationOptions): HoldProgressCard
local HoldProgressCard = class(
  ---@param self HoldProgressCard
  ---@param options NotificationOptions
  function(self, options)
    self:setLayoutRule("floating", Layout.floatAt("centerTop", 0, TOP_MARGIN))
    self:setLayoutRule("layoutDirection", "topToBottom")
    self:setLayoutRule("childGap", BAR_GAP)
    self.holdBar = HoldBar({})
    self:addChild(self.holdBar)
  end,
  Notification
)

return HoldProgressCard
