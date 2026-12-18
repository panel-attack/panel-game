local Scene = require("client.src.scenes.Scene")
local InputSource = require("client.src.input.InputSource")
local UIKeyPress = require("client.src.input.UIKeyPress")
local fileUtils = require("client.src.FileUtils")
local ReplayLibrary = require("client.src.ReplayLibrary")
local ReplayEntry = require("client.src.ReplayEntry")
local ReplayFilter = require("client.src.ReplayFilter")
local ReplayV3 = require("common.data.ReplayV3")
local class = require("common.lib.class")
local ReplayGameScene = require("client.src.scenes.ReplayGameScene")
local ClientMatch = require("client.src.ClientMatch")
local ReplayDroppedMenu = require("client.src.scenes.replayBrowser.ReplayDroppedMenu")
local ReplayFolderMenu = require("client.src.scenes.replayBrowser.ReplayFolderMenu")
local ReplayRootMenu = require("client.src.scenes.replayBrowser.ReplayRootMenu")
local ReplaySearchMenu = require("client.src.scenes.replayBrowser.ReplaySearchMenu")
local ReplayVersionMenu = require("client.src.scenes.replayBrowser.ReplayVersionMenu")
local logger = require("common.lib.logger")

local SECONDS_BETWEEN_REFRESHES = 0.25

---@class ReplayBrowserParams
---@field basePath string? the replays folder, "replays" unless a test lists its own
---@field replay ReplayV3? a dropped replay to show
---@field filename string? the dropped replay's file name, given with replay

-- Browses the replays by their folders, by their days in the player's time zone within a version's folder, or by searching. One menu
-- is shown at a time, over the ones it was opened from, which its top bar's crumb names. Opening a replay watches it.
---@class ReplayBrowserScene : Scene
---@field basePath string
---@field library ReplayLibrary what the replays' files say, read while the browser is on the navigation stack and dropped with it
---@field menus ReplayMenu[] the menus open, the replays folder's first and the one shown last
---@field page MenuPage the page of the menu shown
---@field lastRefreshTime number when the menu shown was last checked for rows to work out again
---@field droppedReplay ReplayV3? the dropped replay the browser was opened for, shown once it is entered
---@field droppedReplayFilename string? its file's name
---@field latestReplayPath string? the replay Go to Latest opens: the last saved this run, or else the newest the game saved
---@overload fun(sceneParams: ReplayBrowserParams?): ReplayBrowserScene
local ReplayBrowserScene = class(
  ---@param self ReplayBrowserScene
  ---@param sceneParams ReplayBrowserParams?
  function(self, sceneParams)
    sceneParams = sceneParams or {}
    self.music = "inherit"
    self.basePath = sceneParams.basePath or ReplayLibrary.BASE_PATH
    self.library = ReplayLibrary(self.basePath, config.name)
    self.droppedReplay = sceneParams.replay
    self.droppedReplayFilename = sceneParams.filename
    self.lastRefreshTime = 0
    self.latestReplayPath = GAME.lastReplayPath or self.library:findNewestSavedReplay()
    for _, folder in ipairs(self.library:listFolderNow(self.basePath).folders) do
      if folder:match("^v%d+$") then
        self.library:listNames(self.basePath .. "/" .. folder)
      end
    end
    self:setMenuBackground()
    self.menus = {ReplayRootMenu(self, {path = self.basePath})}
    self:showTopMenu()
  end,
  Scene
)

ReplayBrowserScene.name = "ReplayBrowserScene"
ReplayBrowserScene.acceptsDroppedReplay = true

--- Reads and validates a dropped replay before it can replace the current scene.
---@param file love.File
---@return ReplayV3?
function ReplayBrowserScene.createFromReplayFile(file)
  local replay, err = ReplayEntry.readReplay(fileUtils.readJsonFromFile(file))
  if not replay then
    logger.warn("Could not load replay " .. file:getFilename() .. ": " .. err)
  end
  return replay
end

---@return string
function ReplayBrowserScene:getTitle()
  return loc("menu_replays")
end

-- The heading is the name of the menu shown
---@param namesBelow string[]
---@return string
function ReplayBrowserScene:getHeading(namesBelow)
  return self:getShownMenu():getTitle()
end

-- The crumb goes on from the scenes below with the menus under the one shown
---@param namesBelow string[]
---@return string[]
function ReplayBrowserScene:getCrumb(namesBelow)
  local names = {}
  for i, name in ipairs(namesBelow) do
    names[i] = name
  end
  for i = 1, #self.menus - 1 do
    names[#names + 1] = self.menus[i]:getTitle()
  end
  return Scene.getCrumb(self, names)
end

-- Starts reading the replays the menus ask for, and shows the dropped replay the browser was opened for
function ReplayBrowserScene:onEnter()
  self.library:start()
  if self.droppedReplay then
    self:openDroppedReplay(self.droppedReplay, self.droppedReplayFilename --[[@as string]])
  end
end

-- Stops reading the replays, as the browser is never shown again
function ReplayBrowserScene:onLeave()
  self:getShownMenu():onHidden()
  self.library:stop()
end

-- Goes on reading the replays, and shows the menu's rows again when what they show changed, a few times a second at most
---@param dt number
function ReplayBrowserScene:updateSelf(dt)
  self.library:update()
  self:getShownMenu():update()
  local now = love.timer.getTime()
  if now - self.lastRefreshTime >= SECONDS_BETWEEN_REFRESHES then
    self.lastRefreshTime = now
    self:getShownMenu():refreshIfChanged()
  end
end

-- Shows the menu again on coming back to the browser
function ReplayBrowserScene:refresh()
  self:getShownMenu():refresh()
end

---@return ReplayMenu
function ReplayBrowserScene:getShownMenu()
  return self.menus[#self.menus]
end

-- Shows the menu opened last, in place of the page shown before, with the path to it
function ReplayBrowserScene:showTopMenu()
  local menu = self:getShownMenu()
  menu:refresh()
  if self.page ~= menu.page then
    if self.page then
      self.page:detach()
    end
    self.page = menu.page
    self:showPage()
    self.uiRoot:focusChild(self.page, InputSource.anyPlayer)
  end
  self:showPath(GAME.navigationStack:getPath(self))
end

-- Shows the menu over the one shown
---@param menu ReplayMenu
function ReplayBrowserScene:openMenu(menu)
  self:getShownMenu():onHidden()
  self.menus[#self.menus + 1] = menu
  self:showTopMenu()
end

-- Shows the menu in place of the one shown, so a back from it goes back to the one below
---@param menu ReplayMenu
function ReplayBrowserScene:replaceMenu(menu)
  self:getShownMenu():onHidden()
  self.menus[#self.menus] = menu
  self:showTopMenu()
end

-- Goes back to the menu below the one shown, or leaves the browser from its first
function ReplayBrowserScene:closeMenu()
  if #self.menus == 1 then
    GAME.navigationStack:pop()
  else
    self:returnTo(self.menus[#self.menus - 1])
  end
end

-- Goes back to the open menu, closing the ones over it
---@param menu ReplayMenu
function ReplayBrowserScene:returnTo(menu)
  if self:getShownMenu() ~= menu then
    self:getShownMenu():onHidden()
  end
  while self:getShownMenu() ~= menu do
    self.menus[#self.menus] = nil
  end
  self:showTopMenu()
end

-- Returns the menu of the folder, which for an engine version's folder lists its replays by their dates
---@param path string
---@return ReplayFolderMenu
function ReplayBrowserScene:createFolderMenu(path)
  if path:sub(#self.basePath + 2):match("^v%d+$") then
    return ReplayVersionMenu(self, {path = path})
  end
  return ReplayFolderMenu(self, {path = path})
end

-- Returns what the heading over a menu's rows says while the library reads the replays, nothing once it read them all
---@return string?
function ReplayBrowserScene:getReadingHeading()
  if not self.library:isReading() then
    return nil
  end
  return loc("rp_reading", self.library:getEntryCount())
end

-- On a replay's row the similar replays press searches for the replays like it
---@param inputSource InputSource
---@param dt number
---@return boolean
function ReplayBrowserScene:handlePress(inputSource, dt)
  local entry = self:getShownMenu():getSelectedEntry()
  if not (entry and inputSource:isPressed(UIKeyPress.SHOW_SIMILAR_REPLAYS)) then
    return false
  end
  self:playValidationSfx()
  local filter = ReplayFilter.createSimilar(entry, config.name)
  filter.folder = self.basePath
  local menu = ReplaySearchMenu(self, {filter = filter, title = loc("rp_similar")})
  menu:selectEntry(entry)
  self:openMenu(menu)
  return true
end

-- What the menu shown offers, and the similar replays press on a replay's row
---@return HintAction[]
function ReplayBrowserScene:getHintActions()
  local actions = {}
  for i, action in ipairs(Scene.getHintActions(self)) do
    actions[i] = action
  end
  if self:getShownMenu():getSelectedEntry() then
    actions[#actions + 1] = "similar"
  end
  return actions
end

-- Opens the menus on the way to the replay Go to Latest goes to, each on the row of the next, and selects the replay
function ReplayBrowserScene:openLatestReplay()
  local entry = self.latestReplayPath and self.library:readEntryNow(self.latestReplayPath)
  if not entry then
    return
  end
  local menu = self:getShownMenu()
  local row = menu:getRowTowards(entry)
  while row do
    menu:selectRow(row)
    menu = row.createMenu()
    menu:refresh()
    self.menus[#self.menus + 1] = menu
    row = menu:getRowTowards(entry)
  end
  ---@cast menu ReplayListMenu
  menu:stopHoldingReplays()
  menu:selectEntry(entry)
  self:showTopMenu()
end

-- Shows a dropped replay in a menu of its own, in place of one shown before
---@param replay ReplayV3
---@param fileName string
function ReplayBrowserScene:openDroppedReplay(replay, fileName)
  local menu = ReplayDroppedMenu(self, {replay = replay, fileName = fileName})
  if getmetatable(self:getShownMenu()) == ReplayDroppedMenu then
    self:replaceMenu(menu)
  else
    self:openMenu(menu)
  end
end

-- Watches the row's replay, read from its file, unless it can't be read or watched, which plays the cancel sound
---@param row ReplayBrowserRow
---@param page MenuPage the page of the row
---@return boolean started
function ReplayBrowserScene:playRow(row, page)
  local replay = row.replay
  if not replay and not row.entry:getProblem() then
    local err
    replay, err = ReplayLibrary.loadReplay(row.entry --[[@as ReplayEntry]])
    if not replay then
      logger.warn("Could not read replay " .. row.entry:getPath() .. ": " .. tostring(err))
    end
  end
  if not replay then
    page:playCancelSfx()
    return false
  end
  return self:playReplay(replay, page)
end

-- Starts the replay, unless it can't be watched, which plays the cancel sound on the page its row is on; setup errors keep their
-- traceback
---@param replay ReplayV3
---@param page MenuPage the page of the replay's row
---@return boolean started
function ReplayBrowserScene:playReplay(replay, page)
  if not ReplayV3.replayCanBeViewed(replay) then
    page:playCancelSfx()
    return false
  end

  local match = ClientMatch.createFromReplay(replay)
  match.renderDuringPause = true
  match.supportsPause = true
  match:start()
  local scene = ReplayGameScene({match = match})
  GAME.navigationStack:push(scene)
  return true
end

return ReplayBrowserScene
