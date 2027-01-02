local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local HoldBar = require(PATH .. ".HoldBar")
local Label = require(PATH .. ".Label")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local PADDING = {left = 18, right = 18, top = 6, bottom = 6}
local RESULT_FONT_SIZE = 20
local MAX_TEXT_WIDTH = 800

---@class MatchResultBoxOptions : UiElementOptions
---@field result string? as the players read it, nil for none
---@field getRoomStatus (fun(): string)? what the room waits for before its next match, translated; nil in a room that isn't open
---@field getHoldProgress (fun(): number)? how far the hold that continues is, from 0 to 1; nil if a press continues

-- How a match ended and what its room waits for, over how to continue from there.
---@class MatchResultBox : UiElement
---@field getRoomStatus (fun(): string)?
---@field roomStatusLabel Label? nil without a status
---@field getHoldProgress (fun(): number)?
---@field holdBar HoldBar? nil if a press continues
---@overload fun(options: MatchResultBoxOptions): MatchResultBox
local MatchResultBox = class(
---@param self MatchResultBox
---@param options MatchResultBoxOptions
function(self, options)
  self.getRoomStatus = options.getRoomStatus
  self.getHoldProgress = options.getHoldProgress
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER_HORIZONTALLY)
  self:setLayoutRule("padding", PADDING)
  if options.result then
    self:addChild(Label({
      text = options.result,
      translate = false,
      fontSize = RESULT_FONT_SIZE,
      wrapWidth = MAX_TEXT_WIDTH,
      textAlign = "center"
    }, Theme.FONT_NAMES.HEADING, Theme.TEXT_COLOR_NAMES.NORMAL))
  end
  local getRoomStatus = options.getRoomStatus
  if getRoomStatus then
    self.roomStatusLabel = Label.createBody({text = getRoomStatus(), translate = false})
    self:addChild(self.roomStatusLabel)
  end
  if self.getHoldProgress then
    self:addChild(Label.createBody({text = "hold_continue_button"}))
    self.holdBar = HoldBar({})
    self:addChild(self.holdBar)
  else
    self:addChild(Label.createBody({text = "continue_button"}))
  end
end, UiElement)

MatchResultBox.TYPE = "MatchResultBox"
MatchResultBox.uiStyle = "BackingPanel"

-- Shows what the room waits for now and how far the hold is
function MatchResultBox:updateSelf()
  local roomStatusLabel, getRoomStatus = self.roomStatusLabel, self.getRoomStatus
  if roomStatusLabel and getRoomStatus then
    roomStatusLabel:setText(getRoomStatus(), nil, false)
  end
  local holdBar, getHoldProgress = self.holdBar, self.getHoldProgress
  if holdBar and getHoldProgress then
    holdBar:setProgress(getHoldProgress())
  end
end

return MatchResultBox
