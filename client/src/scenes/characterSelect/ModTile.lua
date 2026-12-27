local class = require("common.lib.class")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")
local PickableMods = require("client.src.scenes.characterSelect.PickableMods")
local SuperSelectImage = require("client.src.scenes.characterSelect.SuperSelectImage")

local DRAW_STATES = {"default", "picked", "selected", "pressed"}
local NAME_FONT_SIZE = 12
local NAME_HEIGHT = 14
local PADDING = {left = 4, right = 4, top = 6, bottom = 6}
local PART_GAP = 4
local FLAG_SIZE = 18
local SUPER_BADGE_HEIGHT = 13
local FILLS = {horizontal = Layout.GROW, vertical = Layout.GROW}

-- Returns the mod's name on as many lines as fit the size, or shrunk onto one line when it needs more
---@param kind PickableModKind
---@param modId string
---@param mostWidth number
---@param mostHeight number
---@return Label
local function createTitle(kind, modId, mostWidth, mostHeight)
  local name, translate = PickableMods.getName(kind, modId)
  ---@type LabelOptions
  local options = {text = name, translate = translate, fontSize = NAME_FONT_SIZE, wraps = true, textAlign = "center",
                   layoutRules = {sizing = {horizontal = Layout.fit(nil, mostWidth)}}}
  local title = ui.Label(options, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  if title:measureContentHeight(mostWidth) > mostHeight then
    options.wraps, options.shrinksToFit = false, true
    title = ui.Label(options, Theme.FONT_NAMES.STRONG, Theme.TEXT_COLOR_NAMES.NORMAL)
  end
  return title
end

---@class ModTileOptions : MenuItemOptions
---@field kind PickableModKind
---@field modId string
---@field colorCount integer how many colors the player's level has
---@field width number
---@field isPicked boolean whether the player has the mod
---@field onPick fun(tile: ModTile, isSuperSelect: boolean)

-- A mod to pick in a picker, shown by its picture and name. A character that brings a stage or panels has a super badge and
-- brings them when it is held, so it is picked when it is let go rather than when it is pressed.
---@class ModTile : MenuItem
---@field modId string
---@field isPicked boolean
---@field onPick fun(tile: ModTile, isSuperSelect: boolean)
---@field picture UiElement
---@field title Label
---@field superSelectImage SuperSelectImage? nil for a mod without a super select
---@field superBadge ImageContainer? says a hold super selects the character, nil for one who brings nothing
---@field secondsHeld table<InputSource, number> how long each source has held a select on the tile
---@overload fun(options: ModTileOptions): ModTile
local ModTile = class(
---@param self ModTile
---@param options ModTileOptions
function(self, options)
  local kind = options.kind
  self.modId = options.modId
  self.isPicked = options.isPicked
  self.onPick = options.onPick
  self.secondsHeld = {}
  local height = self.getHeight(kind, options.width)
  self:setLayoutRule("sizing", Layout.fixedSize(options.width, height))
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", Layout.CENTER)
  self:setLayoutRule("childGap", PART_GAP)
  self:setLayoutRule("padding", PADDING)
  local pictureHeight = kind.getTilePictureHeight(options.width, options.colorCount)
  self.picture = kind.createPicture(options.modId, pictureHeight, options.colorCount)
  self:addChild(self.picture)
  self.title = createTitle(kind, options.modId, options.width - PADDING.left - PADDING.right,
                           height - PADDING.top - PADDING.bottom - PART_GAP - pictureHeight * kind.pictureHeightShare)
  self:addChild(self.title)
  if kind == PickableMods.character then
    self:addCharacterMarks(characters[options.modId])
  end
  self:applySelectionColors()
end, ui.MenuItem)
ModTile.TYPE = "ModTile"
ModTile.uiStyle = "ModTile"

---@param kind PickableModKind
---@param width number
---@return number
function ModTile.getHeight(kind, width)
  return math.floor(width * kind.tileShape) + NAME_HEIGHT
end

-- Adds the character's flag, and the badge and the sweep of its super select
---@param character Character
function ModTile:addCharacterMarks(character)
  local images = themes[config.theme].images
  local flag = character.flag and images.flags[character.flag]
  if flag then
    self.picture:addChild(ui.ImageContainer({image = flag, layoutRules = {
      sizing = Layout.fixedSize(FLAG_SIZE, FLAG_SIZE), floating = Layout.floatAt("rightTop", -2, 2)
    }}))
  end
  if character:canSuperSelect() then
    local badgeWidth = SUPER_BADGE_HEIGHT * images.IMG_super:getWidth() / images.IMG_super:getHeight()
    local superBadge = ui.ImageContainer({image = images.IMG_super, layoutRules = {
      sizing = Layout.fixedSize(badgeWidth, SUPER_BADGE_HEIGHT), floating = Layout.floatAt("centerBottom", 0, -2)
    }})
    self.picture:addChild(superBadge)
    local superSelectImage = SuperSelectImage.create({sizing = FILLS, childAlignment = Layout.CENTER,
                                                      floating = Layout.floatAt("centerCenter")})
    self:addChild(superSelectImage)
    self.superBadge, self.superSelectImage = superBadge, superSelectImage
    self.onHold = ModTile.onTouchHeld
  end
end

-- Sweeps the super picture over a character with a super select as far as the hold has come, in place of the badge
---@param seconds number how long the character has been held, 0 once it is let go
function ModTile:showSuperSelectHold(seconds)
  local superBadge, superSelectImage = self.superBadge, self.superSelectImage
  if superBadge and superSelectImage then
    superSelectImage:showHold(seconds)
    superBadge:setVisibility(superSelectImage.progress == 0)
  end
end

---@return number # how far a hold on the tile has come to a super select, from 0 to 1
function ModTile:getSuperSelectProgress()
  local superSelectImage = self.superSelectImage
  return superSelectImage and superSelectImage.progress or 0
end

-- Shows the hold and super selects the character once it is full
---@param seconds number
---@return boolean # whether the hold is full
function ModTile:showHold(seconds)
  self:showSuperSelectHold(seconds)
  if self:getSuperSelectProgress() < 1 then
    return false
  end
  self:showSuperSelectHold(0)
  self.onPick(self, true)
  return true
end

-- Follows a touch held on a character with a super select
---@param seconds number
function ModTile:onTouchHeld(seconds)
  self:showHold(seconds)
end

-- A touch let go or moved off to scroll drops its hold
---@param isPressed boolean
function ModTile:setPressed(isPressed)
  ui.MenuItem.setPressed(self, isPressed)
  if not isPressed then
    self:showSuperSelectHold(0)
  end
end

function ModTile:activate()
  self.onPick(self, false)
end

-- A select on a character with a super select picks it when it is let go, or super selects it once it is held long enough
---@param inputSource InputSource
---@param dt number
---@return boolean
function ModTile:handlePress(inputSource, dt)
  if not self.superSelectImage then
    return false
  end
  local secondsHeld = self.secondsHeld[inputSource]
  if not secondsHeld then
    if not inputSource:isPressed(UIKeyPress.SELECT) then
      return false
    end
    self.secondsHeld[inputSource] = 0
  elseif inputSource:isHeld(UIKeyPress.SELECT) then
    self.secondsHeld[inputSource] = secondsHeld + dt
    if self:showHold(secondsHeld + dt) then
      self.secondsHeld[inputSource] = nil
    end
  else
    self.secondsHeld[inputSource] = nil
    self:showSuperSelectHold(0)
    self.onPick(self, false)
  end
  return true
end

---@param inputSource InputSource
function ModTile:onFocusLost(inputSource)
  self.secondsHeld[inputSource] = nil
  self:showSuperSelectHold(0)
end

---@return string[]
function ModTile:getAllDrawStates()
  return DRAW_STATES
end

---@return string
function ModTile:getCurrentDrawState()
  if self.isPressed then
    return "pressed"
  elseif self.isSelected then
    return "selected"
  end
  return self.isPicked and "picked" or "default"
end

return ModTile
