local DiscordCommunitySetupScene = require("client.src.scenes.DiscordCommunitySetupScene")
local UIKeyPress = require("client.src.input.UIKeyPress")
local SceneRecorder = require("client.tests.SceneRecorder")
local TestInput = require("client.tests.TestInput")
local TestUtils = require("common.tests.TestUtils")
local logger = require("common.lib.logger")

local assertEqual = TestUtils.assertEqual

---@class DiscordInvitationRecording : SceneRecording
---@field openedUrls string[] the addresses opened in the browser

-- Runs the test on a new invitation without touching the config, the sounds, the browser or the navigation stack
---@param testFunction fun(invitation: DiscordCommunitySetupScene, recording: DiscordInvitationRecording)
local function withInvitation(testFunction)
  local discordCommunityShown = config.discordCommunityShown
  local openURL = love.system.openURL
  local ok, err = pcall(SceneRecorder.run, function(sceneRecording)
    local recording = sceneRecording --[[@as DiscordInvitationRecording]]
    recording.openedUrls = {}
    love.system.openURL = function(url)
      recording.openedUrls[#recording.openedUrls + 1] = url
      return true
    end
    config.discordCommunityShown = false
    testFunction(SceneRecorder.show(DiscordCommunitySetupScene({})), recording)
  end)
  love.system.openURL = openURL
  config.discordCommunityShown = discordCommunityShown
  assert(ok, err)
end

-- The card welcomes the player under a top bar naming the game, over Next on the left and joining the server on the right,
-- selected
local function testTheCardWelcomesOverNextAndJoining()
  withInvitation(function(invitation)
    local page = invitation.page
    assert(page.card == invitation.card, "the page shows the card")
    assertEqual(invitation.heading.text, "discord_welcome_title", "The card's heading")
    assertEqual(#invitation.paragraphs, 3, "The card's paragraphs")
    assertEqual(page.topBar.heading.text, "Panel Attack", "The top bar's heading")
    assert(not page.topBar.backButton.isVisible, "the top bar has no back arrow")
    assertEqual(invitation.answers.buttons[1].title.text, "next_button", "The left answer")
    assertEqual(invitation.answers.buttons[2].title.text, "discord_join_link", "The right answer")
    assertEqual(invitation.answers.selectedButtonIndex, 2, "The answer selected")
  end)
  logger.trace("passed test testTheCardWelcomesOverNextAndJoining")
end

local function testJoiningOpensTheServerAndStays()
  withInvitation(function(invitation, recording)
    invitation.answers.buttons[2]:activate(TestInput.playerSource())
    assertEqual(recording.openedUrls[1], "https://discord.panelattack.com", "The address opened")
    assertEqual(recording.pops, 0, "The times joining left")
    assert(not config.discordCommunityShown, "joining doesn't count as going on")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds joining played")
  end)
  logger.trace("passed test testJoiningOpensTheServerAndStays")
end

local function testNextRemembersTheInvitationAndLeaves()
  withInvitation(function(invitation, recording)
    invitation.answers.buttons[1]:activate(TestInput.playerSource())
    assert(config.discordCommunityShown, "the config remembers the invitation was shown")
    assertEqual(recording.configWrites, 1, "The times the config was written")
    assertEqual(recording.pops, 1, "The times Next left")
    assertEqual(table.concat(recording.sounds, ","), "validation", "The sounds Next played")
  end)
  logger.trace("passed test testNextRemembersTheInvitationAndLeaves")
end

-- Back first moves to Next with the cancel sound, and a back there goes on as Next does
local function testBackSelectsNextThenGoesOn()
  withInvitation(function(invitation, recording)
    TestInput.dispatchToScene(invitation, UIKeyPress.BACK)
    assertEqual(invitation.answers.selectedButtonIndex, 1, "The answer selected after a back")
    assertEqual(recording.pops, 0, "The times the first back left")
    TestInput.dispatchToScene(invitation, UIKeyPress.BACK)
    assert(config.discordCommunityShown, "the config remembers the invitation was shown")
    assertEqual(recording.pops, 1, "The times the second back left")
    assertEqual(table.concat(recording.sounds, ","), "cancel,cancel", "The sounds the backs played")
  end)
  logger.trace("passed test testBackSelectsNextThenGoesOn")
end

-- The language screen over the invitation on the first run shows it in the language picked there
local function testANewLanguageReachesTheCard()
  local languageCode = Localization:get_language()
  local ok, err = pcall(withInvitation, function(invitation)
    GAME:setLanguage("FR")
    invitation:refreshLocalization()
    assertEqual(invitation.heading.shownText, loc("discord_welcome_title"), "The heading in French")
  end)
  GAME:setLanguage(languageCode)
  assert(ok, err)
  logger.trace("passed test testANewLanguageReachesTheCard")
end

logger.info("running DiscordCommunitySetupTests")
testTheCardWelcomesOverNextAndJoining()
testJoiningOpensTheServerAndStays()
testNextRemembersTheInvitationAndLeaves()
testBackSelectsNextThenGoesOn()
testANewLanguageReachesTheCard()
