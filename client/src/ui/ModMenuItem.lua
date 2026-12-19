local PATH = (...):gsub('%.[^%.]+$', '')
local MenuItem = require(PATH .. ".MenuItem")
local UiElement = require(PATH .. ".UIElement")
local Label = require(PATH .. ".Label")
local ImageContainer = require(PATH .. ".ImageContainer")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")

local PADDING_LEFT = 16
local PADDING_RIGHT = 6
local PADDING_RIGHT_OF_STATUS_TEXT = 18
-- the room between the parts of the row
local GAP = 10
-- how far each level of folders indents the rows inside it
local INDENT_PER_DEPTH = 28
local GRIP_WIDTH = 16
local CHEVRON_WIDTH = 22
local HANDLE_HEIGHT = 30
local ICON_SIZE = 30
local NAME_FONT_SIZE = 18
local NOTE_FONT_SIZE = 15
local STATUS_FONT_SIZE = 15
-- how far a row being moved is drawn from its place, lifted off the list
local LIFT_X = 16
local LIFT_Y = -3

-- Draws the dots of a mod row's grip, from its theme's UI style file.
---@class ModMenuItemGripDots : UiElement
---@field row ModMenuItem the row its grip moves
local ModMenuItemGripDots = class(
---@param self ModMenuItemGripDots
function(self, options)
  self.row = options.row
  self:setLayoutRule("sizing", Layout.fixedSize(GRIP_WIDTH, HANDLE_HEIGHT))
end, UiElement)
ModMenuItemGripDots.TYPE = "ModMenuItemGripDots"
ModMenuItemGripDots.uiStyle = "ModMenuItemGrip"
local GRIP_DRAW_STATES = {"default", "moving"}

---@return string[]
function ModMenuItemGripDots:getAllDrawStates()
  return GRIP_DRAW_STATES
end

-- Returns the moving state while its row is being moved
---@return string
function ModMenuItemGripDots:getCurrentDrawState()
  return self.row:isBeingMoved() and "moving" or "default"
end

-- The grip a touch drags a mod row by: a column as high as the row with its dots drawn in the middle, so a touch anywhere up
-- or down the column takes it.
---@class ModMenuItemGrip : UiElement
---@field row ModMenuItem the row it moves
local ModMenuItemGrip = class(
---@param self ModMenuItemGrip
function(self, options)
  self.row = options.row
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(GRIP_WIDTH), vertical = Layout.GROW})
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:addChild(ModMenuItemGripDots({row = self.row}))
end, UiElement)
ModMenuItemGrip.TYPE = "ModMenuItemGrip"

-- A touch on the grip picks its row up
---@param x number
---@param y number
function ModMenuItemGrip:onTouch(x, y)
  self.row:startDrag(y)
end

-- The row follows the touch up and down
---@param x number
---@param y number
function ModMenuItemGrip:onDrag(x, y)
  self.row:dragTo(y)
end

-- Letting go drops the row where the touch took it
---@param x number
---@param y number
function ModMenuItemGrip:onRelease(x, y)
  self.row:endDrag(y)
end

-- The arrow of a folder row that shows whether the folder is open, from its theme's UI style file: a column as high as the
-- row, so a tap anywhere up or down it opens or closes the folder.
---@class ModMenuItemChevron : UiElement
---@field row ModMenuItem the row whose folder it opens and closes
---@field isExpanded boolean whether the folder's rows are shown
local ModMenuItemChevron = class(
---@param self ModMenuItemChevron
function(self, options)
  self.row = options.row
  self.isExpanded = options.isExpanded
  self:setLayoutRule("sizing", {horizontal = Layout.fixed(CHEVRON_WIDTH), vertical = Layout.GROW})
end, UiElement)
ModMenuItemChevron.TYPE = "ModMenuItemChevron"
ModMenuItemChevron.uiStyle = "ModMenuItemChevron"
local CHEVRON_DRAW_STATES = {"default", "expanded"}

---@return string[]
function ModMenuItemChevron:getAllDrawStates()
  return CHEVRON_DRAW_STATES
end

-- Returns the expanded state while the folder is open, the default state while it is closed
---@return string
function ModMenuItemChevron:getCurrentDrawState()
  return self.isExpanded and "expanded" or "default"
end

-- A tap opens or closes the folder
function ModMenuItemChevron:activate()
  self.row.onToggleExpanded()
end

---@class ModMenuItemOptions : MenuItemOptions
---@field title string the name of the mod or folder, a localization key unless translate is false
---@field note string? the text after the name, such as its folder's mod count, a localization key unless translateNote is false
---@field noteReplacements string[]? the texts the note's marked parts are replaced with
---@field translateNote boolean? whether the note is a localization key, true when nil
---@field depth integer how many folders the row is inside, 0 for the top level
---@field icon love.Texture? the mod's icon, nil for a folder
---@field isExpandable boolean? whether the row has rows inside it it can show and hide
---@field isExpanded boolean? whether the rows inside it are shown
---@field isMovable boolean? whether the row can be moved within its folder, which a grip shows
---@field isMoving boolean? whether the row is picked up to be moved
---@field isDimmed boolean? whether the row's name and icon are dimmed, such as a mod that is off; a row set back is dimmed too
---@field statusPicker PopupPicker? the picker of the statuses the row can have, nil while its status can't change
---@field statusText string? localization key of the status written in place of the picker while it can't change
---@field onToggleExpanded fun()? opens or closes the row's folder, on right, left or a tap on its chevron
---@field onMoveToggled fun() picks the row up to move it, or drops it
---@field onMoveStep fun(offset: integer) moves the row picked up within its folder, -1 for up and 1 for down
---@field onDragEnded fun(offsetY: number) a touch dropped the row it dragged this far down from its place, up when negative

-- A row of the list of mods: a grip it is dragged by, its indent, a folder's chevron, the mod's icon, its name and
-- note, and at its right the picker of its statuses, which a select on the row opens. Right and left open and close a
-- folder's row.
---@class ModMenuItem : MenuItem
---@field title Label the name of the mod or folder
---@field note Label? the text after the name
---@field modIcon ImageContainer? the mod's icon
---@field grip ModMenuItemGrip? the grip a touch drags the row by, nil for a row that can't move
---@field chevron ModMenuItemChevron? the arrow of a row that has rows inside it
---@field statusPicker PopupPicker? the picker of the statuses it can have
---@field statusLabel Label? the status written in place of the picker
---@field isDimmed boolean whether the row is dimmed for itself, such as a mod that is off; see isFaded
---@field isMoving boolean whether the row is picked up to be moved
---@field dragStartY number? where the touch dragging the row by its grip landed, nil while no touch drags it
---@field dragOffsetY number how far the touch dragged the row down from its place, up when negative
---@field onToggleExpanded fun()?
---@field onMoveToggled fun()
---@field onMoveStep fun(offset: integer)
---@field onDragEnded fun(offsetY: number)
---@overload fun(options: ModMenuItemOptions): ModMenuItem
local ModMenuItem = class(
---@param self ModMenuItem
---@param options ModMenuItemOptions
function(self, options)
  self.isDimmed = options.isDimmed or false
  self.isMoving = options.isMoving or false
  self.dragOffsetY = 0
  self.onToggleExpanded = options.onToggleExpanded
  self.onMoveToggled = options.onMoveToggled
  self.onMoveStep = options.onMoveStep
  self.onDragEnded = options.onDragEnded
  self:setLayoutRule("sizing", {horizontal = Layout.grow(MenuItem.WIDTH), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)})
  local paddingRight = PADDING_RIGHT_OF_STATUS_TEXT
  if options.statusPicker then
    paddingRight = PADDING_RIGHT
  end
  self:setLayoutRule("padding", {left = PADDING_LEFT, right = paddingRight, top = 0, bottom = 0})
  self:setLayoutRule("childGap", GAP)
  self:setLayoutRule("childAlignment", Layout.CENTER_VERTICALLY)

  self:addChild(UiElement({layoutRules = {sizing = Layout.fixedSize(options.depth * INDENT_PER_DEPTH, 0)}}))
  if options.isMovable then
    self.grip = ModMenuItemGrip({row = self})
    self:addChild(self.grip)
  else
    self:addChild(UiElement({layoutRules = {sizing = Layout.fixedSize(GRIP_WIDTH, 0)}}))
  end
  if options.isExpandable then
    self.chevron = ModMenuItemChevron({row = self, isExpanded = options.isExpanded})
    self:addChild(self.chevron)
  end
  if options.icon then
    self.modIcon = ImageContainer({image = options.icon, layoutRules = {sizing = Layout.fixedSize(ICON_SIZE, ICON_SIZE)}})
    self:addChild(self.modIcon)
  end
  self:addNameAndNote(options)
  self:addStatus(options)
  self:applySelectionColors()
end, MenuItem)

ModMenuItem.TYPE = "ModMenuItem"
ModMenuItem.uiStyle = "ModMenuItem"

-- Adds the name and the note after it, and the room after them that puts the status at the row's right
---@param options ModMenuItemOptions
function ModMenuItem:addNameAndNote(options)
  self.title = Label({text = options.title, translate = options.translate, fontName = Theme.FONT_NAMES.STRONG,
                      fontSize = NAME_FONT_SIZE, shrinksToFit = true, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
  self:addChild(self.title)
  if options.note then
    self.note = Label({text = options.note, replacements = options.noteReplacements, translate = options.translateNote,
                       fontName = Theme.FONT_NAMES.BODY, fontSize = NOTE_FONT_SIZE, shrinksToFit = true,
                       textColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE})
    self:addChild(self.note)
  end
  self:addChild(UiElement({layoutRules = {sizing = {horizontal = Layout.GROW}}}))
end

-- Adds the picker of the statuses the row can have, or the status written out while it can't change
---@param options ModMenuItemOptions
function ModMenuItem:addStatus(options)
  if options.statusPicker then
    self.statusPicker = options.statusPicker
    self:addControl(options.statusPicker)
  elseif options.statusText then
    local statusColorName = Theme.TEXT_COLOR_NAMES.SUBTITLE
    if self:isFaded() then
      statusColorName = Theme.TEXT_COLOR_NAMES.DIMMED
    end
    self.statusLabel = Label({text = options.statusText, fontName = Theme.FONT_NAMES.STRONG, fontSize = STATUS_FONT_SIZE,
                              textColorName = statusColorName})
    self:addChild(self.statusLabel)
  end
end

---@return boolean # whether the row is dimmed, for itself or because it is set back
function ModMenuItem:isFaded()
  return self.isDimmed or self.isSetBack
end

---@return ThemeTextColorName # the selected color while the selection is on the row, so a faded row shows it is selected too,
--- else the dimmed color while it is faded, else the normal color
function ModMenuItem:getTextColorName()
  if self.isSelected then
    return Theme.TEXT_COLOR_NAMES.SELECTED
  end
  return self:isFaded() and Theme.TEXT_COLOR_NAMES.DIMMED or Theme.TEXT_COLOR_NAMES.NORMAL
end

-- Colors the row as every row is colored, and tints the mod's icon, drawn in its own colors, dimmed while the row is faded
function ModMenuItem:applySelectionColors()
  MenuItem.applySelectionColors(self)
  if self.modIcon then
    self.modIcon.color = nil
    if self:isFaded() then
      self.modIcon.color = Theme.getTextColor(Theme.TEXT_COLOR_NAMES.DIMMED)
    end
  end
end

---@return boolean # whether the row is picked up, by a press or by a touch on its grip
function ModMenuItem:isBeingMoved()
  return self.isMoving or self.dragStartY ~= nil
end

-- A select or a tap on the row outside its picker and chevron opens its status picker
---@param inputSource InputSource
function ModMenuItem:activate(inputSource)
  if self.statusPicker then
    self.statusPicker:activate(inputSource)
  end
end

-- Returns nil: the row keeps its presses from its picker, so left and right open and close a folder rather than step the
-- status
---@return UiElement?
function ModMenuItem:getControl()
  return nil
end

-- Right opens a folder's row and left closes it, and on any row they go no further; Taunt Up picks the row up or drops it,
-- and while it is picked up, up and down move it
---@param inputSource InputSource
---@param dt number
---@return boolean
function ModMenuItem:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.RIGHT) then
    if self.chevron and not self.chevron.isExpanded then
      self.onToggleExpanded()
    end
  elseif inputSource:isPressedOrRepeating(UIKeyPress.LEFT) then
    if self.chevron and self.chevron.isExpanded then
      self.onToggleExpanded()
    end
  elseif inputSource:isPressed(UIKeyPress.MOVE_ROW) then
    self.onMoveToggled()
  elseif self.isMoving and inputSource:isPressedOrRepeating(UIKeyPress.UP) then
    self.onMoveStep(-1)
  elseif self.isMoving and inputSource:isPressedOrRepeating(UIKeyPress.DOWN) then
    self.onMoveStep(1)
  else
    return false
  end
  return true
end

-- Picks the row up under a touch on its grip
---@param y number where the touch landed
function ModMenuItem:startDrag(y)
  self.dragStartY = y
  self.dragOffsetY = 0
end

-- Draws the row picked up where the touch took it
---@param y number where the touch is
function ModMenuItem:dragTo(y)
  self.dragOffsetY = y - self.dragStartY
end

-- Drops the row picked up by a touch and reports how far the touch took it
---@param y number where the touch let go
function ModMenuItem:endDrag(y)
  local offsetY = y - self.dragStartY
  self.dragStartY = nil
  self.dragOffsetY = 0
  self.onDragEnded(offsetY)
end

-- Draws a row that is picked up lifted off the list, and one a touch drags where the touch is
function ModMenuItem:draw()
  if self:isBeingMoved() then
    love.graphics.push("transform")
    love.graphics.translate(LIFT_X, LIFT_Y + self.dragOffsetY)
    MenuItem.draw(self)
    love.graphics.pop()
  else
    MenuItem.draw(self)
  end
end

-- Returns the selected state while the row is picked up, as the row the selection is on is the one that moves
---@return string
function ModMenuItem:getCurrentDrawState()
  if self:isBeingMoved() then
    return "selected"
  end
  return MenuItem.getCurrentDrawState(self)
end

return ModMenuItem
