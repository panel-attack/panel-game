local PATH = (...):gsub('%.[^%.]+$', '')
local BackingPanel = require(PATH .. ".BackingPanel")
local Layout = require(PATH .. ".Layout")
local MenuCardTile = require(PATH .. ".MenuCardTile")
local class = require("common.lib.class")
local LevelPresets = require("common.data.LevelPresets")

local WIDTH = 100

---@class DifficultyPanelOptions : UiElementOptions
---@field difficulty integer

-- The name of a classic difficulty, a tile of the menu's cards on the plate the menu puts under text over a picture
---@class DifficultyPanel : BackingPanel
---@field tile MenuCardTile
---@overload fun(options: DifficultyPanelOptions): DifficultyPanel
local DifficultyPanel = class(
---@param self DifficultyPanel
---@param options DifficultyPanelOptions
function(self, options)
  self:setHorizontalSizing(Layout.fixed(WIDTH))
  local name = loc(LevelPresets.CLASSIC_DIFFICULTY_NAME_KEYS[options.difficulty])
  self.tile = MenuCardTile({caption = "difficulty", value = name, centersText = true})
  self.tile:setLayoutRule("padding", MenuCardTile.NARROW_PADDING)
  self:addChild(self.tile)
end, BackingPanel)

DifficultyPanel.TYPE = "DifficultyPanel"

return DifficultyPanel
