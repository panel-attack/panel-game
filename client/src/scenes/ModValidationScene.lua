local class = require("common.lib.class")
local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local ModLoader = require("client.src.mods.ModLoader")
local Theme = require("client.src.mods.Theme")
local UIKeyPress = require("client.src.input.UIKeyPress")

local SCROLL_STEP = 14
local SCREEN_PADDING = 24
local WARNING_BUTTON_GAP = 24
local CONTINUE_BUTTON_WIDTH = 160

-- Lists the mods and files that failed to validate with every problem of each, over a Continue button that leaves it
---@class ModValidationScene : Scene
---@field warningLabel Label the mods and their problems
---@field scrollContainer ScrollContainer scrolls the warning when it is longer than the screen
---@field continueButton TextButton leaves the warning
local ModValidationScene = class(
function(self, sceneParams)
  local page = ui.UiElement({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW},
                                            padding = Layout.padding(SCREEN_PADDING), childGap = WARNING_BUTTON_GAP,
                                            layoutDirection = "topToBottom", childAlignment = Layout.CENTER_HORIZONTALLY}})
  self.scrollContainer = ui.ScrollContainer({
    scrollOrientation = "vertical",
    layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}
  })
  local text = self.describeInvalidMods(ModLoader.invalidMods) .. "\nWhat is mentioned above has been left out"
  self.warningLabel = ui.Label({text = text, translate = false, wrapWidth = math.huge, breaksAfter = "/",
                                fontName = Theme.FONT_NAMES.STRONG, textColorName = Theme.TEXT_COLOR_NAMES.NORMAL})
  self.scrollContainer:addChild(self.warningLabel)
  page:addChild(self.scrollContainer)

  self.continueButton = ui.TextButton({
    label = ui.Label({text = "Continue", translate = false, fontName = Theme.FONT_NAMES.STRONG,
                      textColorName = Theme.TEXT_COLOR_NAMES.NORMAL}),
    layoutRules = {sizing = {horizontal = Layout.fit(CONTINUE_BUTTON_WIDTH), vertical = Layout.fit(Layout.TOUCH_TARGET_SIZE)}},
    onClick = function()
      self:playValidationSfx()
      GAME.navigationStack:pop()
    end
  })
  page:addChild(self.continueButton)
  self.uiRoot:addChild(page)
end,
Scene)

ModValidationScene.name = "ModValidationScene"

-- Returns the text listing each invalid mod, in the order of their paths, with each line of why it is invalid as a problem of its own
-- under it and a blank line between mods
---@param invalidMods table<Mod|Panels|Theme|table, string> why each mod or file can't be used, a line for each problem
---@return string
function ModValidationScene.describeInvalidMods(invalidMods)
  local mods = {}
  for mod in pairs(invalidMods) do
    mods[#mods + 1] = mod
  end
  table.sort(mods, function(a, b)
    return a.path < b.path
  end)
  local text = ""
  for i, mod in ipairs(mods) do
    if i > 1 then
      text = text .. "\n"
    end
    local kind = "mod"
    if mod.isFile then
      kind = "file"
    end
    text = text .. "Failed to validate " .. kind .. " " .. mod.id .. " at path " .. mod.path .. ":\n"
    for problem in invalidMods[mod]:gmatch("[^\n]+") do
      text = text .. "- " .. problem .. "\n"
    end
  end
  return text
end

-- Up and down scroll the list by a step, left and right by a page, and select presses Continue
---@param inputSource InputSource
---@param dt number
---@return boolean
function ModValidationScene:handlePress(inputSource, dt)
  if inputSource:isPressedOrRepeating(UIKeyPress.UP, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.DOWN, .25, 0.03) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, -SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_UP) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, self.scrollContainer.layoutRect.height - SCROLL_STEP)
  elseif inputSource:isPressedOrRepeating(UIKeyPress.SCROLL_PAGE_DOWN) then
    self:playMoveSfx()
    self.scrollContainer:scrollBy(0, SCROLL_STEP - self.scrollContainer.layoutRect.height)
  elseif inputSource:isPressed(UIKeyPress.SELECT) then
    self.continueButton:onClick()
  else
    return false
  end
  return true
end

function ModValidationScene:drawSelf()
end

return ModValidationScene