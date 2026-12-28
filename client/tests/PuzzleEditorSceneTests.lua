local PuzzleEditorScene = require("client.src.scenes.PuzzleEditorScene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")

-- Every translated label of the editor controls has text in every language instead of showing its "#key"
local function testEditorControlLabelsHaveTranslations()
  local editor = {createPaletteButtons = function() return ui.UiElement({}) end}
  local controls = PuzzleEditorScene.createEditorControls(editor)

  for _, control in ipairs(controls) do
    local label = control.label or control
    if label.translate then
      for _, languageCode in ipairs(Localization:get_list_codes()) do
        local text = Localization.localize(languageCode, label.text)
        assert(text:sub(1, 1) ~= "#", "Label " .. label.text .. " has no " .. languageCode .. " translation")
      end
    end
  end
  logger.trace("passed test testEditorControlLabelsHaveTranslations")
end

-- The empty game view beside the editor panel stays inside the editor's row, below the row's top padding
local function testTheGameViewFitsInsideTheEditorsRow()
  local editor = setmetatable({
    uiRoot = ui.UiElement({layoutRules = {sizing = Layout.fixedSize(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)}}),
    createPuzzleGrid = function() return ui.UiElement({}) end,
    createEditorControls = function() return {} end,
  }, {__index = PuzzleEditorScene})
  editor:createUI()
  editor.uiRoot:layOut()

  local _, rowY = editor.rootPanel:getScreenPos()
  local _, viewY = editor.gameViewPanel:getScreenPos()
  local rowBottom = rowY + editor.rootPanel.layoutRect.height
  local viewBottom = viewY + editor.gameViewPanel.layoutRect.height
  assert(viewBottom <= rowBottom, "the game view ends at " .. viewBottom .. ", past its row's bottom at " .. rowBottom)
  logger.trace("passed test testTheGameViewFitsInsideTheEditorsRow")
end

-- A number key picks its panel type out of the cursor and garbage tools too, as the palette's button does
local function testANumberKeyPicksThePanelTypeFromAnyTool()
  local editor = setmetatable({paletteButtons = {}, playValidationSfx = function() end, cursorMode = true, garbageMode = true,
                               shockGarbageMode = true}, {__index = PuzzleEditorScene})
  editor:keypressed("3")
  assert(editor.selectedPanelType == 3, "3 picks type 3, not " .. tostring(editor.selectedPanelType))
  assert(not editor.cursorMode and not editor.garbageMode and not editor.shockGarbageMode, "the other tools are let go of")
  logger.trace("passed test testANumberKeyPicksThePanelTypeFromAnyTool")
end

testEditorControlLabelsHaveTranslations()
testANumberKeyPicksThePanelTypeFromAnyTool()
testTheGameViewFitsInsideTheEditorsRow()
