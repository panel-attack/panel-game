local class = require("common.lib.class")
local UiElement = require("client.src.ui.UIElement")
local GraphicsUtil = require("client.src.graphics.graphics_util")

local ROW_HEIGHT = 32

-- A challenge run's time for each stage and its total, a line each ROW_HEIGHT apart, centered on the element's left edge
local ChallengeModeTimeSplitsUIElement = class(function(self, options, challengeMode, currentStateIndex)
  self.challengeMode = challengeMode
  self.stageTimeQuads = {}
  self.currentStageIndex = currentStateIndex
end, UiElement)

ChallengeModeTimeSplitsUIElement.ROW_HEIGHT = ROW_HEIGHT

function ChallengeModeTimeSplitsUIElement:drawSelf()
  self:drawTimeSplits()
end

function ChallengeModeTimeSplitsUIElement:drawTimeSplits()
  local totalTime = 0

  local row = 0
  for i = 1, self.challengeMode.run.stageIndex do
    if self.stageTimeQuads[i] == nil then
      self.stageTimeQuads[i] = {}
    end
    local currentStageTime = self.challengeMode.run:getStageTime(i)
    local isCurrentStage = (self.currentStageIndex and i == self.currentStageIndex)
    if isCurrentStage and self.challengeMode.match and not self.challengeMode.match.ended then
      currentStageTime = currentStageTime + (self.challengeMode.match.stacks[1].engine.stopWatch or 0)
    end
    totalTime = totalTime + currentStageTime

    if isCurrentStage then
      GraphicsUtil.setColor(0.8, 0.8, 1, 1)
    end
    GraphicsUtil.draw_time(frames_to_time_string(currentStageTime, true), 0, ROW_HEIGHT * row,
                           themes[config.theme].time_Scale)

    row = row + 1

    if isCurrentStage then
      GraphicsUtil.setColor(1, 1, 1, 1)
      break
    end
  end

  GraphicsUtil.setColor(1, 1, 0.8, 1)
  GraphicsUtil.draw_time(frames_to_time_string(totalTime, true), 0, ROW_HEIGHT * row,
                         themes[config.theme].time_Scale)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

return ChallengeModeTimeSplitsUIElement
