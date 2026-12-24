local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local ScreenBar = require(PATH .. ".ScreenBar")
local TopBar = require(PATH .. ".TopBar")
local Layout = require(PATH .. ".Layout")
local HintBar = require(PATH .. ".HintBar")
local class = require("common.lib.class")

local COLUMN_MOST_WIDTH = 436
local EDGE_ROOM = 12
local COLUMN_GAP = 12
local ROW_GAP = 8
local ROOM_BELOW_ROWS = 16

local TOP_ROOM = 14
local BAR_ROOM_BELOW = 16
local HEAD_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = TOP_ROOM, bottom = 0}
local BAR_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = TOP_ROOM, bottom = BAR_ROOM_BELOW}
local BODY_AREA_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = COLUMN_GAP, bottom = ROOM_BELOW_ROWS}
local UNDER_BAR_PADDING = {left = EDGE_ROOM, right = EDGE_ROOM, top = 0, bottom = 0}
local HEAD_SIZING = {horizontal = Layout.GROW}
local GROWING_SIZING = {horizontal = Layout.GROW, vertical = Layout.GROW}
local PAGE_PADDING = {left = 0, right = 0, top = 0, bottom = HintBar.HEIGHT}
local TOP_BAR_SIZING = {horizontal = Layout.GROW, vertical = Layout.fixed(46)}

---@class MenuPageOptions : UiElementOptions
---@field content UiElement what the page shows under the top bar, as wide as the column, such as a menu's rows
---@field header UiElement? shown 8 under the top bar, the two on a bar across the screen that stays put while the content passes
--- under it, such as the controls screen's configurations; with a header the content takes all the room from the bar's bottom
--- edge to the page's bottom
---@field mostWidth number? the widest the column is, for content that needs more room than a menu's rows:
--- MenuPage.COLUMN_MOST_WIDTH when nil
---@field onBack fun()? what the top bar's back arrow and a back do

-- The page a scene shows: a top bar over a column of the scene's content, above the room for the navigation stack's hint bar.
---@class MenuPage : UiElement
---@field head UiElement the top bar and the header, on a bar across the screen when there is a header
---@field topBar TopBar
---@field header UiElement?
---@field bodyArea UiElement the room under the head, holding the content
---@field content UiElement
---@field onBack fun()?
---@field onHintsChanged fun()? called when what the page offers may have changed, so the hint bar names it again
---@overload fun(options: MenuPageOptions): MenuPage
local MenuPage = class(
---@param self MenuPage
---@param options MenuPageOptions
function(self, options)
  self.onBack = options.onBack
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("sizing", GROWING_SIZING)
  self:setLayoutRule("padding", PAGE_PADDING)
  local columnWidth = Layout.grow(nil, options.mostWidth or COLUMN_MOST_WIDTH)
  self.header = options.header
  self.content = options.content
  self:addChild(self:createHead(columnWidth))
  self:addChild(self:createBodyArea(columnWidth))
end, UIElement)

MenuPage.TYPE = "MenuPage"
MenuPage.COLUMN_MOST_WIDTH = COLUMN_MOST_WIDTH
MenuPage.EDGE_ROOM = EDGE_ROOM
MenuPage.COLUMN_GAP = COLUMN_GAP
MenuPage.ROW_GAP = ROW_GAP
MenuPage.ROOM_BELOW_ROWS = ROOM_BELOW_ROWS

-- Returns the head: the top bar over the header in a column as wide as the page's, on a bar across the screen when there is a
-- header
---@param columnWidth LayoutSizing
---@return UiElement
function MenuPage:createHead(columnWidth)
  local Head = UIElement
  local headPadding = HEAD_PADDING
  if self.header then
    Head = ScreenBar
    headPadding = BAR_PADDING
  end
  self.head = Head({layoutRules = {sizing = HEAD_SIZING, padding = headPadding,
                                   childAlignment = Layout.CENTER_HORIZONTALLY}})
  local column = UIElement({layoutRules = {layoutDirection = "topToBottom", sizing = {horizontal = columnWidth},
                                           childGap = ROW_GAP}})
  self.topBar = TopBar({layoutRules = {sizing = TOP_BAR_SIZING}, onBack = function()
    local onBack = self.onBack
    if onBack then
      onBack()
    end
  end})
  column:addChild(self.topBar)
  if self.header then
    column:addChild(self.header)
  end
  self.head:addChild(column)
  return self.head
end

-- Returns the room under the head, with a column as wide as the page's in its middle holding the content
---@param columnWidth LayoutSizing
---@return UiElement
function MenuPage:createBodyArea(columnWidth)
  local bodyPadding = BODY_AREA_PADDING
  if self.header then
    bodyPadding = UNDER_BAR_PADDING
  end
  self.bodyArea = UIElement({layoutRules = {sizing = GROWING_SIZING, padding = bodyPadding,
                                            childAlignment = Layout.CENTER_HORIZONTALLY}})
  local column = UIElement({layoutRules = {layoutDirection = "topToBottom",
                                           sizing = {horizontal = columnWidth, vertical = Layout.GROW}}})
  column:addChild(self.content)
  self.bodyArea:addChild(column)
  return self.bodyArea
end

-- Takes touches and presses on everything under the top bar, or stops them there while leaving the back arrow and back working,
-- as for a page waiting on something the player may give up on
---@param isEnabled boolean
function MenuPage:setBodyEnabled(isEnabled)
  self.bodyArea:setEnabled(isEnabled)
end

-- Tells that what the player can do on the page may have changed, so the hint bar names it again
function MenuPage:tellHintsChanged()
  local onHintsChanged = self.onHintsChanged
  if onHintsChanged then
    onHintsChanged()
  end
end

-- Shows on the top bar the page's heading under the crumb naming the menus above it, all already translated
---@param crumbNames string[] at most two names of the menus above, outermost first
---@param heading string? the game's name when nil
---@param showsBackArrow boolean whether a back leaves the page, so the back arrow shows
function MenuPage:showPath(crumbNames, heading, showsBackArrow)
  self.topBar:setPath(crumbNames, heading, showsBackArrow)
  self:tellHintsChanged()
end

-- Returns what the player can do on the page, for the hints naming the buttons: go back where the top bar shows a back arrow,
-- and what the content offers
---@return HintAction[]
function MenuPage:getHintActions()
  local actions = {}
  if self.topBar.showsBackArrow then
    actions[1] = "back"
  end
  return self.content:getHintActionsWith(actions)
end

-- Does what the back arrow does, with the cancel sound, as a back on the scene showing the page does
function MenuPage:goBack()
  local onBack = self.onBack
  if onBack then
    self:playCancelSfx()
    onBack()
  end
end

-- An input source on the page is on its content
---@param inputSource InputSource
function MenuPage:onFocus(inputSource)
  self:focusChild(self.content, inputSource)
end

return MenuPage
