local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local class = require("common.lib.class")
local UIKeyPress = require("client.src.input.UIKeyPress")

local INFO_PADDING = {left = 22, right = 22, top = 18, bottom = 18}
local ENTRY_GAP = 10
local NAME_FONT_SIZE = 13
local VALUE_FONT_SIZE = 17
local PANEL_SIZING = {horizontal = Layout.GROW}
local SCROLLER_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local ENTRY_SIZING = {horizontal = Layout.grow(0)}
local WRAPPING_VALUE_MOST_WIDTH = ui.MenuPage.COLUMN_MOST_WIDTH - INFO_PADDING.left - INFO_PADDING.right

-- Returns an entry of the panel: the name of what it shows over the value, which wraps after the characters the entry breaks
-- after, or else shrinks to fit the panel
---@param entry SystemInfoEntry
---@return UiElement
local function createEntry(entry)
  local element = ui.UiElement({layoutRules = {layoutDirection = "topToBottom", sizing = ENTRY_SIZING}})
  element:addChild(ui.Label({text = entry.name, translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = NAME_FONT_SIZE,
                             textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE}))
  if entry.breaksAfter then
    element:addChild(ui.Label.createBody({text = entry.value, translate = false, fontSize = VALUE_FONT_SIZE,
                                          wrapWidth = WRAPPING_VALUE_MOST_WIDTH, breaksAfter = entry.breaksAfter}))
  else
    element:addChild(ui.Label.createBody({text = entry.value, translate = false, fontSize = VALUE_FONT_SIZE, shrinksToFit = true}))
  end
  return element
end

---@class SystemInfoSceneOptions
---@field entries SystemInfoEntry[] what the panel shows, top to bottom

-- The system's information on a dark panel in a menu page's column, each value under the name of what it is, below a top bar
-- naming it in Settings > About with a back arrow
---@class SystemInfoScene : Scene
---@field page MenuPage
---@field infoPanel BackingPanel
---@field infoScroller ScrollContainer scrolls the panel where it is taller than the room under the top bar
---@field entries UiElement[] the panel's entries, each a label of the name over a label of the value
---@overload fun(options: SystemInfoSceneOptions): SystemInfoScene
local SystemInfoScene = class(
---@param self SystemInfoScene
---@param options SystemInfoSceneOptions
function(self, options)
  self.music = {"main"}
  self:setMenuBackground()
  self.infoPanel = ui.BackingPanel({layoutRules = {layoutDirection = "topToBottom", sizing = PANEL_SIZING, padding = INFO_PADDING,
                                                   childGap = ENTRY_GAP}})
  self.entries = {}
  for i, entry in ipairs(options.entries) do
    self.entries[i] = createEntry(entry)
    self.infoPanel:addChild(self.entries[i])
  end
  self.infoScroller = ui.ScrollContainer({layoutRules = {sizing = SCROLLER_SIZING}})
  self.infoScroller:addChild(self.infoPanel)
  self.page = ui.MenuPage({content = self.infoScroller, onBack = function()
    self.navigationStack:pop()
  end})
  self:showPage()
end, Scene)

SystemInfoScene.name = "SystemInfoScene"

---@return string
function SystemInfoScene:getTitle()
  return loc("menu_system_info")
end

-- A back leaves for Settings
---@param inputSource InputSource
---@param dt number
---@return boolean
function SystemInfoScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    self:pop()
    return true
  end
  return false
end

return SystemInfoScene
