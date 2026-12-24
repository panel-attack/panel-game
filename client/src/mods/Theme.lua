local consts = require("common.engine.consts")
local class = require("common.lib.class")
local logger = require("common.lib.logger")
local fileUtils = require("client.src.FileUtils")
local levelPresets = require("common.data.LevelPresets")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local ImageContainer = require("client.src.ui.ImageContainer")
local Layout = require("client.src.ui.Layout")
local Music = require("client.src.music.Music")
local tableUtils = require("common.lib.tableUtils")
local SoundController = require("client.src.music.SoundController")
local UpdatingImage = require("client.src.graphics.UpdatingImage")
local ModLoader = require("client.src.mods.ModLoader")
local UIStyle = require("client.src.ui.UIStyle")

local MAX_SUPPORTED_PLAYERS = 2

-- from https://en.wikipedia.org/wiki/ISO_3166-1_alpha-2
local flags = {
  "cn", -- China
  "de", -- Germany
  "es", -- Spain
  "fr", -- France
  "gb", -- United Kingdom of Great Britain and Northern Ireland
  "in", -- India
  "it", -- Italy
  "jp", -- Japan
  "pt", -- Portugal
  "us" -- United States of America
}

-- Represents the current styles and images to apply to the game UI
---@class Theme
---@field path string
---@field name string the theme's folder name
---@field id string the theme's id, which the game looks it up by: the one its config names, or its folder name for a config of a
---version before ownId
---@field version ThemeVersion
---@field images table
---@field fontMaps table<string, PixelFontMap | PixelFontMap[]>
---@field sounds table<string, (love.Source | table)>
---@field musics table<string, Music>
---@field fontFiles table<ThemeFontName, string> the theme's own font files by font name, relative to its folder
---@field fontPathsByLanguage table<string, table<ThemeFontName, {fontPath: string, fallbackPaths: string[]}>> see getFontPathWithFallbacks
---@field textColors table<ThemeTextColorName, number[]> the theme's own text colors by name, each red, green and blue from 0 to 1
---@field defaultStage Stage
---@field colors table<string, number[]> color palette where each value is an RGBA array of four numbers (0-1 range)
---@field menuImages table<string, love.Texture> the menu images loadMenuImage loaded by path, each loaded once until the theme
---loads its graphics again
---@field leaguesWithoutPictures table<string, true> the names of the leagues loadLeaguePicture found no picture for, until the
---theme loads its graphics again
---@field uiStyleFiles table<string, UIStyleFile> the UI style files the theme read by name, each the first time an element asked
---for it while the theme was current, see Theme:getUIStyleFile
---@field leaguePictureLayouts table<string, LeaguePictureLayout>? the theme's own league picture layouts by league name, read the
--- first time one is asked for, see Theme:getLeaguePictureLayout
Theme =
  class(
---@param self Theme
  function(self, fullPath, foldername)
    self.path = fullPath
    self.name = foldername
    self.id = foldername
    self.version = Theme.THEME_VERSIONS.original
    self.images = {}
    self.menuImages = {}
    self.leaguesWithoutPictures = {}
    self.fontMaps = {}
    self.sounds = {}
    self.musics = {}
    self.fontFiles = {}
    self.fontPathsByLanguage = {}
    self.textColors = {}

    self.uiStyleFiles = {}

    self.colors = {
      activeBackgroundColor = {0.24, 0.21, 0.2, 1},
      darkTransparentBackgroundColor = {0, 0, 0, 0.65},
      inputSlotDefaultBackgroundColor = {0.13, 0.16, 0.31, 1},
      inputSlotDefaultBorderColor = {0.3, 0.33, 0.48, 1},
      inputSlotSelectedBackgroundColor = {0.36, 0.3, 0.2, 1},
      inputSlotSelectedBorderColor = {0.839, 0.659, 0.235, 1},
    }
  end
)

---@enum ThemeVersion
Theme.THEME_VERSIONS = { original = 1, two = 2, fixedOffsets = 3, ownId = 4, current = 4}

Theme.TYPE = "theme"
-- name of the top level save directory for mods of this type
Theme.SAVE_DIR = "themes"

-- Returns a list of keys and their type allowed in theme config files
function Theme:configurableKeys() 
  local result = {}

  result["version"] = "number"
  result["matchtypeLabel_Pos"] = "table"
  result["matchtypeLabel_Scale"] = "number"
  result["timeLabel_Pos"] = "table"
  result["timeLabel_Scale"] = "number"
  result["time_Pos"] = "table"
  result["time_Scale"] = "number"
  result["moveLabel_Pos"] = "table"
  result["moveLabel_Scale"] = "number"
  result["move_Pos"] = "table"
  result["move_Scale"] = "number"
  result["scoreLabel_Pos"] = "table"
  result["scoreLabel_Scale"] = "number"
  result["score_Pos"] = "table"
  result["score_Scale"] = "number"
  result["speedLabel_Pos"] = "table"
  result["speedLabel_Scale"] = "number"
  result["speed_Pos"] = "table"
  result["speed_Scale"] = "number"
  result["levelLabel_Pos"] = "table"
  result["levelLabel_Scale"] = "number"
  result["level_Pos"] = "table"
  result["level_Scale"] = "number"
  result["winLabel_Pos"] = "table"
  result["winLabel_Scale"] = "number"
  result["win_Pos"] = "table"
  result["win_Scale"] = "number"
  result["name_Pos"] = "table"
  result["name_Font_Size"] = "number"
  result["ratingLabel_Pos"] = "table"
  result["ratingLabel_Scale"] = "number"
  result["rating_Pos"] = "table"
  result["rating_Scale"] = "number"
  result["spectators_Pos"] = "table"
  result["healthbar_frame_Pos"] = "table"
  result["healthbar_frame_Scale"] = "number"
  result["healthbar_Pos"] = "table"
  result["healthbar_Scale"] = "number"
  result["healthbar_Rotate"] = "number"
  result["multibar_Pos"] = "table"
  result["multibar_Scale"] = "number"
  result["multibar_is_absolute"] = "boolean"
  result["multibar_LeftoverTime_Pos"] = "table"
  result["multibar_LeftoverTime_Decimals"] = "number"
  result["bg_title_speed_x"] = "number"
  result["bg_title_speed_y"] = "number"
  result["bg_main_speed_x"] = "number"
  result["bg_main_speed_y"] = "number"
  result["bg_select_screen_speed_x"] = "number"
  result["bg_select_screen_speed_y"] = "number"
  result["bg_readme_speed_x"] = "number"
  result["bg_readme_speed_y"] = "number"
  result["bg_title_is_tiled"] = "boolean"
  result["bg_main_is_tiled"] = "boolean"
  result["bg_select_screen_is_tiled"] = "boolean"
  result["bg_readme_is_tiled"] = "boolean"
  result["gameover_text_Pos"] = "table"

  return result
end

function Theme:loadVersion1DefaultValues()
  -- Version 1 values
  -- All of the default values below are legacy "version 1" values, the modern values are are loaded from the default theme config file
  -- Old themes inherit these values if they do not specify a version.
  self.matchtypeLabel_Pos = {-40, -30}
  self.matchtypeLabel_Scale = 3
  self.timeLabel_Pos = {-4, 2}
  self.timeLabel_Scale = 2
  self.time_Pos = {26, 26} -- the position of the timer
  self.time_Scale = 2 -- the scale size of the timer
  self.name_Pos = {20, -30}
  self.name_Font_Size = 12
  self.moveLabel_Pos = {468, 170}
  self.moveLabel_Scale = 2
  self.move_Pos = {40, 34} -- the position of the move
  self.move_Scale = 1 -- the scale size of the move
  self.scoreLabel_Pos = {104, 25}
  self.scoreLabel_Scale = 2
  self.score_Pos = {116, 32} -- the position of the score
  self.score_Scale = 1.5 -- the scale size of the score
  self.speedLabel_Pos = {106, 42}
  self.speedLabel_Scale = 2
  self.speed_Pos = {116, 48} -- the position of the speed
  self.speed_Scale = 1.35 -- the scale size of the speed
  self.levelLabel_Pos = {104, 58}
  self.levelLabel_Scale = 2
  self.level_Pos = {112, 66} -- the position of the level
  self.level_Scale = 1 -- the scale size of the level
  self.winLabel_Pos = {10, 190}
  self.winLabel_Scale = 2
  self.win_Pos = {40, 220}
  self.win_Scale = 2
  self.ratingLabel_Pos = {5, 140}
  self.ratingLabel_Scale = 2
  self.rating_Pos = {38, 160}
  self.rating_Scale = 1
  self.spectators_Pos = {547, 460}
  self.healthbar_frame_Pos = {-17, -4}
  self.healthbar_frame_Scale = 3
  self.healthbar_Pos = {-13, 148} -- the position of the healthbar
  self.healthbar_Scale = 1 -- the scale size of the healthbar
  self.healthbar_Rotate = 0
  self.multibar_Pos = {-13, 96}
  self.multibar_Scale = 1
  self.multibar_is_absolute = false
  self.bg_title_is_tiled = false
  self.bg_title_speed_x = 0
  self.bg_title_speed_y = 0
  self.bg_main_is_tiled = false -- if the image should tile (default is stretch)
  self.bg_main_speed_x = 0
  self.bg_main_speed_y = 0
  self.bg_select_screen_is_tiled = false -- if the image should tile (default is stretch)
  self.bg_select_screen_speed_x = 0
  self.bg_select_screen_speed_y = 0
  self.bg_readme_is_tiled = false -- if the image should tile (default is stretch)
  self.bg_readme_speed_x = 0
  self.bg_readme_speed_y = 0
end

function Theme:loadVersion2DefaultValues()
  -- Version 2 values
  -- All of the default values below are legacy "version 2" values, the modern values are are loaded from the default theme config file
  self.timeLabel_Pos = {-4, 2}
  self.time_Pos = {26, 26} -- the position of the timer
  self.name_Pos = {20, -30}
  self.name_Font_Size = 12
  self.scoreLabel_Pos = {104, 25}
  self.score_Pos = {116, 34} -- the position of the score
  self.speedLabel_Pos = {104, 42}
  self.speed_Pos = {116, 50} -- the position of the speed
  self.levelLabel_Scale = 1
  self.levelLabel_Pos = {105, 58}
  self.level_Pos = {112, 66} -- the position of the level
  self.level_Scale = 1 -- the scale size of the level
  self.ratingLabel_Pos = {0, 140}
  self.rating_Pos = {38, 162}
  self.spectators_Pos = {547, 460}
  self.winLabel_Pos = {10, 190}
  self.win_Pos = {40, 212}
  self.moveLabel_Scale = 1
  self.moveLabel_Pos = {468, 170}
  self.move_Scale = 1 -- the scale size of the move
  self.move_Pos = {40, 34} -- the position of the move
  self.healthbar_frame_Pos = {-17, -4}
end

function Theme:loadVersion3DefaultValues()
    self.version = 3
    self.matchtypeLabel_Scale = 1
    self.matchtypeLabel_Pos = {640, 60}
    self.timeLabel_Scale = 1
    self.timeLabel_Pos = {640, -126}
    self.time_Scale = 0.70
    self.time_Pos = {640, 8}
    self.spectators_Pos = {546, 460}
    self.name_Pos = {184, -108}
    self.name_Font_Size = 20
    self.levelLabel_Scale = 1
    self.levelLabel_Pos = {318, 0}
    self.level_Scale = 1
    self.level_Pos = {340, 24}
    self.moveLabel_Scale = 1
    self.moveLabel_Pos = {312, 60}
    self.move_Scale = 1
    self.move_Pos = {355, 86}
    self.scoreLabel_Scale = 1
    self.scoreLabel_Pos = {316, 64}
    self.score_Scale = 0.5
    self.score_Pos = {355, 88}
    self.speedLabel_Scale = 1
    self.speedLabel_Pos = {316, 122}
    self.speed_Scale = 0.5
    self.speed_Pos = {355, 146}
    self.ratingLabel_Scale = 1
    self.ratingLabel_Pos = {310, 180}
    self.rating_Scale = 0.5
    self.rating_Pos = {355, 206}
    self.winLabel_Scale = 1
    self.winLabel_Pos = {318, -246}
    self.win_Scale = 0.75
    self.win_Pos = {260, -112}
    self.gameover_text_Pos = {640, 60}
    self.healthbar_frame_Pos = {-51, -12}
    self.healthbar_frame_Scale = 1
    self.healthbar_Pos = {-39, 68}
    self.healthbar_Scale = 0.33
    self.healthbar_Rotate = 0
    self.multibar_Pos = {-12, 589} -- edit to {-39, 288} for relative multibar
    self.multibar_Scale = 1
    self.multibar_LeftoverTime_Pos = {-19, 5}
    self.multibar_LeftoverTime_Decimals = 0
    self.multibar_is_absolute = true
    self.bg_title_is_tiled = false
    self.bg_title_speed_x = 0
    self.bg_title_speed_y = 0
    self.bg_main_is_tiled = false
    self.bg_main_speed_x = 0
    self.bg_main_speed_y = 0
    self.bg_select_screen_is_tiled = false
    self.bg_select_screen_speed_x = 0
    self.bg_select_screen_speed_y = 0
    self.bg_readme_is_tiled = false
    self.bg_readme_speed_x = 0
    self.bg_readme_speed_y = 0
end

function Theme:loadDefaultConfig()
  self:loadVersion3DefaultValues()
end

Theme.themeDirectoryPath = THEME_DIRECTORY_PATH or "themes/"
Theme.defaultThemeDirectoryPath = "client/assets/themes/" .. consts.DEFAULT_THEME_DIRECTORY
-- the folder inside a theme holding its animation files
Theme.SCENES_FOLDER = "scenes"
-- the animation file the title screen draws on top of the title image, each only if the theme has it
Theme.TITLE_SCENE_FILE = "TitleScreen.json"
-- the animation file the main menu draws in place of the main menu image, if the theme has it
Theme.MAIN_MENU_SCENE_FILE = "MainMenu.json"

-- Returns the theme's own image of the name, nil when it has none
---@param name string
---@param expectedWidth number? the width the image is drawn at on the 1x canvas
---@param expectedHeight number? the height the image is drawn at on the 1x canvas
---@return love.Texture?
function Theme:loadOwnImage(name, expectedWidth, expectedHeight)
  return GraphicsUtil.loadImageFromSupportedExtensions(self.path .. "/" .. name, expectedWidth, expectedHeight)
end

-- Returns the theme's own image of the name, or else the default theme's, nil when neither has one
---@param name string
---@param expectedWidth number? the width the image is drawn at on the 1x canvas
---@param expectedHeight number? the height the image is drawn at on the 1x canvas
---@return love.Texture?
function Theme:loadOptionalImage(name, expectedWidth, expectedHeight)
  return self:loadOwnImage(name, expectedWidth, expectedHeight) or
    GraphicsUtil.loadImageFromSupportedExtensions(Theme.defaultThemeDirectoryPath .. "/" .. name, expectedWidth, expectedHeight)
end

-- Returns the theme's own image of the name, or else the default theme's, which has to have it
---@param name string
---@param expectedWidth number? the width the image is drawn at on the 1x canvas
---@param expectedHeight number? the height the image is drawn at on the 1x canvas
---@return love.Texture
function Theme:load_theme_img(name, expectedWidth, expectedHeight)
  local image = self:loadOptionalImage(name, expectedWidth, expectedHeight)
  if not image then
    error("Neither the theme nor the default theme has the image " .. name)
  end
  return image
end

-- Returns the names in alphabetical order separated by commas, for naming in an error all the names of a kind themes have
---@param names table<string, string> such as Theme.TEXT_COLOR_NAMES
---@return string
local function joinNamesAlphabetically(names)
  local sortedNames = {}
  for _, name in pairs(names) do
    sortedNames[#sortedNames + 1] = name
  end
  table.sort(sortedNames)
  return table.concat(sortedNames, ", ")
end

-- The fonts a theme names in its config for text to be written in
---@enum ThemeFontName
Theme.FONT_NAMES = {
  HEADING = "heading",
  BODY = "body",
  STRONG = "strong",
}

-- Adds to the problems each way the fonts of the theme's config aren't files the theme has by the name of a font themes have
---@param configFonts any the fonts of the theme's config
---@param problems string[]
function Theme:addFontProblems(configFonts, problems)
  if configFonts == nil then
    return
  end
  local configPath = self.path .. "/config.json"
  if type(configFonts) ~= "table" then
    problems[#problems + 1] = configPath .. " needs its fonts as the file of each font by name"
    return
  end
  local fontNames = tableUtils.getKeys(configFonts)
  table.sort(fontNames)
  for _, fontName in ipairs(fontNames) do
    local file = configFonts[fontName]
    if not tableUtils.contains(Theme.FONT_NAMES, fontName) then
      problems[#problems + 1] = configPath .. " names a font " .. tostring(fontName) .. ", which themes don't have. Their fonts are: "
        .. joinNamesAlphabetically(Theme.FONT_NAMES)
    elseif type(file) ~= "string" or not fileUtils.exists(self.path .. "/" .. file) then
      problems[#problems + 1] = configPath .. " names the file " .. tostring(file) .. " for its " .. fontName ..
        " font, which the theme doesn't have"
    end
  end
end

-- the default theme's config, read when first needed for the fonts and text colors a theme has none of its own of
---@type table?
local defaultThemeConfig

-- Returns the default theme's config. The game ships the default theme and validated it at boot, so it errors if the config can't
-- be read.
---@return table
local function getDefaultThemeConfig()
  if not defaultThemeConfig then
    local configPath = Theme.defaultThemeDirectoryPath .. "/config.json"
    defaultThemeConfig = fileUtils.readJsonFile(configPath)
    if not defaultThemeConfig then
      error("The default theme's config " .. configPath .. " can't be read")
    end
  end
  return defaultThemeConfig
end

-- Returns the font file of the font name: the theme's own if it has one, else the default theme's
---@param fontName ThemeFontName
---@return string
function Theme:getFontPath(fontName)
  local file = self.fontFiles[fontName]
  if file then
    return self.path .. "/" .. file
  end
  local defaultThemeFontFiles = getDefaultThemeConfig().fonts
  file = defaultThemeFontFiles and defaultThemeFontFiles[fontName]
  if not file then
    error("Themes have no font " .. tostring(fontName) .. ", their fonts are: " .. joinNamesAlphabetically(Theme.FONT_NAMES))
  end
  return Theme.defaultThemeDirectoryPath .. "/" .. file
end

-- Returns the font file the font name is written with in the language, and the files the letters it lacks come from.
-- A language whose script needs its own font is written with that, then the named font, then the other scripts' fonts.
-- Worked out once per language and font name, so the fallback list is the same table each time.
---@param fontName ThemeFontName
---@param language string
---@return string fontPath
---@return string[] fallbackPaths
function Theme:getFontPathWithFallbacks(fontName, language)
  local byFontName = self.fontPathsByLanguage[language]
  if not byFontName then
    byFontName = {}
    self.fontPathsByLanguage[language] = byFontName
  end
  local paths = byFontName[fontName]
  if not paths then
    local namedFontPath = self:getFontPath(fontName)
    local languageFont = Localization.languageCodeToFontData[language]
    local fontPath = languageFont and languageFont.fontPath or namedFontPath
    local fallbackPaths = {}
    if fontPath ~= namedFontPath then
      fallbackPaths[1] = namedFontPath
    end
    for _, code in ipairs(tableUtils.getKeys(Localization.languageCodeToFontData)) do
      local scriptFontPath = Localization.languageCodeToFontData[code].fontPath
      if scriptFontPath and scriptFontPath ~= fontPath then
        fallbackPaths[#fallbackPaths + 1] = scriptFontPath
      end
    end
    paths = {fontPath = fontPath, fallbackPaths = fallbackPaths}
    byFontName[fontName] = paths
  end
  return paths.fontPath, paths.fallbackPaths
end

-- Makes the theme's body font in the current language the global font, which text that doesn't choose a font is written in,
-- at the language's size
---@param dpiScale number? the canvas scale fonts are drawn at, the current one if not given
function Theme:applyGlobalFont(dpiScale)
  local language = Localization:get_language()
  local fontPath, fallbackPaths = self:getFontPathWithFallbacks(Theme.FONT_NAMES.BODY, language)
  GraphicsUtil.setGlobalFont(fontPath, fallbackPaths, Localization.languageCodeToFontData[language].fontSize, dpiScale)
end

-- Returns the font of the font name at the size for the current language, with the letters it lacks, such as a name in
-- another script, taken from the other fonts
---@param fontName ThemeFontName
---@param size integer
---@return love.Font
function Theme:getFont(fontName, size)
  local fontPath, fallbackPaths = self:getFontPathWithFallbacks(fontName, Localization:get_language())
  return GraphicsUtil.getFontWithFallbacks(fontPath, fallbackPaths, size)
end

-- The text colors a theme gives in its config, named by the role of the text written in them
---@enum ThemeTextColorName
Theme.TEXT_COLOR_NAMES = {
  NORMAL = "normal",
  DIMMED = "dimmed",
  HIGHLIGHTED = "highlighted",
  ACCENT = "accent",
  OBJECTIVE = "objective",
  COMPLETE = "complete",
  -- the title, and the icon, of the menu row the selection is on
  SELECTED = "selected",
  SUBTITLE = "subtitle",
  -- the key a key binding row binds, written on its light pill
  KEY_BINDING = "keyBinding",
  -- the name of a button group's picked choice, written on its fill
  PICKED = "picked",
}

-- Adds to the problems each way the textColors of the theme's config aren't three numbers by the name of a text color themes have
---@param configTextColors any the textColors of the theme's config
---@param problems string[]
function Theme:addTextColorProblems(configTextColors, problems)
  if configTextColors == nil then
    return
  end
  local configPath = self.path .. "/config.json"
  if type(configTextColors) ~= "table" then
    problems[#problems + 1] = configPath .. " needs its textColors as the red, green and blue of each text color by name"
    return
  end
  local names = tableUtils.getKeys(configTextColors)
  table.sort(names)
  for _, name in ipairs(names) do
    if not tableUtils.contains(Theme.TEXT_COLOR_NAMES, name) then
      problems[#problems + 1] = configPath .. " gives a text color " .. tostring(name) ..
        ", which themes don't have. Their text colors are: " .. joinNamesAlphabetically(Theme.TEXT_COLOR_NAMES)
    elseif not tableUtils.isNumbers(configTextColors[name], 3) then
      problems[#problems + 1] = configPath .. " needs three numbers from 0 to 1 for its " .. name ..
        " text color: its red, green and blue"
    end
  end
end

-- Returns the default theme's text color of the name
---@param name ThemeTextColorName
---@return number[]
local function getDefaultThemeTextColor(name)
  if not tableUtils.contains(Theme.TEXT_COLOR_NAMES, name) then
    error("Themes have no text color " .. tostring(name) .. ", their text colors are: " .. joinNamesAlphabetically(Theme.TEXT_COLOR_NAMES))
  end
  local defaultThemeTextColors = getDefaultThemeConfig().textColors
  local color = defaultThemeTextColors and defaultThemeTextColors[name]
  if not tableUtils.isNumbers(color, 3) then
    error("The default theme needs three numbers for its " .. name .. " text color")
  end
  return color
end

-- The current theme's text colors by name. A label keeps the table of its color, so the theme that becomes current
-- writes its colors into these same tables, see applyTextColors, and the labels made before it are drawn in them.
---@type table<ThemeTextColorName, number[]>
local currentTextColors = {}

-- Returns the current theme's text color of the name, which is the default theme's until a theme is current. It is the
-- same table every time, taking the color of each theme that becomes current.
---@param name ThemeTextColorName one of Theme.TEXT_COLOR_NAMES
---@return number[] color its red, green and blue from 0 to 1
function Theme.getTextColor(name)
  local color = currentTextColors[name]
  if not color then
    local defaultColor = getDefaultThemeTextColor(name)
    color = {defaultColor[1], defaultColor[2], defaultColor[3]}
    currentTextColors[name] = color
  end
  return color
end

-- Makes the theme's text colors the current ones: its own, and the default theme's for those it has none of. For the
-- theme that becomes the current theme.
function Theme:applyTextColors()
  for _, name in pairs(Theme.TEXT_COLOR_NAMES) do
    local themeColor = self.textColors[name] or getDefaultThemeTextColor(name)
    local color = Theme.getTextColor(name)
    color[1], color[2], color[3] = themeColor[1], themeColor[2], themeColor[3]
  end
end

-- Returns the first font file in the theme's folder by name, nil when it has none
---@return string? file the file's name in the theme's folder
function Theme:findFolderFontFile()
  local fontFiles = {}
  for _, file in ipairs(fileUtils.getFilteredDirectoryItems(self.path, "file")) do
    local lowerCaseFile = file:lower()
    if lowerCaseFile:match("%.ttf$") or lowerCaseFile:match("%.otf$") then
      fontFiles[#fontFiles + 1] = file
    end
  end
  table.sort(fontFiles)
  return fontFiles[1]
end

-- Saves the first font file in the theme's folder to its config as each of its fonts when the config names none, leaving out
-- the font_size that sized it, so the theme's maker can change each font there
---@param configData table the theme's config as read from its file
function Theme:saveFolderFontInConfig(configData)
  if configData.fonts ~= nil then
    return
  end
  local file = self:findFolderFontFile()
  if not file then
    return
  end
  local fonts = {}
  for _, fontName in pairs(Theme.FONT_NAMES) do
    fonts[fontName] = file
  end
  configData.fonts = fonts
  configData.font_size = nil
  self.fontFiles = fonts
  self.fontPathsByLanguage = {}
  fileUtils.writeJson(self.path, "config.json", configData, {indent = true, pretty = true})
  logger.info("The theme " .. self.name .. " is written in the font file " .. file .. " in its folder, now named in its config's fonts")
end

-- Returns the theme's image of the path in its menu folder, or else the default theme's, such as "icons/endless"
---@param path string the image's path in the menu folder without its extension
---@return love.Texture
function Theme:loadMenuImage(path)
  local image = self.menuImages[path]
  if not image then
    image = self:load_theme_img("menu/" .. path)
    self.menuImages[path] = image
  end
  return image
end

function Theme:loadMenuGraphics()
  self.images.bg_main = UpdatingImage(self:load_theme_img("background/main"), self.bg_main_is_tiled, self.bg_main_speed_x, self.bg_main_speed_y, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)

  local titleImage = self:loadOwnImage("background/title")
  if titleImage then
    self.images.bg_title = UpdatingImage(titleImage, self.bg_title_is_tiled, self.bg_title_speed_x, self.bg_title_speed_y, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  end

  self.images.bg_select_screen = UpdatingImage(self:load_theme_img("background/select_screen"), self.bg_select_screen_is_tiled, self.bg_select_screen_speed_x, self.bg_select_screen_speed_y, consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
  self.images.IMG_bug = self:load_theme_img("bug")
  self.images.IMG_connectionWarning = self:load_theme_img("connectionWarning")
  self.images.edit = self:load_theme_img("edit")
  self.images.hint = self:load_theme_img("hint")
  self.images.complete = self:load_theme_img("complete")
  self.images.partial = self:load_theme_img("partial")
end

---@param theme Theme
---@return table<integer, love.Texture[]>
local function loadGridCursors(theme)
  local gridCursors = {}
  theme.images.IMG_char_sel_cursors = {}
  for playerNumber = 1, MAX_SUPPORTED_PLAYERS do
    gridCursors[playerNumber] = {}
    for position_num = 1, 2 do
      gridCursors[playerNumber][position_num] = theme:load_theme_img("p" .. playerNumber .. "_select_screen_cursor" .. position_num)
    end
  end

  theme.images.IMG_char_sel_cursors = gridCursors

  return theme.images.IMG_char_sel_cursors
end

---@return love.Texture[]
local function loadPlayerNumberIcons(theme)
  local icons = {}
  for playerNumber = 1, MAX_SUPPORTED_PLAYERS do
    icons[playerNumber] = theme:load_theme_img("p" .. playerNumber)
  end

  theme.images.IMG_players = icons

  return theme.images.IMG_players
end

local function loadInputPromptIcons(theme)
  local icons = {}

  icons.keyboard = theme:load_theme_img("input/keyboard")
  icons.touch = theme:load_theme_img("input/touch")
  icons.mouse = theme:load_theme_img("input/mouse")

  icons.controller_variants = {}
  icons.controller_variants.generic = theme:load_theme_img("input/controller_generic")
  icons.controller_variants.playstation1 = theme:load_theme_img("input/controller_playstation1")
  icons.controller_variants.playstation2 = theme:load_theme_img("input/controller_playstation2")
  icons.controller_variants.playstation3 = theme:load_theme_img("input/controller_playstation3")
  icons.controller_variants.playstation4 = theme:load_theme_img("input/controller_playstation4")
  icons.controller_variants.playstation5 = theme:load_theme_img("input/controller_playstation5")
  icons.controller_variants.xbox360 = theme:load_theme_img("input/controller_xbox360")
  icons.controller_variants.xboxone = theme:load_theme_img("input/controller_xboxone")
  icons.controller_variants.xboxseries = theme:load_theme_img("input/controller_xboxseries")
  icons.controller_variants.switch_pro = theme:load_theme_img("input/controller_switch_pro")
  icons.controller_variants.snes = theme:load_theme_img("input/controller_snes")
  icons.controller_variants.n64 = theme:load_theme_img("input/controller_n64")
  icons.controller_variants.gamecube = theme:load_theme_img("input/controller_gamecube")

  icons.controller_add = theme:load_theme_img("input/controller_add")
  icons.controller_error = theme:load_theme_img("input/error")

  icons.device_numbers = {}
  for i = 0, 9 do
    icons.device_numbers[i] = theme:load_theme_img("input/device_number_" .. i)
  end

  theme.images.inputPrompts = icons
  return theme.images.inputPrompts
end

function Theme:loadSelectionGraphics()
  self.images.flags = {}
  for _, flag in ipairs(flags) do
    self.images.flags[flag] = self:load_theme_img("flags/" .. flag)
  end

  self.images.IMG_level_cursor = self:load_theme_img("level/level_cursor")
  self.images.IMG_levels = {}
  self.images.IMG_levels_unfocus = {}
  self.images.IMG_levels[1] = self:load_theme_img("level/level1")
  self.images.IMG_levels_unfocus[1] = nil -- meaningless by design
  for i = 2, levelPresets.modernPresetCount do
    self.images.IMG_levels[i] = self:load_theme_img("level/level" .. i .. "")
    self.images.IMG_levels_unfocus[i] = self:load_theme_img("level/level" .. i .. "unfocus")
  end

  self.images.IMG_ready = self:load_theme_img("ready")
  self.images.IMG_loading = self:load_theme_img("loading")
  self.images.IMG_super = self:load_theme_img("super")
  self.images.IMG_numbers = {}
  for i = 1, 3 do
    self.images.IMG_numbers[i] = self:load_theme_img(i .. "")
  end

  local pixelFontCharacters = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ&?!%*."
  local pixelFontBlueAtlas = self:load_theme_img("pixel_font_blue")

  self.fontMaps.pixelFontBlue = GraphicsUtil.createPixelFontMap(pixelFontCharacters, pixelFontBlueAtlas)

  self.images.IMG_random_stage = self:load_theme_img("random_stage")
  -- drawn in place of a character icon
  local iconSize = require("client.src.mods.Character").EXPECTED_IMAGE_SIZES.icon
  self.images.IMG_random_character = self:load_theme_img("random_character", iconSize[1], iconSize[2])

  loadPlayerNumberIcons(self)
  loadInputPromptIcons(self)
  loadGridCursors(self)

end

-- the size the stack frame is drawn at on the 1x canvas, the wall is drawn as wide as the stack's panels
local FRAME_WIDTH = 312
local FRAME_HEIGHT = 612
local WALL_WIDTH = 288

function Theme:loadIngameGraphics()
  local bgOverlay = self:loadOptionalImage("background/bg_overlay")
  local fgOverlay = self:loadOptionalImage("background/fg_overlay")
  if bgOverlay then
    self.images.bg_overlay = ImageContainer({
      image = bgOverlay,
      layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}
    })
  end

  if fgOverlay then
    self.images.fg_overlay = ImageContainer({
      image = fgOverlay,
      layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}
    })
  end

  self.images.pause = self:load_theme_img("pause")

  self.images.frames = {}
  self.images.walls = {}
  for i = 1, MAX_SUPPORTED_PLAYERS do
    self.images.frames[i] = self:load_theme_img("frame/frame" .. i .. "P", FRAME_WIDTH, FRAME_HEIGHT)
    self.images.walls[i] = self:load_theme_img("frame/wall" .. i .. "P", WALL_WIDTH)
  end

  self.images.separator = self:load_theme_img("separator")

  self:loadIngameLabels()
  self:loadMultibar()
  self:loadAnalyticsIcons()
  self:loadCards()
  self:loadGameCursor()
end

function Theme:loadIngameLabels()
  local timeAtlasCharacters = "0123456789:'"
  local timeAtlas = self:load_theme_img("time_numbers")
  self.fontMaps.time = GraphicsUtil.createPixelFontMap(timeAtlasCharacters, timeAtlas)

  local numberAtlasCharacters = "0123456789"
  self.fontMaps.numbers = {}
  self.images.speedLabels = {}
  self.images.levelLabels = {}
  self.images.scoreLabels = {}
  self.images.ratingLabels = {}
  for i = 1, MAX_SUPPORTED_PLAYERS do
    self.images.speedLabels[i] = self:load_theme_img("speed_" .. i .. "P")
    self.images.levelLabels[i] = self:load_theme_img("level_" .. i .. "P")
    self.images.scoreLabels[i] = self:load_theme_img("score_" .. i .. "P")
    self.images.ratingLabels[i] = self:load_theme_img("rating_" .. i .. "P")
    local numberAtlas = self:load_theme_img("numbers_" .. i .. "P")
    self.fontMaps.numbers[i] = GraphicsUtil.createPixelFontMap(numberAtlasCharacters, numberAtlas)
  end

  self.images.IMG_time = self:load_theme_img("time")
  self.images.IMG_moves = self:load_theme_img("moves")
  self.images.IMG_wins = self:load_theme_img("wins")

  self.images.IMG_casual = self:load_theme_img("casual")
  self.images.IMG_ranked = self:load_theme_img("ranked")

  self:loadLevelNumberAtlasses()
end

function Theme:loadMultibar()
  self.images.healthbarFrames = {}
  self.images.healthbarFrames.relative = {}
  self.images.healthbarFrames.absolute = {}
  for i = 1, MAX_SUPPORTED_PLAYERS do
    self.images.healthbarFrames.relative[i]  = self:load_theme_img("healthbar_frame_" .. i .. "P")
    self.images.healthbarFrames.absolute[i] = self:load_theme_img("healthbar_frame_" .. i .. "P_absolute")
  end

  self.images.IMG_healthbar = self:load_theme_img("healthbar")

  self.images.IMG_multibar_prestop_bar = self:load_theme_img("multibar_prestop_bar")
  self.images.IMG_multibar_stop_bar = self:load_theme_img("multibar_stop_bar")
  self.images.IMG_multibar_shake_bar = self:load_theme_img("multibar_shake_bar")
end

function Theme:loadAnalyticsIcons()
  self.images.IMG_swap = self:load_theme_img("swap")
  self.images.IMG_apm = self:load_theme_img("APM")
  self.images.IMG_gpm = self:load_theme_img("GPM")
  self.images.IMG_cursorCount = self:load_theme_img("CursorCount")
end

-- the size a chain or combo card is drawn at on the 1x canvas
local CARD_SIZE = 48

function Theme:loadCards()
  self.images.IMG_cards = {}
  self.images.IMG_cards[true] = {}
  self.images.IMG_cards[false] = {}
  for i = 4, 72 do
    self.images.IMG_cards[false][i] = self:load_theme_img("combo/combo" .. tostring(math.floor(i / 10)) .. tostring(i % 10) .. "", CARD_SIZE, CARD_SIZE)
  end
  -- mystery chain
  self.images.IMG_cards[true][0] = self:load_theme_img("chain/chain00", CARD_SIZE, CARD_SIZE)
  -- mystery combo
  self.images.IMG_cards[false][0] = self:loadOptionalImage("combo/combo00", CARD_SIZE, CARD_SIZE)

  -- chain cards 2 to 13 fall back to the default theme's
  -- above 13, a theme with its own chain folder shows only its own cards, and loading stops at the first missing one
  local hasChainCards = fileUtils.exists(self.path .. "/chain")
  for i = 2, 13 do
    self.images.IMG_cards[true][i] = self:load_theme_img("chain/chain" .. tostring(math.floor(i / 10)) .. tostring(i % 10) .. "", CARD_SIZE, CARD_SIZE)
  end
  self.chainCardLimit = 9999
  for i = 14, self.chainCardLimit do
    local name = "chain/chain" .. tostring(math.floor(i / 10)) .. tostring(i % 10)
    local card
    if hasChainCards then
      card = self:loadOwnImage(name, CARD_SIZE, CARD_SIZE)
    else
      card = self:loadOptionalImage(name, CARD_SIZE, CARD_SIZE)
    end
    if not card then
      self.chainCardLimit = i - 1
      break
    end
    self.images.IMG_cards[true][i] = card
  end
end

-- effectively these are the same as PixelFontMaps, convert them?
function Theme:loadLevelNumberAtlasses()
  self.images.levelNumberAtlas = {}
  local levels = 11
  for i = 1, MAX_SUPPORTED_PLAYERS do
    self.images.levelNumberAtlas[i] = {}
    self.images.levelNumberAtlas[i].image = self:load_theme_img("level_numbers_" .. i .. "P")
    local charWidth = self.images.levelNumberAtlas[i].image:getWidth() / levels
    local charHeight = self.images.levelNumberAtlas[i].image:getHeight()
    local quads = {}
    for j = 1, levels do
      quads[j] = GraphicsUtil:newRecycledQuad((j - 1) * charWidth, 0, charWidth, charHeight, self.images.levelNumberAtlas[i].image:getDimensions())
    end
    self.images.levelNumberAtlas[i].quads = quads
    self.images.levelNumberAtlas[i].charWidth = charWidth
    self.images.levelNumberAtlas[i].charHeight = charHeight
  end
end

-- the size the stack cursor is drawn at on the 1x canvas
local CURSOR_WIDTH = 120
local CURSOR_HEIGHT = 72

function Theme:loadGameCursor()
  self.images.cursor = {}
  -- Cursor animation is 2 frames
  for i = 1, 2 do
    self.images.cursor[i] = {}
    -- Cursor images used to be named weird and make modders think they were for different players
    -- Load either format from the custom theme, and fallback to the built in cursor otherwise.
    local cursorImage = self:loadOwnImage("cursor" .. i, CURSOR_WIDTH, CURSOR_HEIGHT)
      or self:loadOwnImage("p" .. i .. "_cursor", CURSOR_WIDTH, CURSOR_HEIGHT)
      or self:load_theme_img("cursor" .. i, CURSOR_WIDTH, CURSOR_HEIGHT)
    self.images.cursor[i].image = cursorImage
    self.images.cursor[i].touchQuads = { }
    -- For touch we will show just one panels worth of cursor. 
    -- Until we decide to make an asset for that we can just use the left and right side of the controller cursor.
    -- The cursor image has a margin that extends past the panel and two panels in the middle
    -- We want to render the margin and just the outer half of the panel
    local imageWidth, imageHeight = cursorImage:getDimensions()
    local cursorWidth = 40
    local panelWidth = 16
    local margin = (cursorWidth - panelWidth * 2) / 2
    local halfCursorWidth = margin + panelWidth / 2
    local percentDesired = halfCursorWidth / 40
    local quadWidth = math.floor(imageWidth * percentDesired)
    self.images.cursor[i].touchQuads[1] = GraphicsUtil:newRecycledQuad(0, 0, quadWidth, imageHeight, imageWidth, imageHeight)
    self.images.cursor[i].touchQuads[2] = GraphicsUtil:newRecycledQuad(imageWidth-quadWidth, 0, quadWidth, imageHeight, imageWidth, imageHeight)
  end
end

-- releases all quads loaded on the same back into the quad pool
-- currently not in use but could routinely be done for theme switching in the future
function Theme:deinitializeGraphics()
  for i = 1, #self.images.cursor do
    for j = 1, #self.images.cursor[i].touchQuads do
      GraphicsUtil:releaseQuad(self.images.cursor[i].touchQuads[j])
    end
  end

  for i = 1, #self.images.levelNumberAtlas do
    for j = 1, #self.images.levelNumberAtlas[i].quads do
      GraphicsUtil:releaseQuad(self.images.levelNumberAtlas[i].quads[j])
    end
  end

  for index, fontMap in pairs(self.fontMaps) do
    if index == "numbers" then
      -- numbers have 1 more level of nesting so make a union of that and set it to fontMap
      local f = {}
      for i = 1, #fontMap do
        for _, value in pairs(fontMap[i].charToQuad) do
          f[#f + 1] = value
        end
      end
      fontMap = {charToQuad = f}
    end

    for _, value in pairs(fontMap.charToQuad) do
      if value:typeOf("Quad") then
        GraphicsUtil:releaseQuad(value)
      end
    end
  end

  self.fontMaps = nil
  self.menuImages = {}
  self.leaguesWithoutPictures = {}
end

function Theme:graphics_init()
  self.images = {}
  self.menuImages = {}
  self.fontMaps = {}
  self.uiStyleFiles = {}

  self:loadMenuGraphics()
  self:loadSelectionGraphics()
  self:loadIngameGraphics()
end

-- applies the config volume to the theme
function Theme:applyConfigVolume()
  SoundController:applySfxVolume(self.sounds)
  SoundController:applyMusicVolume(self.musics)
end


---@type table<string, love.Source> the default theme's sound effects by name, shared by the themes without their own
local defaultSfx = {}

-- Returns the theme's own sound effect, or else the default theme's, which is read once as reading it makes switching themes slow
---@param theme Theme
---@param SFX_name string
---@return love.Source
local function loadThemeSfx(theme, SFX_name)
  if theme.path ~= Theme.defaultThemeDirectoryPath then
    local ownSfx = fileUtils.loadSoundFromSupportExtensions(theme.path .. "/sfx/" .. SFX_name)
    if ownSfx then
      return ownSfx
    end
  end
  local sfx = defaultSfx[SFX_name]
  if not sfx then
    sfx = assert(fileUtils.loadSoundFromSupportExtensions(Theme.defaultThemeDirectoryPath .. "/sfx/" .. SFX_name),
                 "The default theme has no sound effect " .. SFX_name)
    defaultSfx[SFX_name] = sfx
  end
  return sfx
end

-- initializes the theme sounds
function Theme:sound_init()
  self.zero_sound = fileUtils.loadSoundFromSupportExtensions("client/assets/zero_music")

  self.sounds = {}
  self:loadMenuSfx()
  self:loadIngameSfx()
  self:loadMusic()

  self:applyConfigVolume()
end

function Theme:loadMenuSfx()
  self.sounds.menu_move = loadThemeSfx(self, "menu_move")
  self.sounds.menu_validate = loadThemeSfx(self, "menu_validate")
  self.sounds.menu_cancel = loadThemeSfx(self, "menu_cancel")
  self.sounds.notification = loadThemeSfx(self, "notification")
end

function Theme:loadIngameSfx()
  self.sounds.cur_move = loadThemeSfx(self, "move")
  self.sounds.swap = loadThemeSfx(self, "swap")
  self.sounds.land = loadThemeSfx(self, "land")
  self.sounds.fanfare1 = loadThemeSfx(self, "fanfare1")
  self.sounds.fanfare2 = loadThemeSfx(self, "fanfare2")
  self.sounds.fanfare3 = loadThemeSfx(self, "fanfare3")
  self.sounds.game_over = loadThemeSfx(self, "gameover")
  self.sounds.countdown = loadThemeSfx(self, "countdown")
  self.sounds.go = loadThemeSfx(self, "go")
  ---@type love.Source[]
  self.sounds.garbage_thud = {
      loadThemeSfx(self, "thud_1"),
      loadThemeSfx(self, "thud_2"),
      loadThemeSfx(self, "thud_3")
    }
  ---@type love.Source[][]
  self.sounds.pops = {}

  for popLevel = 1, 4 do
    self.sounds.pops[popLevel] = {}
    for popIndex = 1, 10 do
      self.sounds.pops[popLevel][popIndex] = loadThemeSfx(self, "pop" .. popLevel .. "-" .. popIndex)
    end
  end
end

local MUSIC_NAMES = {"main", "select_screen", "title_screen"}

function Theme:loadMusic()
  for _, music in ipairs(MUSIC_NAMES) do
    self.musics[music] = Music.load(self.path .. "/music", music)
  end
end

function Theme:upgradeAndSaveVerboseConfig()
  if self.version == Theme.THEME_VERSIONS.original then
    self.version = Theme.THEME_VERSIONS.two
    self:saveVerboseConfig()
  end
end

function Theme:saveVerboseConfig()
  local jsonPath = self.path .. "/config.json"

  -- Get the data from the file in case there is something we don't know about
  local jsonData = fileUtils.readJsonFile(jsonPath)
  assert(jsonData)

  local configurableKeys = self:configurableKeys()
  for key, _ in pairs(configurableKeys) do
    jsonData[key] = self[key]
  end

  fileUtils.writeJson(self.path, "config.json", jsonData)
end

-- initializes theme using the json settings
function Theme.json_init(self)
  self:loadDefaultConfig()

  local customData = fileUtils.readJsonFile(self.path .. "/config.json")
  assert(customData)
  local version = self:versionForJSONVersion(customData.version)
  if version == Theme.THEME_VERSIONS.original then
    self:loadVersion1DefaultValues()
  elseif version == Theme.THEME_VERSIONS.two then
    self:loadVersion2DefaultValues()
  end
  self:applyJSONData(customData)
  self:saveFolderFontInConfig(customData)

  self:upgradeAndSaveVerboseConfig()
end

function Theme:versionForJSONVersion(jsonVersion)
  if jsonVersion and type(jsonVersion) == "number" then
    return  jsonVersion
  else
    return Theme.THEME_VERSIONS.original
  end
end

-- applies all the JSON values from a table
function Theme:applyJSONData(read_data)
  local configurableKeys = self:configurableKeys()
  for key, value in pairs(read_data) do
    if configurableKeys[key] ~= nil and type(value) == configurableKeys[key] then
      self[key] = read_data[key]
    end
  end

  -- Handle non standard mappings
  self.fontFiles = read_data.fonts or {}
  self.fontPathsByLanguage = {}
  self.textColors = read_data.textColors or {}
  self.version = self:versionForJSONVersion(read_data.version)
end

-- Returns whether the theme has the given animation file in its scenes folder
---@param fileName string
---@return boolean
function Theme:hasScene(fileName)
  return fileUtils.exists(self.path .. "/" .. Theme.SCENES_FOLDER .. "/" .. fileName)
end

-- Returns whether the theme has a title screen, drawn from its title scene or else its title image
---@return boolean
function Theme:hasTitleScreen()
  return self.images.bg_title ~= nil or self:hasScene(Theme.TITLE_SCENE_FILE)
end

function Theme:offsetsAreFixed()
  return self.version >= Theme.THEME_VERSIONS.fixedOffsets
end

function Theme:chainImage(chainAmount)
  local cardImage = self.images.IMG_cards[true][chainAmount]
  if cardImage == nil then
   cardImage = self.images.IMG_cards[true][0]
  end
  return cardImage
end

function Theme:comboImage(comboAmount)
  local cardImage = self.images.IMG_cards[false][comboAmount]
  if cardImage == nil then
   cardImage = self.images.IMG_cards[false][0]
  end
  return cardImage
end

function Theme:defaultModInit()
  self:loadDefaultStage()
end

function Theme:loadDefaultStage()
  local stagePath = self.path .. "/default/stage"
  local defaultStage
  if fileUtils.exists(stagePath) then
    defaultStage = require("client.src.mods.Stage")(stagePath, "__default")
    -- we don't want to do a full json init but we need to find out the music style of the default stage
    local read_data = fileUtils.readJsonFile(defaultStage.path .. "/config.json")
    if read_data and read_data.music_style and type(read_data.music_style) == "string" then
      defaultStage.music_style = read_data.music_style
    end
    defaultStage:preload()
    defaultStage:load(true)
  elseif self.id ~= consts.DEFAULT_THEME_ID then
    defaultStage = themes[consts.DEFAULT_THEME_ID]:loadDefaultStage()
  else
    error("No default stage available")
  end

  self.defaultStage = defaultStage
  return defaultStage
end

-- loads a theme into the game
function Theme:load()
  logger.debug("loading theme " .. self.name)
  self:json_init()
  self:graphics_init()
  self:sound_init()
  self:defaultModInit()
  logger.debug("loaded theme " .. self.name)
end

-- Lets go of the images and sounds of a theme that isn't in use anymore; what still shows one keeps it
function Theme:unload()
  self.images = {}
  self.menuImages = {}
  self.fontMaps = {}
  self.uiStyleFiles = {}
  self.sounds = {}
  self.musics = {}
  self.defaultStage = nil
  logger.debug("unloaded theme " .. self.name)
end

-- Returns the names, without extension, of the UI style files in the theme folder's UI styles folder, sorted
---@param themePath string
---@return string[]
local function uiStyleFileNamesIn(themePath)
  local names = {}
  for _, fileName in ipairs(fileUtils.getFilteredDirectoryItems(themePath .. "/" .. UIStyle.FOLDER, "file")) do
    local name = fileName:match("^(.+)%.json$")
    if name then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

-- Returns the path of the named UI style file in the theme folder
---@param themePath string
---@param name string the file's name without its extension
---@return string
local function uiStyleFilePath(themePath, name)
  return themePath .. "/" .. UIStyle.FOLDER .. "/" .. name .. ".json"
end

-- Returns the folders the theme's own UI style files are read from: the theme's, and then the default theme's, which has each
-- image and ref the theme doesn't
---@param theme Theme
---@return string[]
local function ownUIStyleRootFolders(theme)
  local rootFolders = {theme.path .. "/"}
  if theme.path ~= Theme.defaultThemeDirectoryPath then
    rootFolders[2] = Theme.defaultThemeDirectoryPath .. "/"
  end
  return rootFolders
end

-- Validates the theme's own UI style files without loading their images, see UIStyle.validateFile: each file of the default
-- theme's UI styles folder that the theme has too. Adds to the problems each thing wrong in those files, and each
-- file of a name the default theme has no file of, which is no element's.
---@param problems string[]
function Theme:addUIStyleFileProblems(problems)
  local isElementsFile = {}
  for _, name in ipairs(uiStyleFileNamesIn(Theme.defaultThemeDirectoryPath)) do
    isElementsFile[name] = true
    local filePath = uiStyleFilePath(self.path, name)
    if fileUtils.exists(filePath) then
      UIStyle.validateFile(ownUIStyleRootFolders(self), filePath, problems)
    end
  end
  for _, name in ipairs(uiStyleFileNamesIn(self.path)) do
    if not isElementsFile[name] then
      problems[#problems + 1] = "The UI style file " .. uiStyleFilePath(self.path, name) .. " has a name the default theme has no " ..
        "file of, so no element draws it"
    end
  end
end

Theme.LEAGUE_PICTURES_FILE = "menu/leagues/leagues.json"

-- Where the circle of a league's picture is, and the colors of a text written over it, such as a player's rating: shades of the
-- picture's own colors, so the text matches the picture
---@class LeaguePictureLayout
---@field circleMiddle number[] the middle of the picture's circle: how far across and down the picture it is, as fractions of the
--- picture's width and height
---@field textColors ShimmerColors the colors of a text written over the circle

-- Adds to the problems each way the theme's league pictures file isn't a circleMiddle and textColors by league name
---@param problems string[]
function Theme:addLeaguePicturesFileProblems(problems)
  local filePath = self.path .. "/" .. Theme.LEAGUE_PICTURES_FILE
  if not fileUtils.exists(filePath) then
    return
  end
  local layouts = fileUtils.readJsonFile(filePath)
  if type(layouts) ~= "table" then
    problems[#problems + 1] = filePath .. " needs each league picture's circleMiddle and textColors by league name"
    return
  end
  local leagueNames = tableUtils.getKeys(layouts)
  table.sort(leagueNames)
  for _, leagueName in ipairs(leagueNames) do
    local layout = layouts[leagueName]
    local colors = type(layout) == "table" and layout.textColors
    if type(colors) ~= "table" or not tableUtils.isNumbers(layout.circleMiddle, 2) or not tableUtils.isNumbers(colors.top, 3)
       or not tableUtils.isNumbers(colors.bottom, 3) or not tableUtils.isNumbers(colors.outline, 3) then
      problems[#problems + 1] = filePath .. " needs for " .. tostring(leagueName) .. " a circleMiddle of two fractions, how far " ..
        "across and down the picture its circle's middle is, and textColors whose top, bottom and outline are each three numbers " ..
        "from 0 to 1"
    end
  end
end

---@param themePath string
---@return table<string, LeaguePictureLayout> # the layouts of the league pictures file in the theme's folder, none without one
local function readLeaguePictureLayouts(themePath)
  local filePath = themePath .. "/" .. Theme.LEAGUE_PICTURES_FILE
  if not fileUtils.exists(filePath) then
    return {}
  end
  return fileUtils.readJsonFile(filePath) or {}
end

---@type table<string, LeaguePictureLayout>?
local defaultLeaguePictureLayouts

-- Returns the picture of the named league in the theme's menu/leagues folder, the default theme's when the theme has none, nil
-- for a league neither has one for, such as one a server's own ladder names
---@param leagueName string
---@return love.Texture?
function Theme:loadLeaguePicture(leagueName)
  local path = "leagues/" .. leagueName
  if not self.menuImages[path] and not self.leaguesWithoutPictures[leagueName] then
    local picture = self:loadOptionalImage("menu/" .. path)
    if picture then
      self.menuImages[path] = picture
    else
      self.leaguesWithoutPictures[leagueName] = true
    end
  end
  return self.menuImages[path]
end

-- Returns the layout of the named league's picture: the theme's own, or else the default theme's, as a theme without its own
-- league pictures draws the default theme's; nil for a league neither has one for
---@param leagueName string
---@return LeaguePictureLayout?
function Theme:getLeaguePictureLayout(leagueName)
  local leaguePictureLayouts = self.leaguePictureLayouts
  if not leaguePictureLayouts then
    leaguePictureLayouts = readLeaguePictureLayouts(self.path)
    self.leaguePictureLayouts = leaguePictureLayouts
  end
  if not defaultLeaguePictureLayouts then
    defaultLeaguePictureLayouts = readLeaguePictureLayouts(Theme.defaultThemeDirectoryPath)
  end
  return leaguePictureLayouts[leagueName] or defaultLeaguePictureLayouts[leagueName]
end

-- Returns the named UI style file, which the theme reads the first time it is asked for: the theme's own, or else the default
-- theme's, so a theme reads only the files of the elements drawn while it is current. Errors if the default theme has no file of
-- the name, which is then a mistake in the code naming it.
---@param name string the file's name without its extension
---@return UIStyleFile
function Theme:getUIStyleFile(name)
  if self.uiStyleFiles[name] then
    return self.uiStyleFiles[name]
  end
  local defaultFilePath = uiStyleFilePath(Theme.defaultThemeDirectoryPath, name)
  if not fileUtils.exists(defaultFilePath) then
    error("No UI style file " .. name .. ".json in " .. Theme.defaultThemeDirectoryPath .. "/" .. UIStyle.FOLDER)
  end
  local ownFilePath = uiStyleFilePath(self.path, name)
  if fileUtils.exists(ownFilePath) then
    self.uiStyleFiles[name] = UIStyle.readFile(ownUIStyleRootFolders(self), ownFilePath)
  else
    self.uiStyleFiles[name] = UIStyle.readFile({Theme.defaultThemeDirectoryPath .. "/"}, defaultFilePath)
  end
  return self.uiStyleFiles[name]
end

-- Reads the theme's id from its config and validates its fonts, text colors and UI style files. Returns whether the theme can be used, and if
-- not, why: each of its problems on its own line.
---@return boolean valid
---@return string? reason
function Theme:validate()
  local configPath = self.path .. "/config.json"
  local configData = fileUtils.readJsonFile(configPath)
  if not configData then
    return false, configPath .. " could not be read"
  end
  if self:versionForJSONVersion(configData.version) >= Theme.THEME_VERSIONS.ownId then
    if type(configData.id) ~= "string" then
      return false, configPath .. " is of version " .. configData.version .. ", so it needs an id"
    end
    self.id = configData.id
  end
  local problems = {}
  self:addFontProblems(configData.fonts, problems)
  self:addTextColorProblems(configData.textColors, problems)
  self:addUIStyleFileProblems(problems)
  self:addLeaguePicturesFileProblems(problems)
  if #problems > 0 then
    return false, table.concat(problems, "\n")
  end
  return true
end

-- Returns the themes that can be used by id: the default theme and each valid theme in the themes folder, except one with the
-- default theme's id, which is an old copy of it. Also returns each theme of the folder that can't be used with why, which is a
-- theme that doesn't validate or has the id of a theme in a folder named before its own. Errors if the default theme doesn't
-- validate, since the game ships it.
---@return table<string, Theme> themesById
---@return table<Theme, string> invalidThemes
function Theme.findValidThemes()
  local defaultTheme = Theme(Theme.defaultThemeDirectoryPath, consts.DEFAULT_THEME_DIRECTORY)
  local defaultThemeIsValid, reason = defaultTheme:validate()
  if not defaultThemeIsValid then
    error("The default theme can't be used: " .. tostring(reason))
  end
  local themesById = {[defaultTheme.id] = defaultTheme}
  local invalidThemes = {}
  local folderNames = fileUtils.getFilteredDirectoryItems(Theme.themeDirectoryPath, "directory")
  table.sort(folderNames)
  for _, folderName in ipairs(folderNames) do
    local path = Theme.themeDirectoryPath .. folderName
    if fileUtils.exists(path .. "/config.json") then
      local theme = Theme(path, folderName)
      local isValid, whyInvalid = theme:validate()
      if not isValid then
        invalidThemes[theme] = whyInvalid
      elseif theme.id ~= defaultTheme.id then
        if themesById[theme.id] then
          invalidThemes[theme] = "It has the id " .. theme.id .. " of the theme at " .. themesById[theme.id].path
        else
          themesById[theme.id] = theme
        end
      end
    end
  end
  return themesById, invalidThemes
end

-- Finds the themes that can be used, lists the rest for the player as invalid mods, and loads the theme the config names, or the
-- default theme if none of them has its id
function theme_init()
  local invalidThemes
  themes, invalidThemes = Theme.findValidThemes()
  ModLoader.setInvalidMods(Theme, invalidThemes)
  themeIds = tableUtils.getKeys(themes)
  table.sort(themeIds)
  if not themes[config.theme] then
    config.theme = consts.DEFAULT_THEME_ID
  end

  themes[config.theme]:load()
end

-- The menu sounds. Menus play them through UiElement and Scene, which keep a scene that is not on screen silent; play
-- them here only for a reply to something outside any scene, such as a dropped file or a request that timed out
function Theme:playCancelSfx()
  SoundController:playSfx(self.sounds.menu_cancel)
end

function Theme:playValidationSfx()
  SoundController:playSfx(self.sounds.menu_validate)
end

function Theme:playMoveSfx()
  SoundController:playSfx(self.sounds.menu_move)
end

---@param index integer?
---@return love.Texture[]
function Theme:getGridCursor(index)
  index = index or 1
  if not (self.images.IMG_char_sel_cursors and self.images.IMG_char_sel_cursors[index]) then
    loadGridCursors(self)
  end

  return self.images.IMG_char_sel_cursors[index]
end

---@return love.Texture
function Theme:getWinsLabel()
  index = index or 1
  if not self.images.IMG_wins then
    self:loadIngameLabels()
  end

  return self.images.IMG_wins
end

---@return love.Texture
function Theme:getMovesLabel()
  index = index or 1
  if not self.images.IMG_moves then
    self:loadIngameLabels()
  end

  return self.images.IMG_moves
end

---@param index integer?
---@return love.Texture
function Theme:getSpeedLabel(index)
  index = index or 1
  if not (self.images.speedLabels and self.images.speedLabels[index]) then
    self:loadIngameLabels()
  end

  return self.images.speedLabels[index]
end

---@param index integer?
---@return love.Texture
function Theme:getRatingLabel(index)
  index = index or 1
  if not (self.images.ratingLabels and self.images.ratingLabels[index]) then
    self:loadIngameLabels()
  end

  return self.images.ratingLabels[index]
end

---@param index integer?
---@return love.Texture
function Theme:getLevelLabel(index)
  index = index or 1
  if not (self.images.levelLabels and self.images.levelLabels[index]) then
    self:loadIngameLabels()
  end

  return self.images.levelLabels[index]
end

---@param index integer?
---@return love.Texture
function Theme:getScoreLabel(index)
  index = index or 1
  if not (self.images.scoreLabels and self.images.scoreLabels[index]) then
    self:loadIngameLabels()
  end

  return self.images.scoreLabels[index]
end

---@param index integer?
---@return PixelFontMap
function Theme:getNumberPixelFont(index)
  index = index or 1
  if not (self.fontMaps.numbers and self.fontMaps.numbers[index]) then
    self:loadIngameLabels()
  end

  return self.fontMaps.numbers[index]
end

---@param index integer?
---@return {image: love.Texture, charWidth: integer, charHeight: integer, quads: love.Quad[]}
function Theme:getLevelAtlas(index)
  index = index or 1
  if not (self.images.levelNumberAtlas and self.images.levelNumberAtlas[index]) then
    self:loadIngameLabels()
  end

  return self.images.levelNumberAtlas[index]
end

---@param index integer?
---@return love.Texture
function Theme:getFrame(index)
  index = index or 1
  if not (self.images.frames and self.images.frames[index]) then
    self:loadIngameGraphics()
  end

  return self.images.frames[index]
end

---@param index integer?
---@return love.Texture
function Theme:getWall(index)
  index = index or 1
  if not (self.images.walls and self.images.walls[index]) then
    self:loadIngameGraphics()
  end

  return self.images.walls[index]
end

---@param index integer?
---@return love.Texture
function Theme:getPlayerNumberIcon(index)
  index = index or 1
  if not (self.images.IMG_players and self.images.IMG_players[index]) then
    loadPlayerNumberIcons(self)
  end

  return self.images.IMG_players[index]
end

---@param deviceType string
---@return love.Texture
function Theme:getInputPromptIcon(deviceType)
  if not self.images.inputPrompts then
    loadInputPromptIcons(self)
  end
  return self.images.inputPrompts[deviceType]
end

-- Returns the device's icon, which for a controller variant without one of its own is the generic controller's
---@param deviceType string "controller", "keyboard", "touch", or "mouse"
---@param controllerImageVariant string? specific controller image variant key
---@return love.Texture
function Theme:getSpecificInputIcon(deviceType, controllerImageVariant)
  if not self.images.inputPrompts then
    loadInputPromptIcons(self)
  end

  if deviceType == "controller" then
    local controllerIcons = self.images.inputPrompts.controller_variants
    return controllerIcons[controllerImageVariant] or controllerIcons.generic
  end

  return self.images.inputPrompts[deviceType]
end

---@param number integer the device number (0-9)
---@return love.Texture?
function Theme:getDeviceNumberIcon(number)
  if not self.images.inputPrompts then
    loadInputPromptIcons(self)
  end

  if self.images.inputPrompts.device_numbers and number >= 0 and number <= 9 then
    return self.images.inputPrompts.device_numbers[number]
  end

  return nil
end

---@param index integer?
---@return love.Texture
function Theme:getHealthBarFrameAbsolute(index)
  index = index or 1
  if not (self.images.healthbarFrames and self.images.healthbarFrames.absolute and self.images.healthbarFrames.absolute[index]) then
    self:loadMultibar()
  end

  return self.images.healthbarFrames.absolute[index]
end

---@param index integer?
---@return love.Texture
function Theme:getHealthBarFrameRelative(index)
  index = index or 1
  if not (self.images.healthbarFrames and self.images.healthbarFrames.relative and self.images.healthbarFrames.relative[index]) then
    self:loadMultibar()
  end

  return self.images.healthbarFrames.relative[index]
end

---@param index integer
---@return MultiBarPack
function Theme:getMultibar(index)
  ---@class MultiBarPack
  local multibar = {
    frameAbsolute = self:getHealthBarFrameAbsolute(index),
    frameRelative = self:getHealthBarFrameRelative(index),
    health = self.images.IMG_healthbar,
    preStop = self.images.IMG_multibar_prestop_bar,
    stop = self.images.IMG_multibar_stop_bar,
    shake = self.images.IMG_multibar_shake_bar,
  }

  return multibar
end

---@return PixelFontMap
function Theme:getTimePixelFont()
  index = index or 1
  if not self.fontMaps.time then
    self:loadIngameLabels()
  end

  return self.fontMaps.time
end

---@param index integer
---@return IngameAssetPack
function Theme:getIngameAssetPack(index)
  ---@class IngameAssetPack
  local pack = {
    speed = self:getSpeedLabel(index),
    score = self:getScoreLabel(index),
    rating = self:getRatingLabel(index),
    level = self:getLevelLabel(index),
    levelAtlas = self:getLevelAtlas(index),
    numberPixelFont = self:getNumberPixelFont(index),
    frame = self:getFrame(index),
    wall = self:getWall(index),
    multibar = self:getMultibar(index),
    wins = self:getWinsLabel(),
    moves = self:getMovesLabel(),
  }

  return pack
end

function Theme:getSelectionAssetPack(index)
  local pack = {
    playerNumberIcon = self:getPlayerNumberIcon(index),
    gridCursor = self:getGridCursor(index),
  }

  return pack
end

function Theme:reload()
  self:deinitializeGraphics()
  self:json_init()
  self:graphics_init()

  local match = GAME.navigationStack:getActiveScene().match
  if match then
    for i, stack in ipairs(match.stacks) do
      stack:assignAssets(self:getIngameAssetPack(stack.renderIndex))
    end
  end
end

return Theme