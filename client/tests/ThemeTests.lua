local consts = require("common.engine.consts")
local fileUtils = require("client.src.FileUtils")
local Theme = require("client.src.mods.Theme")

assert(Theme ~= nil)

local defaultTheme = Theme("client/assets/themes/" .. consts.DEFAULT_THEME_DIRECTORY, consts.DEFAULT_THEME_DIRECTORY)
defaultTheme:load()

assert(defaultTheme ~= nil)
assert(defaultTheme.name ~= nil)
assert(defaultTheme.version == defaultTheme.THEME_VERSIONS.current)
assert(defaultTheme.images.bg_main ~= nil)
assert(defaultTheme.multibar_is_absolute == true)
assert(defaultTheme.images.IMG_cards[true][0] ~= nil)
assert(defaultTheme.images.IMG_cards[true][2] ~= nil)
assert(defaultTheme.images.IMG_cards[true][13] ~= nil)
assert(defaultTheme.images.IMG_cards[true][99] ~= nil)
assert(defaultTheme.chainCardLimit == 99)
-- the default theme's title scene draws its own background, so it has a title screen without a title image
assert(defaultTheme:hasTitleScreen())
assert(defaultTheme.images.bg_title == nil)

fileUtils.recursiveCopy("client/tests/ThemeTestData/", Theme.themeDirectoryPath)

-- Deletes an entire directory. BE VERY CAREFUL
local function recursiveRemoveDirectory(folder)
  local lfs = love.filesystem
  local filesTable = lfs.getDirectoryItems(folder)
  for _, fileName in ipairs(filesTable) do
    local file = folder .. "/" .. fileName
    local info = lfs.getInfo(file)
    if info then
      if info.type == "directory" then
        recursiveRemoveDirectory(file)
      elseif info.type == "file" then
        love.filesystem.remove(file)
      end
    end
  end
  love.filesystem.remove(folder)
end

-- Returns the reason the theme in the named folder is among the invalid themes, or nil if it isn't
local function reasonThemeIsInvalid(invalidThemes, folderName)
  for theme, reason in pairs(invalidThemes) do
    if theme.name == folderName then
      return reason
    end
  end
end

-- the default theme's config names the id the game looks it up by
local defaultThemeIsValid = defaultTheme:validate()
assert(defaultThemeIsValid)
assert(defaultTheme.id == consts.DEFAULT_THEME_ID)

-- a theme older than the version whose config names its id has its folder name as its id
local olderTheme = Theme(Theme.themeDirectoryPath .. "V2Test", "V2Test")
assert(olderTheme:validate())
assert(olderTheme.id == "V2Test")

-- from that version on, a theme's id is the one its config names, whatever its folder is called
local ownIdTheme = Theme(Theme.themeDirectoryPath .. "OwnIdTest", "OwnIdTest")
assert(ownIdTheme:validate())
assert(ownIdTheme.id == "ThemeTestsOwnId")

-- and a theme of that version whose config names no id can't be used
local noIdTheme = Theme(Theme.themeDirectoryPath .. "NoIdTest", "NoIdTest")
local noIdThemeIsValid, noIdReason = noIdTheme:validate()
assert(not noIdThemeIsValid)
assert(noIdReason:find("NoIdTest/config.json", 1, true) and noIdReason:find("id", 1, true), noIdReason)

-- the themes that can be used are the default theme and each valid theme of the themes folder by id, a theme with the id of a
-- theme found before it is invalid, and the rest are listed with why they are invalid
local themesById, invalidThemes = Theme.findValidThemes()
assert(themesById[consts.DEFAULT_THEME_ID].path == Theme.defaultThemeDirectoryPath)
assert(themesById.ThemeTestsOwnId.path == Theme.themeDirectoryPath .. "OwnIdTest")
assert(themesById.V2Test.path == Theme.themeDirectoryPath .. "V2Test")
assert(themesById.OwnIdTest == nil, "A theme with its own id should not be found by its folder name")
assert(reasonThemeIsInvalid(invalidThemes, "NoIdTest") == noIdReason)
local sameIdReason = reasonThemeIsInvalid(invalidThemes, "SameIdTest")
assert(sameIdReason and sameIdReason:find("OwnIdTest", 1, true), tostring(sameIdReason))
assert(reasonThemeIsInvalid(invalidThemes, "OwnIdTest") == nil)
recursiveRemoveDirectory(Theme.themeDirectoryPath .. "OwnIdTest")
recursiveRemoveDirectory(Theme.themeDirectoryPath .. "NoIdTest")
recursiveRemoveDirectory(Theme.themeDirectoryPath .. "SameIdTest")

local v2Theme = Theme(Theme.themeDirectoryPath .. "V2Test", "V2Test")
v2Theme:load()
assert(v2Theme ~= nil)
assert(v2Theme.name == "V2Test")
assert(v2Theme.version == 2)
assert(v2Theme.images.bg_main ~= nil)
assert(v2Theme.multibar_is_absolute == true)
assert(v2Theme.bg_main_is_tiled == true)
assert(not v2Theme:hasTitleScreen()) -- neither a title scene nor a title image
recursiveRemoveDirectory(Theme.themeDirectoryPath .. v2Theme.name)

local v1Theme = Theme(Theme.themeDirectoryPath .. "V1Test", "V1Test")
v1Theme:load()
assert(v1Theme ~= nil)
assert(v1Theme.name == "V1Test")
assert(v1Theme.version == v1Theme.THEME_VERSIONS.two) -- it was upgraded
assert(v1Theme.images.bg_main ~= nil)
assert(v1Theme.multibar_is_absolute == false) -- old v1 default
assert(v1Theme.bg_main_is_tiled == true) -- override from v1 default
recursiveRemoveDirectory(Theme.themeDirectoryPath .. v1Theme.name)

local v2AbsoluteTheme = Theme(Theme.themeDirectoryPath .. "V2AbsoluteTheme", "V2AbsoluteTheme")
v2AbsoluteTheme:load()
assert(v2AbsoluteTheme ~= nil)
assert(v2AbsoluteTheme.name == "V2AbsoluteTheme")
assert(v2AbsoluteTheme.version == 2)
assert(v2AbsoluteTheme.multibar_is_absolute == false) -- override
assert(v2AbsoluteTheme.images.IMG_cards[true][0] ~= nil)
assert(v2AbsoluteTheme.images.IMG_cards[true][2] ~= nil)
assert(v2AbsoluteTheme.chainCardLimit == 99)
recursiveRemoveDirectory(Theme.themeDirectoryPath .. v2AbsoluteTheme.name)

local legacyChainImages = Theme(Theme.themeDirectoryPath .. "LegacyChainImages", "LegacyChainImages")
legacyChainImages:load()
assert(v2AbsoluteTheme ~= nil)
assert(legacyChainImages.images.IMG_cards[true][0] ~= nil)
assert(legacyChainImages.images.IMG_cards[true][2] ~= nil)
assert(legacyChainImages.images.IMG_cards[true][13] ~= nil)
assert(legacyChainImages.images.IMG_cards[true][14] == nil)
assert(legacyChainImages.chainCardLimit == 13)
recursiveRemoveDirectory(Theme.themeDirectoryPath .. legacyChainImages.name)

local titleImageOnly = Theme(Theme.themeDirectoryPath .. "TitleImageOnly", "TitleImageOnly")
titleImageOnly:load()
assert(not titleImageOnly:hasScene(Theme.TITLE_SCENE_FILE))
assert(titleImageOnly:hasTitleScreen()) -- a title image without a title scene still gets a title screen
assert(titleImageOnly.images.bg_title ~= nil)
recursiveRemoveDirectory(Theme.themeDirectoryPath .. titleImageOnly.name)
-- the default theme's analytics icons are found on a filesystem that tells "apm" from "APM", as Linux and Android do
local function theAnalyticsIconsLoadOnACaseSensitiveFilesystem()
  local exists = fileUtils.exists
  fileUtils.exists = function(path)
    local directory, name = path:match("^(.*)/([^/]*)$")
    for _, item in ipairs(love.filesystem.getDirectoryItems(directory)) do
      if item == name then
        return true
      end
    end
    return false
  end

  defaultTheme:loadAnalyticsIcons()

  fileUtils.exists = exists
  local images = defaultTheme.images
  assert(images.IMG_swap and images.IMG_apm and images.IMG_gpm and images.IMG_cursorCount)
end

theAnalyticsIconsLoadOnACaseSensitiveFilesystem()
