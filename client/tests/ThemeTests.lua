local consts = require("common.engine.consts")
local fileUtils = require("client.src.FileUtils")
local Theme = require("client.src.mods.Theme")
local GraphicsUtil = require("client.src.graphics.graphics_util")

assert(Theme ~= nil)

local defaultTheme = Theme("client/assets/themes/" .. consts.DEFAULT_THEME_DIRECTORY, consts.DEFAULT_THEME_DIRECTORY)
defaultTheme:load()

assert(defaultTheme ~= nil)
assert(defaultTheme.name ~= nil)
assert(defaultTheme.version == defaultTheme.THEME_VERSIONS.current)
assert(defaultTheme.images.bg_main ~= nil)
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

-- Returns why a theme whose config.json is the text can't be used, or nil if it can
---@param configText string
---@return string?
local function reasonConfigIsInvalid(configText)
  local path = Theme.themeDirectoryPath .. "ConfigCheck"
  love.filesystem.createDirectory(path)
  love.filesystem.write(path .. "/config.json", configText)
  local isValid, reason = Theme(path, "ConfigCheck"):validate()
  recursiveRemoveDirectory(path)
  if not isValid then
    return reason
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
assert(v2Theme.bg_main_is_tiled == true)
assert(not v2Theme:hasTitleScreen()) -- neither a title scene nor a title image
recursiveRemoveDirectory(Theme.themeDirectoryPath .. v2Theme.name)

local v1Theme = Theme(Theme.themeDirectoryPath .. "V1Test", "V1Test")
v1Theme:load()
assert(v1Theme ~= nil)
assert(v1Theme.name == "V1Test")
assert(v1Theme.version == v1Theme.THEME_VERSIONS.two) -- it was upgraded
assert(v1Theme.images.bg_main ~= nil)
assert(v1Theme.multibar_Pos[2] == defaultTheme.multibar_Pos[2], "an old theme keeps its position of the relative multibar")
assert(v1Theme.bg_main_is_tiled == true) -- override from v1 default
recursiveRemoveDirectory(Theme.themeDirectoryPath .. v1Theme.name)

local relativeMultibarTheme = Theme(Theme.themeDirectoryPath .. "RelativeMultibarTheme", "RelativeMultibarTheme")
relativeMultibarTheme:load()
assert(relativeMultibarTheme ~= nil)
assert(relativeMultibarTheme.name == "RelativeMultibarTheme")
assert(relativeMultibarTheme.version == 3)
assert(relativeMultibarTheme.multibar_Pos[2] == defaultTheme.multibar_Pos[2])
assert(relativeMultibarTheme.images.IMG_cards[true][0] ~= nil)
assert(relativeMultibarTheme.images.IMG_cards[true][2] ~= nil)
assert(relativeMultibarTheme.chainCardLimit == 99)
recursiveRemoveDirectory(Theme.themeDirectoryPath .. relativeMultibarTheme.name)

local legacyChainImages = Theme(Theme.themeDirectoryPath .. "LegacyChainImages", "LegacyChainImages")
legacyChainImages:load()
assert(relativeMultibarTheme ~= nil)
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

-- The default theme names the fonts of its menus' text in its config
assert(defaultTheme:getFontPath("heading") == defaultTheme.path .. "/fonts/Sora-Bold.ttf")
assert(defaultTheme:getFontPath("body") == defaultTheme.path .. "/fonts/Figtree-Regular.ttf")
assert(defaultTheme:getFontPath("strong") == defaultTheme.path .. "/fonts/Figtree-SemiBold.ttf")
for _, fontName in pairs(Theme.FONT_NAMES) do
  assert(fileUtils.exists(defaultTheme:getFontPath(fontName)), "the default theme has no file for its " .. fontName .. " font")
end
local unknownFontOk, unknownFontError = pcall(defaultTheme.getFontPath, defaultTheme, "title")
assert(not unknownFontOk and unknownFontError:find("title", 1, true) and unknownFontError:find("body, heading, strong", 1, true),
       "asking for a font themes don't have should name it and the fonts they have, got: " .. tostring(unknownFontError))

-- A theme's own font replaces the default theme's, and a font it doesn't name is the default theme's
local ownFontsPath = Theme.themeDirectoryPath .. "OwnFonts"
love.filesystem.createDirectory(ownFontsPath .. "/fonts")
love.filesystem.write(ownFontsPath .. "/fonts/Own.ttf", love.filesystem.read("client/assets/fonts/Oswald-Light.ttf"))
local ownFonts = Theme(ownFontsPath, "OwnFonts")
assert(ownFonts:validate())
ownFonts:load()
assert(ownFonts:getFontPath("heading") == ownFontsPath .. "/fonts/Own.ttf", "the theme's own heading font should be used")
assert(ownFonts:getFontPath("body") == defaultTheme:getFontPath("body"), "a font the theme doesn't name is the default theme's")
assert(ownFonts:getFontPath("strong") == defaultTheme:getFontPath("strong"), "a font the theme doesn't name is the default theme's")
recursiveRemoveDirectory(ownFontsPath)

-- A theme without fonts in its config that has font files in its folder is written in the first of them by name, which it
-- saves to its config as each of its fonts in place of its font_size, so its maker can change them there
local folderFontPath = Theme.themeDirectoryPath .. "FolderFont"
love.filesystem.createDirectory(folderFontPath)
love.filesystem.write(folderFontPath .. "/config.json", '{"version": 4, "id": "FolderFont", "font_size": 30}')
love.filesystem.write(folderFontPath .. "/B.ttf", love.filesystem.read("client/assets/fonts/Oswald-Light.ttf"))
love.filesystem.write(folderFontPath .. "/A.otf", love.filesystem.read("client/assets/fonts/Oswald-Light.ttf"))
local folderFont = Theme(folderFontPath, "FolderFont")
assert(folderFont:validate())
folderFont:load()
for _, fontName in ipairs({"heading", "body", "strong"}) do
  assert(folderFont:getFontPath(fontName) == folderFontPath .. "/A.otf", "the folder's first font should be the theme's " .. fontName)
end
local savedConfig = assert(fileUtils.readJsonFile(folderFontPath .. "/config.json"))
assert(savedConfig.fonts and savedConfig.fonts.heading == "A.otf" and savedConfig.fonts.body == "A.otf" and savedConfig.fonts.strong == "A.otf",
       "the folder's first font should be saved to the config as each of the theme's fonts")
assert(savedConfig.font_size == nil, "the saved config should leave font_size out")
recursiveRemoveDirectory(folderFontPath)

-- A theme whose config names its fonts keeps them and its config, whatever font files are in its folder
local namedFontsPath = Theme.themeDirectoryPath .. "NamedFonts"
local namedFontsConfig = '{"version": 4, "id": "NamedFonts", "fonts": {"heading": "Own.ttf"}}'
love.filesystem.createDirectory(namedFontsPath)
love.filesystem.write(namedFontsPath .. "/config.json", namedFontsConfig)
love.filesystem.write(namedFontsPath .. "/Own.ttf", love.filesystem.read("client/assets/fonts/Oswald-Light.ttf"))
love.filesystem.write(namedFontsPath .. "/Another.ttf", love.filesystem.read("client/assets/fonts/Oswald-Light.ttf"))
local namedFonts = Theme(namedFontsPath, "NamedFonts")
assert(namedFonts:validate())
namedFonts:load()
assert(namedFonts:getFontPath("heading") == namedFontsPath .. "/Own.ttf", "the theme's named heading font should be kept")
assert(namedFonts:getFontPath("body") == defaultTheme:getFontPath("body"), "a font the theme doesn't name is the default theme's")
assert(love.filesystem.read(namedFontsPath .. "/config.json") == namedFontsConfig, "a config naming its fonts should be left as it is")
recursiveRemoveDirectory(namedFontsPath)

-- A theme can't be used if its config names a font themes don't have, or a font file the theme doesn't have
local unknownFontReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "fonts": {"title": "fonts/Own.ttf"}}')
assert(unknownFontReason and unknownFontReason:find("title", 1, true) and unknownFontReason:find("body, heading, strong", 1, true),
       "a font themes don't have should be named with the fonts they have, got: " .. tostring(unknownFontReason))
local missingFontReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "fonts": {"body": "fonts/Missing.ttf"}}')
assert(missingFontReason and missingFontReason:find("fonts/Missing.ttf", 1, true),
       "a font file the theme doesn't have should be named, got: " .. tostring(missingFontReason))
local fontsNotByNameReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "fonts": "fonts/Own.ttf"}')
assert(fontsNotByNameReason and fontsNotByNameReason:find("fonts", 1, true),
       "fonts that aren't files by font name should make the theme invalid, got: " .. tostring(fontsNotByNameReason))

-- A language whose script the fonts don't cover keeps its own font, and every font falls back on the others for the
-- letters it lacks
local bodyPath = defaultTheme:getFontPath("body")
local japaneseFontPath = Localization.languageCodeToFontData.JP.fontPath
local englishPath, englishFallbacks = defaultTheme:getFontPathWithFallbacks("body", "EN")
assert(englishPath == bodyPath, "English is written in the font")
assert(englishFallbacks[1] == japaneseFontPath, "English falls back on the script fonts")
local japanesePath, japaneseFallbacks = defaultTheme:getFontPathWithFallbacks("body", "JP")
assert(japanesePath == japaneseFontPath, "Japanese is written in its own font")
assert(japaneseFallbacks[1] == bodyPath, "Japanese falls back on the font first")
assert(select(2, defaultTheme:getFontPathWithFallbacks("body", "JP")) == japaneseFallbacks, "the fallback list is worked out once")

-- Text that names no font is written in the global font, which is the current theme's body font at the language's size
defaultTheme:applyGlobalFont()
assert(GraphicsUtil.getGlobalFontWithSize(18) == defaultTheme:getFont("body", 18), "the global font should be the theme's body font")
assert(GraphicsUtil.fontSize == Localization.languageCodeToFontData[Localization:get_language()].fontSize,
       "the global font should be at the language's size")
GAME.theme:applyGlobalFont()

local TEXT_COLOR_NAMES = Theme.TEXT_COLOR_NAMES

-- Asserts the current theme's text color of the name is the three numbers
---@param name ThemeTextColorName
---@param expected number[]
---@param message string
local function assertCurrentTextColor(name, expected, message)
  local color = Theme.getTextColor(name)
  assert(#color == 3 and color[1] == expected[1] and color[2] == expected[2] and color[3] == expected[3],
         message .. ": expected " .. table.concat(expected, ",") .. ", got " .. table.concat(color, ","))
end

-- The default theme gives the color of every text role in its config, the colors the game drew that text in before
defaultTheme:applyTextColors()
assertCurrentTextColor(TEXT_COLOR_NAMES.NORMAL, {1, 1, 1}, "the default theme's normal text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.DIMMED, {0.7, 0.7, 0.8}, "the default theme's dimmed text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.HIGHLIGHTED, {1, 1, 0.3}, "the default theme's highlighted text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.ACCENT, {1, 0.8, 0.2}, "the default theme's accent text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.OBJECTIVE, {0.9, 0.7, 0.1}, "the default theme's objective text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.COMPLETE, {0.4, 0.9, 0.4}, "the default theme's complete text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.SELECTED, {0.9647, 0.7804, 0.3686}, "the default theme's selected text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.SUBTITLE, {0.7216, 0.7529, 0.8784}, "the default theme's subtitle text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.KEY_BINDING, {0.102, 0.1255, 0.2745}, "the default theme's key binding text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.PICKED, {0.1412, 0.0941, 0.2824}, "the default theme's picked text color")
local unknownTextColorOk, unknownTextColorResult = pcall(Theme.getTextColor, "caption")
local unknownTextColorError = tostring(unknownTextColorResult)
assert(not unknownTextColorOk and unknownTextColorError:find("caption", 1, true),
       "asking for a text color themes don't have should name it, got: " .. unknownTextColorError)
for _, name in pairs(TEXT_COLOR_NAMES) do
  assert(unknownTextColorError:find(name, 1, true),
         "asking for a text color themes don't have should name the ones they have, got: " .. unknownTextColorError)
end

-- A theme's own text color replaces the default theme's, in the table a label already holds, and a color it leaves out is the
-- default theme's
local dimmedBeforeTheThemeIsCurrent = Theme.getTextColor(TEXT_COLOR_NAMES.DIMMED)
local ownTextColors = Theme(Theme.themeDirectoryPath .. "OwnTextColors", "OwnTextColors")
assert(ownTextColors:validate())
ownTextColors:load()
ownTextColors:applyTextColors()
assert(Theme.getTextColor(TEXT_COLOR_NAMES.DIMMED) == dimmedBeforeTheThemeIsCurrent, "a text color should stay the same table")
assertCurrentTextColor(TEXT_COLOR_NAMES.DIMMED, {0.2, 0.3, 0.4}, "the theme's own dimmed text color")
assertCurrentTextColor(TEXT_COLOR_NAMES.NORMAL, {1, 1, 1}, "a text color the theme leaves out")
recursiveRemoveDirectory(Theme.themeDirectoryPath .. ownTextColors.name)
GAME.theme:applyTextColors()

-- A theme can't be used if its config gives a text color themes don't have, or one that isn't three numbers
local unknownTextColorReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "textColors": {"caption": [1, 0, 0]}}')
assert(unknownTextColorReason and unknownTextColorReason:find("caption", 1, true)
       and unknownTextColorReason:find("accent, complete, dimmed", 1, true),
       "a text color themes don't have should be named with the ones they have, got: " .. tostring(unknownTextColorReason))
local twoNumbersReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "textColors": {"accent": [1, 0.5]}}')
assert(twoNumbersReason and twoNumbersReason:find("accent", 1, true),
       "a text color of two numbers should be named, got: " .. tostring(twoNumbersReason))
local wordReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "textColors": {"highlighted": "yellow"}}')
assert(wordReason and wordReason:find("highlighted", 1, true), "a text color written as a word should be named, got: " .. tostring(wordReason))
local textColorsNotByNameReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "textColors": "white"}')
assert(textColorsNotByNameReason and textColorsNotByNameReason:find("textColors", 1, true),
       "text colors that aren't colors by name should make the theme invalid, got: " .. tostring(textColorsNotByNameReason))

local function assertTeamColor(theme, teamNumber, expected)
  local color = theme:getTeamColor(teamNumber)
  assert(color[1] == expected[1] and color[2] == expected[2] and color[3] == expected[3],
         "team " .. teamNumber .. " has the color " .. table.concat(color, " "))
end

-- A theme's own team colors replace the default theme's, and a team after them has the default color
local function aThemesOwnTeamColorsAreUsed()
  local path = Theme.themeDirectoryPath .. "OwnTeamColors"
  love.filesystem.createDirectory(path)
  love.filesystem.write(path .. "/config.json", '{"version": 4, "id": "OwnTeamColors", "teamColors": [[0.1, 0.2, 0.3]]}')
  local theme = Theme(path, "OwnTeamColors")
  assert(theme:validate())
  theme:json_init()
  assertTeamColor(theme, 1, {0.1, 0.2, 0.3})
  assertTeamColor(theme, 2, {1, 1, 1})
  recursiveRemoveDirectory(path)
end

local function theDefaultThemeColorsFourTeams()
  local theme = Theme(Theme.defaultThemeDirectoryPath, "DefaultTeamColors")
  for i = 1, 4 do
    local color = theme:getTeamColor(i)
    assert(color[1] < 1 or color[2] < 1 or color[3] < 1, "team " .. i .. " is white")
  end
  assertTeamColor(theme, 5, {1, 1, 1})
  assertTeamColor(theme, 99, {1, 1, 1})
end

aThemesOwnTeamColorsAreUsed()
theDefaultThemeColorsFourTeams()

local shortTeamColorReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "teamColors": [[1, 0, 0], [1, 0]]}')
assert(shortTeamColorReason and shortTeamColorReason:find("color 2 of its teamColors", 1, true), tostring(shortTeamColorReason))
local teamColorsNotAListReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "teamColors": "red"}')
assert(teamColorsNotAListReason and teamColorsNotAListReason:find("teamColors", 1, true), tostring(teamColorsNotAListReason))
local wordAsDefaultReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "defaultTeamColor": "white"}')
assert(wordAsDefaultReason and wordAsDefaultReason:find("defaultTeamColor", 1, true), tostring(wordAsDefaultReason))

local twoProblemsReason = reasonConfigIsInvalid('{"version": 4, "id": "ConfigCheck", "fonts": {"title": "fonts/Own.ttf", ' ..
                                                '"body": "fonts/Missing.ttf"}, "textColors": {"caption": [1, 0, 0]}}')
assert(twoProblemsReason and twoProblemsReason:find("title", 1, true) and twoProblemsReason:find("fonts/Missing.ttf", 1, true)
       and twoProblemsReason:find("caption", 1, true),
       "every font and text color problem should be given, got: " .. tostring(twoProblemsReason))

-- A UI style file that isn't JSON is named with why, without the place in the game's code that found it
local function aUIStyleFileThatIsNotJSONIsNamedWithWhy()
  local path = Theme.themeDirectoryPath .. "ConfigCheck"
  love.filesystem.createDirectory(path .. "/UIStyles")
  love.filesystem.write(path .. "/config.json", '{"version": 4, "id": "ConfigCheck"}')
  love.filesystem.write(path .. "/UIStyles/Button.json", '{"drawables": [')
  local isValid, reason = Theme(path, "ConfigCheck"):validate()
  recursiveRemoveDirectory(path)
  assert(not isValid, "a UI style file that isn't JSON should make the theme invalid")
  assert(reason:find("UIStyles/Button.json isn't valid JSON", 1, true), "the reason should say the file isn't JSON, got: " .. reason)
  assert(not reason:find(".lua:", 1, true), "the reason shouldn't name a place in the game's code, got: " .. reason)
end
aUIStyleFileThatIsNotJSONIsNamedWithWhy()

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

-- A theme's own league pictures file lays out the leagues it gives, and the default theme's the others
local function aThemesOwnLeaguePicturesFileLaysOutItsLeagues()
  local path = Theme.themeDirectoryPath .. "ConfigCheck"
  love.filesystem.createDirectory(path .. "/menu/leagues")
  love.filesystem.write(path .. "/config.json", '{"version": 4, "id": "ConfigCheck"}')
  love.filesystem.write(path .. "/" .. Theme.LEAGUE_PICTURES_FILE,
                        '{"Gold": {"circleMiddle": [0.25, 0.75], "textColors": {"top": [1, 0.9, 0.8], "bottom": [0.7, 0.6, 0.5], ' ..
                        '"outline": [0.1, 0.2, 0.3]}}}')
  local theme = Theme(path, "ConfigCheck")
  local isValid = theme:validate()
  local gold, silver = theme:getLeaguePictureLayout("Gold"), theme:getLeaguePictureLayout("Silver")
  recursiveRemoveDirectory(path)
  assert(isValid, "a theme with a league pictures file of each league's circleMiddle and textColors should be valid")
  assert(gold.circleMiddle[1] == 0.25 and gold.circleMiddle[2] == 0.75 and gold.textColors.top[2] == 0.9
         and gold.textColors.bottom[1] == 0.7 and gold.textColors.outline[3] == 0.3,
         "the theme's own layout of Gold's picture should be used")
  local defaultSilver = defaultTheme:getLeaguePictureLayout("Silver")
  assert(silver.circleMiddle[2] == defaultSilver.circleMiddle[2]
         and silver.textColors.outline[1] == defaultSilver.textColors.outline[1],
         "the default theme's layout of Silver's picture should be used")
  assert(theme:getLeaguePictureLayout("Bismuth") == nil, "a league no theme lays out should have no layout")
end
aThemesOwnLeaguePicturesFileLaysOutItsLeagues()

-- A league no theme has a picture for, such as one a server's own ladder names, has no picture rather than stopping the game
local function aLeagueWithoutAPictureHasNone()
  assert(defaultTheme:loadLeaguePicture("Bismuth") == nil, "a league no theme has a picture for should have none")
  assert(defaultTheme:loadLeaguePicture("Gold") ~= nil, "the default theme's league should have its picture")
end
aLeagueWithoutAPictureHasNone()

-- A theme can't be used if its league pictures file gives a league something other than a layout, which is named rather than
-- stopping the game
local function aLeaguePicturesFileWithANumberForALeagueIsNamed()
  local path = Theme.themeDirectoryPath .. "ConfigCheck"
  love.filesystem.createDirectory(path .. "/menu/leagues")
  love.filesystem.write(path .. "/config.json", '{"version": 4, "id": "ConfigCheck"}')
  love.filesystem.write(path .. "/" .. Theme.LEAGUE_PICTURES_FILE, '{"Gold": 5}')
  local isValid, reason = Theme(path, "ConfigCheck"):validate()
  recursiveRemoveDirectory(path)
  assert(not isValid and reason:find("Gold", 1, true), "a league given a number should be named, got: " .. tostring(reason))
end
aLeaguePicturesFileWithANumberForALeagueIsNamed()

-- A theme can't be used if its league pictures file gives a league without a circleMiddle of two numbers and textColors of three
-- numbers each
local function aLeaguePicturesFileWithoutAColorIsNamed()
  local path = Theme.themeDirectoryPath .. "ConfigCheck"
  love.filesystem.createDirectory(path .. "/menu/leagues")
  love.filesystem.write(path .. "/config.json", '{"version": 4, "id": "ConfigCheck"}')
  love.filesystem.write(path .. "/" .. Theme.LEAGUE_PICTURES_FILE,
                        '{"Gold": {"circleMiddle": [0.5, 0.5], "textColors": {"top": [1, 1, 1], "bottom": [0.5, 0.5, 0.5]}}}')
  local isValid, reason = Theme(path, "ConfigCheck"):validate()
  recursiveRemoveDirectory(path)
  assert(not isValid and reason:find("Gold", 1, true), "a league without an outline color should be named, got: " .. tostring(reason))
end
aLeaguePicturesFileWithoutAColorIsNamed()

-- A kind of controller without an icon of its own, or whose kind isn't known, has the generic controller's icon
local function aControllerWithoutItsOwnIconHasTheGenericOne()
  local genericIcon = defaultTheme:getSpecificInputIcon("controller", "generic")
  assert(genericIcon ~= nil, "the default theme should have a generic controller icon")
  assert(defaultTheme:getSpecificInputIcon("controller", "dreamcast") == genericIcon,
         "a kind of controller without an icon should have the generic one")
  assert(defaultTheme:getSpecificInputIcon("controller") == genericIcon, "a controller of no known kind should have the generic icon")
end
aControllerWithoutItsOwnIconHasTheGenericOne()
