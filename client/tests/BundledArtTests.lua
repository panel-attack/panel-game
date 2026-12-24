-- Checks that the smooth art shipped with the game has a pixel for each pixel of a 2560x1440 window, twice the canvas

local GraphicsUtil = require("client.src.graphics.graphics_util")
local Character = require("client.src.mods.Character")
local Panels = require("client.src.mods.Panels")

local PANEL_CANVAS_SIZE = 48
local FADE_FRAME_COUNT = 9

---@param texture love.Texture
---@param canvasWidth number the width it is drawn at on the canvas
---@param canvasHeight number the height it is drawn at on the canvas
---@param name string
local function assertSharpAt2x(texture, canvasWidth, canvasHeight, name)
  local width, height = texture:getPixelDimensions()
  assert(width >= canvasWidth * 2 and height >= canvasHeight * 2,
    string.format("%s is drawn at %gx%g and should be at least twice that, got %dx%d", name, canvasWidth, canvasHeight, width, height))
end

local function testClassicPanelsAreSharpAt2x()
  local panelSet = Panels("client/assets/panels/__default", "__default")
  assert(panelSet:json_init())
  panelSet:load()

  assertSharpAt2x(panelSet.greyPanel, PANEL_CANVAS_SIZE, PANEL_CANVAS_SIZE, "the grey panel")
  for part, texture in pairs(panelSet.images.metals) do
    assertSharpAt2x(texture, part == "flash" and PANEL_CANVAS_SIZE or PANEL_CANVAS_SIZE / 2, PANEL_CANVAS_SIZE, "metal " .. part)
  end
  for color = 1, 8 do
    local sheet = panelSet.sheets[color]
    assert(panelSet.size == PANEL_CANVAS_SIZE, "a panel should be " .. PANEL_CANVAS_SIZE .. " wide in the sheet, got " .. panelSet.size)
    assertSharpAt2x(sheet, sheet:getWidth(), sheet:getHeight(), "the sheet of color " .. color)
  end
  panelSet:releaseSheets()
end

local function testDefaultStageBackgroundIsSharpAt2x()
  local path = "client/assets/themes/Panel Attack Modern/default/stage/background"
  local background = assert(GraphicsUtil.loadImageFromSupportedExtensions(path), "there is a default stage background")
  assertSharpAt2x(background, 1280, 720, "the default stage's background")
end

local function testFadesAreSharpAt2x()
  local paths = {"client/assets/characters/__default"}
  for _, name in ipairs(love.filesystem.getDirectoryItems("client/assets/default_data/characters")) do
    paths[#paths + 1] = "client/assets/default_data/characters/" .. name
  end
  for _, path in ipairs(paths) do
    local character = Character(path, path)
    character:json_init()
    local width, height = character:expectedImageSize("fade")
    assert(height, "a fade has an expected height")
    local fade = GraphicsUtil.loadImageFromSupportedExtensions(path .. "/fade")
    if fade then
      assertSharpAt2x(fade, width or height * FADE_FRAME_COUNT, height, path .. "/fade")
    end
  end
end

testClassicPanelsAreSharpAt2x()
testDefaultStageBackgroundIsSharpAt2x()
testFadesAreSharpAt2x()
