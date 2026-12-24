local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local class = require("common.lib.class")
local system = require("client.src.system")

local VERSION_RIGHT = 5
local VERSION_BOTTOM = 15
local VERSION_GAP = 24
local LINES_ALIGNMENT = {x = "right"}

---@return string # the running version, or the update waiting for a restart
local function getVersionText()
  local updater = GAME.updater
  if updater and GAME.isUpdateAvailable then
    return "New " .. updater.activeReleaseStream.name .. " version available! Restart the game to download!"
  elseif DEBUG_ENABLED then
    return "PA Version: debug"
  else
    return "PA Version: " .. GAME:releaseVersionName()
  end
end

-- Returns the lines of version information, from the top down
---@return string[]
local function getVersionLines()
  local lines = {}
  if GAME.updater then
    if GAME:isUpdaterOutdated() then
      lines[#lines + 1] = loc("auto_updater_version_warning") .. " https://panelattack.com"
    end
    lines[#lines + 1] = getVersionText()
  end
  if system.hasLoveVersionWarning() then
    lines[#lines + 1] = loc("love_version_warning")
  end
  return lines
end

---@class VersionLabelsOptions : UiElementOptions
---@field scene Scene the scene the lines are shown on, whose hints are kept left of them

-- The version and its warnings, in labels right aligned at the bottom right of the main menu's pages: the running version or the
-- update waiting for a restart, and the warnings about an updater or a LÖVE too old.
---@class VersionLabels : UiElement
---@field scene Scene
---@field isShowingUpdate boolean whether the lines were written while an update was available
---@overload fun(options: VersionLabelsOptions): VersionLabels
local VersionLabels = class(
---@param self VersionLabels
---@param options VersionLabelsOptions
function(self, options)
  self.scene = options.scene
  self:setLayoutRule("layoutDirection", "topToBottom")
  self:setLayoutRule("childAlignment", LINES_ALIGNMENT)
  self:showLines()
end, ui.UiElement)

VersionLabels.TYPE = "VersionLabels"

-- Writes the lines in place of the ones there were, in the screen's bottom right corner, where they always were, keeping the
-- hints left of them
function VersionLabels:showLines()
  for i = #self.children, 1, -1 do
    self.children[i]:detach()
  end
  self.isShowingUpdate = GAME.isUpdateAvailable
  local width, lineHeight = 0, 0
  for _, line in ipairs(getVersionLines()) do
    local label = ui.Label.createBody({text = line, translate = false})
    self:addChild(label)
    width = math.max(width, label:getFont():getWidth(line))
    lineHeight = label:getFont():getHeight()
  end
  self:setLayoutRule("floating", Layout.floatAt("rightBottom", -VERSION_RIGHT, lineHeight / 2 - VERSION_BOTTOM))
  self.scene.hintRoomOnRight = nil
  if width > 0 then
    self.scene.hintRoomOnRight = VERSION_RIGHT + width + VERSION_GAP
  end
  self.scene:tellHintsChanged()
end

-- Writes the lines again once the updater found an update
---@param dt number
function VersionLabels:updateSelf(dt)
  if GAME.isUpdateAvailable ~= self.isShowingUpdate then
    self:showLines()
  end
end

-- Writes the lines again in the new language
function VersionLabels:refreshLocalization()
  self:showLines()
end

return VersionLabels
