local RendererFallbackSetupScene = require("client.src.scenes.RendererFallbackSetupScene")
local RendererSetting = require("client.src.graphics.RendererSetting")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

-- Runs the test on a new prompt about a restart on OpenGL without touching the config, the sounds or the navigation stack
---@param testFunction fun(prompt: RendererFallbackSetupScene, recording: SceneRecording)
local function withPrompt(testFunction)
  local renderer = config.renderer
  local ok, err = pcall(SceneRecorder.run, function(recording)
    testFunction(SceneRecorder.show(RendererFallbackSetupScene({rendererName = "OpenGL"})), recording)
  end)
  config.renderer = renderer
  assert(ok, err)
end

-- The card asks whether to keep the renderer the game restarted on, under a top bar naming the game, with the answers to try
-- Vulkan again on the left and to keep it on the right, selected
local function testTheCardAsksWhetherToKeepTheRenderer()
  withPrompt(function(prompt)
    local page = prompt.page
    assert(prompt.menuRows.card == prompt.card, "the page shows the card")
    assertEqual(assert(prompt.message.replacementTable)[1], "OpenGL", "The renderer the message names")
    assertEqual(page.topBar.heading.text, "Panel Attack", "The top bar's heading")
    assert(not page.topBar.backButton.isVisible, "the top bar has no back arrow")
    assertEqual(prompt.answers.buttons[1].title.text, "renderer_fallback_try_again", "The left answer")
    assertEqual(prompt.answers.buttons[2].title.text, "renderer_fallback_keep", "The right answer")
    assertEqual(prompt.answers.selectedButtonIndex, 2, "The answer selected")
  end)
  logger.trace("passed test testTheCardAsksWhetherToKeepTheRenderer")
end

local function testKeepingSavesOpenGLAndLeaves()
  withPrompt(function(prompt, recording)
    prompt.answers.buttons[2]:activate(TestInput.playerSource())
    assertEqual(config.renderer, RendererSetting.OPENGL, "The renderer saved")
    assertEqual(recording.configWrites, 1, "The times the config was written")
    assertEqual(recording.pops, 1, "The times the prompt left")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds keeping played")
  end)
  logger.trace("passed test testKeepingSavesOpenGLAndLeaves")
end

local function testTryingAgainLeavesTheRendererAsItWas()
  withPrompt(function(prompt, recording)
    config.renderer = RendererSetting.AUTO
    prompt.answers.buttons[1]:activate(TestInput.playerSource())
    assertEqual(config.renderer, RendererSetting.AUTO, "The renderer")
    assertEqual(recording.configWrites, 0, "The times the config was written")
    assertEqual(recording.pops, 1, "The times the prompt left")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds trying again played")
  end)
  logger.trace("passed test testTryingAgainLeavesTheRendererAsItWas")
end

-- Back first moves to trying Vulkan again with the cancel sound, and a back there tries it
local function testBackSelectsTryingAgainThenTriesIt()
  withPrompt(function(prompt, recording)
    TestInput.dispatchToScene(prompt, UIKeyPress.BACK)
    assertEqual(prompt.answers.selectedButtonIndex, 1, "The answer selected after a back")
    assertEqual(recording.pops, 0, "The times the first back left")
    TestInput.dispatchToScene(prompt, UIKeyPress.BACK)
    assertEqual(recording.pops, 1, "The times the second back left")
    assertEqual(recording.configWrites, 0, "The times the config was written")
    assertEqual(table.concat(recording.sounds, ","), "cancel,cancel", "The sounds the backs played")
  end)
  logger.trace("passed test testBackSelectsTryingAgainThenTriesIt")
end

logger.info("running RendererFallbackSetupTests")
testTheCardAsksWhetherToKeepTheRenderer()
testKeepingSavesOpenGLAndLeaves()
testTryingAgainLeavesTheRendererAsItWas()
testBackSelectsTryingAgainThenTriesIt()
