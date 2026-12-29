local PATH = (...):gsub('%.[^%.]+$', '')
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local MenuItemBadge = require(PATH .. ".MenuItemBadge")
local MenuItemCheck = require(PATH .. ".MenuItemCheck")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")

-- How big a row's title, subtitle and icon are
---@class MenuItemTextSizes
---@field title integer the title's font size
---@field subtitle integer the subtitle's font size
---@field icon number the icon's width and height

---@class MenuItemOptions : UiElementOptions
---@field title string? localization key of the row's title, or the text itself when translate is false
---@field replacements string[]? the texts the title's marked parts are replaced with
---@field translate boolean? whether the title and subtitle are localization keys, true when nil
---@field subtitle string? localization key of the line under the title
---@field subtitleColorName ThemeTextColorName? the color of the line under the title, the subtitle color when nil
---@field wrapsSubtitle boolean? whether the line under the title wraps where the row is too narrow for it, rather than shrinking
---@field icon string? name of the picture in the theme's menu/icons folder drawn left of the title
---@field iconImage love.Texture? a picture drawn left of the title in its own colors, in place of an icon tinted with the title,
--- such as Challenge's mark of a beaten difficulty
---@field keepsIconRoom boolean? whether a row without an icon leaves the icon's room empty, lining its title up with rows that
--- have one, such as a Challenge difficulty not started among marked ones
---@field createIconCaption (fun(): IconCaption)? makes a short text over the icon, or in the middle of its empty room, such as a
--- player's rating over the circle of their league's picture
---@field textSizes MenuItemTextSizes? how big the title, subtitle and icon are, MenuItem.TEXT_SIZES when nil
---@field centersTexts boolean? whether the texts are centered in the row with little room at its sides, as for one of a few
--- buttons side by side, rather than at its left; such a row is as wide as its texts unless widened
---@field translateSubtitle boolean? whether the subtitle is a localization key, as translate says when nil
---@field leastWidth number? how wide the row is at least: MenuItem.WIDTH when nil, or none for a row that centers its texts
---@field isSetBack boolean? whether the row is faded because it can't take part in what is happening, such as a mod folder
--- outside the one a mod is being moved within
---@field isOwn boolean? whether the row is the player's own, such as their line of the leaderboard, which shows highlighted
---@field isSelectable boolean? whether the menu's selection can land on the row, true when nil
---@field isOneLine boolean? whether the row is one line among many in a long list, with little room above and below its texts and
--- control so that it fits a touch target's height

-- A short text over a menu row's icon, such as a player's rating, or in the middle of the icon's empty room, which places itself
-- over its parent, the icon or the room
---@class IconCaption : UiElement

-- Lays out a row of a menu and tracks whether the menu's selection is on it, with a subclass and UI style file for each kind of row.
---@class MenuItem : UiElement
---@field TYPE string type identifier for this class
---@field control UiElement? the item's part that its presses go to, nil for a row that takes them itself
---@field onSelectedFunction function? callback function to execute when the item is selected
---@field onHintsChanged fun()? called when what the item offers changes while it stays selected, so the hint bar names it again
---@field isSelected boolean whether the menu's selection is on this item
---@field icon ImageContainer? the picture left of the title, nil for a row without one
---@field iconCaption IconCaption? the text over the icon or its room, nil for a row without one
---@field isIconTinted boolean whether the icon is tinted with the title's color, false for one drawn in its own colors
---@field title Label? the row's title, nil for a row not made with addIconAndTexts
---@field subtitle Label? the line under the title, nil for a row without one
---@field badges MenuItemBadge[] the boxes at the row's right each showing a value, left to right, none for a row without one
---@field check MenuItemCheck? the check at the row's right, nil for a row that isn't checked
---@field marks ImageContainer[] the small pictures at the row's right in their own colors, such as a puzzle's solved mark, left to
--- right, none for a row without one
---@field isWarning boolean whether the row warns that running it can't do what it does yet, which its warning draw states show
---@field isSetBack boolean whether the row is faded because it can't take part in what is happening, see setSetBack
---@field isOwn boolean whether the row is the player's own, which its own draw state highlights
---@field isSelectable boolean whether the menu's selection can land on the row; a touch doesn't press a row it can't
---@overload fun(options: MenuItemOptions): MenuItem
local MenuItem = class(
  function(self, options)
  self.isSelected = false
  self.isWarning = false
  self.badges = {}
  self.marks = {}
  self.isSetBack = options.isSetBack or false
  self.isOwn = options.isOwn == true
  self.isSelectable = options.isSelectable ~= false
end,
UiElement)

MenuItem.TYPE = "MenuItem"
local DRAW_STATES = {"default", "own", "selected", "pressed", "warning", "warningSelected", "warningPressed", "setBack"}

-- how wide a row made with addIconAndTexts is at least, the width of the new menu's list
MenuItem.WIDTH = 470
-- the sizes of the title, subtitle and icon of a row that names none
---@type MenuItemTextSizes
MenuItem.TEXT_SIZES = {title = 20, subtitle = 14, icon = 26}
-- the sizes of the title, subtitle and icon of a main menu row, larger as the main menu has few rows
---@type MenuItemTextSizes
MenuItem.MAIN_MENU_TEXT_SIZES = {title = 24, subtitle = 16, icon = 32}

local ICON_AND_TEXTS_PADDING = 20
-- the room left and right of the texts of a row that centers them
local CENTERED_TEXTS_PADDING = 8
local PADDING_VERTICAL = 8
local ONE_LINE_PADDING_VERTICAL = 4
-- the room between the icon, the texts and the parts after them
local ICON_AND_TEXTS_GAP = 18
-- the room between the title and the subtitle
local TITLE_GAP = 2
local MARK_SIZE = 16

-- Lays the row out as an optional icon, the title and an optional subtitle under it, as high as they are and their padding but
-- never lower than a touch target, and at least as wide as its least width
---@param options MenuItemOptions
function MenuItem:addIconAndTexts(options)
  assert(options.title ~= nil, "A row needs a title")
  local textSizes = options.textSizes or MenuItem.TEXT_SIZES
  local translate = options.translate ~= false
  local translateSubtitle = translate
  if options.translateSubtitle ~= nil then
    translateSubtitle = options.translateSubtitle
  end
  local paddingSide = ICON_AND_TEXTS_PADDING
  if options.centersTexts then
    paddingSide = CENTERED_TEXTS_PADDING
  end
  local paddingVertical = PADDING_VERTICAL
  if options.isOneLine then
    paddingVertical = ONE_LINE_PADDING_VERTICAL
  end
  self:setLayoutRule("padding", {left = paddingSide, right = paddingSide, top = paddingVertical, bottom = paddingVertical})
  self:setLayoutRule("childGap", ICON_AND_TEXTS_GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)
  local leastWidth = options.leastWidth or (options.centersTexts and 0 or MenuItem.WIDTH)
  self:setLayoutRule("sizing", {horizontal = Layout.grow(leastWidth), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})

  self.isIconTinted = options.iconImage == nil
  local createIconCaption = options.createIconCaption
  if options.icon or options.iconImage then
    local iconColor = nil
    if self.isIconTinted then
      iconColor = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.NORMAL)
    end
    local icon = ImageContainer({
      image = options.iconImage or GAME.theme:loadMenuImage("icons/" .. options.icon),
      color = iconColor,
      layoutRules = {sizing = Layout.fixedSize(textSizes.icon, textSizes.icon)}
    })
    self.icon = icon
    self:addChild(icon)
    if createIconCaption then
      self.iconCaption = createIconCaption()
      icon:addChild(self.iconCaption)
    end
  elseif options.keepsIconRoom then
    local iconRoom = UiElement({layoutRules = {sizing = Layout.fixedSize(textSizes.icon, textSizes.icon)}})
    if createIconCaption then
      self.iconCaption = createIconCaption()
      iconRoom:addChild(self.iconCaption)
    end
    self:addChild(iconRoom)
  end
  local texts = UiElement({layoutRules = {
    sizing = {horizontal = Layout.GROW},
    layoutDirection = "topToBottom",
    childGap = TITLE_GAP,
    childAlignment = {x = options.centersTexts and "center" or "left"}
  }})
  self.title = Label({text = options.title, replacements = options.replacements, translate = translate,
                      fontSize = textSizes.title, shrinksToFit = true}, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  texts:addChild(self.title)
  if options.subtitle then
    self.subtitle = Label({text = options.subtitle, translate = translateSubtitle,
                           fontSize = textSizes.subtitle, shrinksToFit = not options.wrapsSubtitle, wraps = options.wrapsSubtitle},
                          Theme.FONT_NAMES.STRONG, options.subtitleColorName or Theme.TEXT_COLOR_NAMES.SUBTITLE)
    texts:addChild(self.subtitle)
  end
  self:addChild(texts)
  self:applySelectionColors()
end

-- Adds a badge showing a value at the row's right, after its texts and the badges added before it, inside the row's padding clear
-- of the gears a selected row draws. A box is as high as the row less its padding; a pill is centered on the row's height like
-- its other parts.
---@param options MenuItemBadgeOptions
function MenuItem:addBadge(options)
  local badge = MenuItemBadge(options)
  self.badges[#self.badges + 1] = badge
  self:addChild(badge)
  self:applySelectionColors()
end

-- Adds a small picture at the row's right, after its texts, badges and the marks added before it, drawn in its own colors, such
-- as a puzzle's solved mark
---@param image love.Texture
function MenuItem:addMark(image)
  local mark = ImageContainer({image = image, layoutRules = {sizing = Layout.fixedSize(MARK_SIZE, MARK_SIZE)}})
  self.marks[#self.marks + 1] = mark
  self:addChild(mark)
end

-- Adds a check at the row's right, after its texts, marking it the picked one of the rows beside it
function MenuItem:addCheck()
  self.check = MenuItemCheck({})
  self:addChild(self.check)
end

-- Adds the control that sets what the row is for after the row's texts, at its right, and gives it the row's presses
---@param control UiElement
function MenuItem:addControl(control)
  self.control = control
  self:addChild(control)
end

-- Runs the activate of the control the row's presses go to, which is what a select on the row does; a row whose tap on it
-- outside its control does the same makes this its activate
---@param inputSource InputSource
---@param secondsHeld number?
function MenuItem:activateControl(inputSource, secondsHeld)
  local control = self:getControl()
  local activate = control and control.activate
  if control and activate then
    activate(control, inputSource, secondsHeld)
  end
end

---@return ThemeTextColorName # the color of the title and icon: the dimmed color while the row is set back, else the selected
--- color while the selection is on it, else the normal color
function MenuItem:getTextColorName()
  if self.isSetBack then
    return Theme.TEXT_COLOR_NAMES.DIMMED
  end
  if self.isSelected then
    return Theme.TEXT_COLOR_NAMES.SELECTED
  end
  return Theme.TEXT_COLOR_NAMES.NORMAL
end

-- Writes the title, and tints an icon that isn't drawn in its own colors, in the row's text color (see getTextColorName), dims
-- the badges' texts with them, and has a control that colors itself for the row's selection do so
function MenuItem:applySelectionColors()
  local title = self.title
  if not title then
    return
  end
  local colorName = self:getTextColorName()
  title:setTextColorName(colorName)
  local icon = self.icon
  if icon and self.isIconTinted then
    icon.color = Theme.getTextColor(colorName)
  end
  for _, badge in ipairs(self.badges) do
    badge:setDimmed(colorName == Theme.TEXT_COLOR_NAMES.DIMMED)
  end
  local control = self.control
  if control and control.applyRowSelectionColors then
    control:applyRowSelectionColors(self.isSelected)
  end
end

---Sets whether the menu's selection is on this item, which its selected draw state and the color of its title and icon show
---@param selected boolean whether the item should be selected
function MenuItem:setSelected(selected)
  self.isSelected = selected
  self:applySelectionColors()
  local onSelectedFunction = self.onSelectedFunction
  if selected and onSelectedFunction then
    onSelectedFunction()
  end
end

-- Writes the text as the row's title
---@param text string localization key of the title, or the title itself when translate is false
---@param translate boolean
function MenuItem:setTitle(text, translate)
  local title = assert(self.title, "The row has no title to write")
  title:setText(text, nil, translate)
end

-- Writes the text on the line under the title of a row made with a subtitle
---@param text string localization key of the subtitle, or the subtitle itself when translate is false
---@param translate boolean
function MenuItem:setSubtitle(text, translate)
  local subtitle = assert(self.subtitle, "The row has no subtitle to write")
  subtitle:setText(text, nil, translate)
end

-- Colors the line under the title of a row made with a subtitle, such as for a warning in it
---@param color number[]
function MenuItem:setSubtitleColor(color)
  local subtitle = assert(self.subtitle, "The row has no subtitle to color")
  subtitle.textColor = color
end

-- Shows the setting the row's control sets as it is now; a row that sets something overrides it (see SettingRows)
function MenuItem:showSetting()
end

-- Sets whether the row warns that running it can't do what it does yet, which its warning draw states show
---@param isWarning boolean
function MenuItem:setWarning(isWarning)
  self.isWarning = isWarning
end

-- Sets whether the row is faded because it can't take part in what is happening, which its set back draw state and its title
-- and icon in the dimmed text color show
---@param isSetBack boolean
function MenuItem:setSetBack(isSetBack)
  self.isSetBack = isSetBack
  self:applySelectionColors()
end

-- Returns the default, selected and pressed states, the warning state of each, and the set back state
---@return string[]
function MenuItem:getAllDrawStates()
  return DRAW_STATES
end

-- Returns the set back state while the row is faded, else the pressed, selected, then own (the player's own row) or default
-- state, the first three the warning ones while the row warns. Only a row with an activate of its own takes touches, so only
-- such a row is ever pressed.
---@return string
function MenuItem:getCurrentDrawState()
  if self.isSetBack then
    return "setBack"
  end
  if self.isWarning then
    if self.isPressed then
      return "warningPressed"
    end
    return self.isSelected and "warningSelected" or "warning"
  end
  if self.isPressed and self.isSelectable then
    return "pressed"
  end
  if self.isSelected then
    return "selected"
  end
  if self.isOwn then
    return "own"
  end
  return "default"
end

-- Returns what the hint bar names in place of the page's actions while the row keeps the presses to itself, nil while it doesn't
---@return HintAction[]?
function MenuItem:getOwnHintActions()
  return nil
end

---@return UiElement? # the item's part that it focuses, nil for a row that takes its presses itself
function MenuItem:getControl()
  return self.control
end

-- Focuses the item's control
---@param inputSource InputSource
function MenuItem:onFocus(inputSource)
  local control = self:getControl()
  if control then
    self:focusChild(control, inputSource)
  end
end

return MenuItem
