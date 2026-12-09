local class = require("common.lib.class")
local Scene = require("client.src.scenes.Scene")
local ui = require("client.src.ui")
local Layout = require("client.src.ui.Layout")
local UIKeyPress = require("client.src.input.UIKeyPress")

local DesignHelperScene = class(function(self, sceneParams)
  self:load(sceneParams)
end, Scene)

DesignHelperScene.name = "DesignHelperScene"

function DesignHelperScene:load()
  self:loadGrid()
  self.rankedSelection = ui.StackPanel({
    alignment = "left",
    layoutRules = {
      sizing = {vertical = Layout.GROW},
      childAlignment = Layout.CENTER_VERTICALLY,
      floating = Layout.floatAt("centerCenter")
    }
  })
  local trueLabel = ui.Label.createBody({text = "ss_ranked", layoutRules = {floating = Layout.floatAt("centerTop")}})
  local falseLabel = ui.Label.createBody({text = "ss_casual", layoutRules = {floating = Layout.floatAt("centerBottom")}})
  self.rankedSelection:addChild(trueLabel)
  self.rankedSelection:addChild(falseLabel)
  self.grid:createElementAt(3, 2, 2, 1, "ranked", self.rankedSelection)
  self.rankedSelection:addElement(self:loadRankedSelection())
  self.rankedSelection:addElement(self:loadRankedSelection())
end

function DesignHelperScene:loadGrid()
  self.grid = ui.Grid({
    layoutRules = {floating = Layout.floatAt("leftTop", 180, 60)},
    unitSize = 108, gridWidth = 9, gridHeight = 6, unitMargin = 6})
  self.uiRoot:addChild(self.grid)
end

function DesignHelperScene:loadRankedSelection()
  local rankedSelector = ui.BoolSelector({startValue = true})

  return rankedSelector
end

function DesignHelperScene:loadPanels()
  self.panelCarousel = ui.PanelCarousel({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}})
  self.panelCarousel:loadPanels()
end

function DesignHelperScene:loadStages()
  self.stageCarousel = ui.StageCarousel({layoutRules = {sizing = {horizontal = Layout.GROW, vertical = Layout.GROW}}})
  self.stageCarousel:loadCurrentStages()
end

-- A back leaves
---@param inputSource InputSource
---@param dt number
---@return boolean
function DesignHelperScene:handlePress(inputSource, dt)
  if inputSource:isPressed(UIKeyPress.BACK) then
    GAME.navigationStack:pop()
    return true
  end
  return false
end

return DesignHelperScene
