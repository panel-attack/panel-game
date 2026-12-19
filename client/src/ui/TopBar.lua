local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local RoundIconButton = require(PATH .. ".RoundIconButton")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

local GAME_NAME = "Panel Attack"
local CRUMB_SEPARATOR = "  ›  "
local CRUMB_END = "  ›"
local CRUMB_FONT_SIZE = 17
local MOST_CRUMB_NAMES = 2
local HEADING_FONT_SIZE = 30
local BAR_GAP = 14
local PATH_GAP = 10
local PATH_HEIGHT = 46
local PATH_PADDING = {left = 20, right = 22, top = 0, bottom = 0}

-- The crumb and the heading on a dark pill drawn from its theme's UI style file, matching the back arrow's circle, so they read
-- over any background.
---@class TopBarPath : UiElement
---@overload fun(options: UiElementOptions): TopBarPath
local TopBarPath = class(
---@param self TopBarPath
---@param options UiElementOptions
function(self, options)
  self:setLayoutRule("sizing", {vertical = Layout.fixed(PATH_HEIGHT)})
  self:setLayoutRule("padding", PATH_PADDING)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:setLayoutRule("childGap", PATH_GAP)
end, UIElement)
TopBarPath.TYPE = "TopBarPath"
TopBarPath.uiStyle = "TopBarPath"

---@class TopBarOptions : UiElementOptions
---@field onBack fun()? what a click or a tap on the back arrow does

-- The bar across the top of a menu: a back arrow where a back leaves it, then up to two menus above it as a crumb ending in its
-- heading, both written smaller when they are too long for the bar.
---@class TopBar : UiElement
---@field showsBackArrow boolean whether the back arrow shows
---@field backButton RoundIconButton
---@field pathRow TopBarPath the row of the crumb and the heading, on its pill
---@field crumb Label the menus above the current one
---@field heading Label the current menu
---@overload fun(options: TopBarOptions): TopBar
local TopBar = class(
---@param self TopBar
---@param options TopBarOptions
function(self, options)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  self:setLayoutRule("childGap", BAR_GAP)
  self.backButton = RoundIconButton({image = GAME.theme:loadMenuImage("icons/back"), onClick = function()
    self:playCancelSfx()
    if options.onBack then
      options.onBack()
    end
  end})
  self.pathRow = TopBarPath({})
  self.crumb = Label({text = "", translate = false, fontName = Theme.FONT_NAMES.STRONG, fontSize = CRUMB_FONT_SIZE,
                      textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE, shrinksToFit = true})
  self.heading = Label({text = GAME_NAME, translate = false, fontName = Theme.FONT_NAMES.HEADING, fontSize = HEADING_FONT_SIZE,
                        textColorName = Theme.TEXT_COLOR_NAMES.NORMAL, shrinksToFit = true})
  self:addChild(self.backButton)
  self.pathRow:addChild(self.crumb)
  self.pathRow:addChild(self.heading)
  self:addChild(self.pathRow)
  self:setPath({}, nil, false)
end, UIElement)

TopBar.TYPE = "TopBar"
TopBar.MOST_CRUMB_NAMES = MOST_CRUMB_NAMES

-- Shows the heading of the current menu under the crumb naming the menus above it, all already translated, the game's name for
-- a menu without a heading
---@param crumbNames string[] at most two names of the menus above, outermost first; none hides the crumb
---@param heading string?
---@param showsBackArrow boolean
function TopBar:setPath(crumbNames, heading, showsBackArrow)
  assert(#crumbNames <= MOST_CRUMB_NAMES, "a crumb names at most " .. MOST_CRUMB_NAMES .. " menus")
  self.showsBackArrow = showsBackArrow
  self.heading:setText(heading or GAME_NAME, nil, false)
  self.crumb:setText(table.concat(crumbNames, CRUMB_SEPARATOR) .. CRUMB_END, nil, false)
  self.crumb:setHiddenAndFloating(#crumbNames == 0)
  self.backButton:setHiddenAndFloating(not showsBackArrow)
end

return TopBar
