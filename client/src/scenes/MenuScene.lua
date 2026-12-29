local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local class = require("common.lib.class")
local InputSource = require("client.src.input.InputSource")

---@class MenuSceneOptions : MenuRowsOptions
---@field title string? localization key of the menu's name, or the name itself when translate is false
---@field namesSceneBelow boolean? whether its title names the menu below it too, as a day's date with its year names its month, so
--- the path to a menu above leaves that menu out
---@field isNamedBelowTheTopBar boolean? whether its card or its rows name it, so its top bar's heading is the name of the menu
--- below and the path to a menu above leaves it out
---@field crumb string[]? at most two already translated names its top bar's crumb shows in place of those of the menus below
---@field onLeave fun()? called when the navigation stack takes the menu off

-- A menu on a scene of its own: the rows a row of another menu opened, which a back leaves. It belongs to its owner, the
-- scene with the logic whose menu it is, and follows its rules: its presses, what it shows over each of its menus and
-- whether a replay can be dropped on it.
---@class MenuScene : Scene
---@field owner Scene the scene whose menu it is
---@field options MenuSceneOptions
---@field page MenuPage
---@field menuRows MenuRows
---@overload fun(owner: Scene, options: MenuSceneOptions): MenuScene
local MenuScene = class(
---@param self MenuScene
---@param owner Scene
---@param options MenuSceneOptions
function(self, owner, options)
  self.owner = owner:getOwner()
  self.options = options
  self.music = "inherit"
  self.namesSceneBelow = options.namesSceneBelow == true
  self:setMenuBackground()
  self.menuRows = ui.MenuRows(options)
  local page = ui.MenuPage({content = self.menuRows, onBack = function()
    self.navigationStack:pop()
  end})
  self:showPage(page)
  self.uiRoot:focusChild(page, InputSource.anyPlayer)
  self.owner:addOverlaysTo(self)
end, Scene)

MenuScene.name = "MenuScene"

---@return Scene
function MenuScene:getOwner()
  return self.owner
end

-- Its name in the path is its title, translated unless the menu isn't, and nothing when its card or rows name it
---@return string?
function MenuScene:getTitle()
  local title = self.options.title
  if not title or self.options.isNamedBelowTheTopBar then
    return nil
  end
  return self.options.translate == false and title or loc(title)
end

-- The heading of a menu its card or rows name is the name of the menu below it
---@param namesBelow string[]
---@return string?
function MenuScene:getHeading(namesBelow)
  if self.options.isNamedBelowTheTopBar then
    return namesBelow[#namesBelow]
  end
  return self:getTitle()
end

-- The crumb of a menu its card or rows name names the menus below the one its heading names
---@param namesBelow string[]
---@return string[]
function MenuScene:getCrumb(namesBelow)
  if self.options.crumb then
    return self.options.crumb
  elseif self.options.isNamedBelowTheTopBar then
    local namesBelowHeading = {}
    for i = 1, #namesBelow - 1 do
      namesBelowHeading[i] = namesBelow[i]
    end
    return Scene.getCrumb(self, namesBelowHeading)
  end
  return Scene.getCrumb(self, namesBelow)
end

-- Takes the presses its owner takes, so nothing presses a lobby's menu while the lobby logs in
---@return InputSource[]
function MenuScene:getInputSources()
  return self.owner:getInputSources()
end

-- Takes touches only while its owner takes presses, and runs what its owner does each frame over its menus
---@param dt number
function MenuScene:updateSelf(dt)
  local isTakingInput = #self.owner:getInputSources() > 0
  if self.page.isEnabled ~= isTakingInput then
    self.page:setEnabled(isTakingInput)
  end
  self.owner:updateOwnedScene(self, dt)
end

-- Shows its rows again, as they may have changed while another scene was shown over it
function MenuScene:refresh()
  self.menuRows:refresh()
end

function MenuScene:onLeave()
  local onLeave = self.options.onLeave
  if onLeave then
    onLeave()
  end
end

return MenuScene
