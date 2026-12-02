local PuzzleEditorStackOverlay = require("client.src.ui.PuzzleEditorStackOverlay")
local GraphicsUtil = require("client.src.graphics.graphics_util")
local logger = require("common.lib.logger")

local PANELS_DIR = "puzzleEditorStackOverlayTestPanels"

-- Draws the garbage preview over a fake stack and returns the alpha each garbage drawer drew with and the alpha left set afterwards, recorded instead of set since tests may run without a window
---@param shockGarbageMode boolean
---@return number[] drawnAlphas
---@return number alphaAfter
local function recordGarbagePreviewAlphas(shockGarbageMode)
  local currentAlpha = 1
  local drawnAlphas = {}
  local function recordAlpha()
    drawnAlphas[#drawnAlphas + 1] = currentAlpha
  end
  local overlay = {
    stack = {
      engine = {width = 6, height = 12, displacement = 0},
      panelOriginX = 4,
      panelOriginY = 4,
      gfxScale = 1,
      panels_dir = PANELS_DIR,
      character = {drawGarbage = recordAlpha},
    },
    puzzleEditor = {
      isDraggingGarbage = true,
      shockGarbageMode = shockGarbageMode,
      garbageDragStart = {row = 1, column = 1},
      garbageDragCurrent = {row = 2, column = 3},
    },
  }

  ---@diagnostic disable-next-line: missing-fields
  panels[PANELS_DIR] = {drawMetalGarbage = recordAlpha}
  local setColor = GraphicsUtil.setColor
  GraphicsUtil.setColor = function(r, g, b, a)
    currentAlpha = a or 1
  end
  ---@diagnostic disable-next-line: param-type-mismatch
  local success, err = pcall(PuzzleEditorStackOverlay.drawGarbagePreview, overlay)
  GraphicsUtil.setColor = setColor
  panels[PANELS_DIR] = nil
  assert(success, err)

  return drawnAlphas, currentAlpha
end

-- Both kinds of garbage preview draw see-through and leave the color opaque afterwards
local function testGarbagePreviewDrawsTranslucent()
  for _, shockGarbageMode in ipairs({false, true}) do
    local drawnAlphas, alphaAfter = recordGarbagePreviewAlphas(shockGarbageMode)
    local garbageKind = shockGarbageMode and "shock garbage" or "garbage"

    assert(#drawnAlphas == 1, "expected one " .. garbageKind .. " draw, got " .. #drawnAlphas)
    assert(drawnAlphas[1] < 1, garbageKind .. " preview drawn opaque")
    assert(alphaAfter == 1, "color left translucent after the " .. garbageKind .. " preview")
  end
  logger.trace("passed test testGarbagePreviewDrawsTranslucent")
end

testGarbagePreviewDrawsTranslucent()
