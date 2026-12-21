local DebugSettings = require("client.src.debug.DebugSettings")
local MatchSetupScene = require("client.src.scenes.MatchSetupScene")
local CharacterSelect2pScene = require("client.src.scenes.CharacterSelect2pScene")
local CharacterSelectVsSelfScene = require("client.src.scenes.CharacterSelectVsSelfScene")
local CharacterSelectChallengeScene = require("client.src.scenes.CharacterSelectChallengeScene")
local EndlessMenuScene = require("client.src.scenes.EndlessMenuScene")
local TimeAttackMenuScene = require("client.src.scenes.TimeAttackMenuScene")

---@type table<string, table> the scene class of each mode before MatchSetupScene, by the mode's name
local OLD_SCENES_BY_MODE_NAME = {
  VS = CharacterSelect2pScene,
  ["2p_timeattack"] = CharacterSelect2pScene,
  training = CharacterSelectVsSelfScene,
  vsSelf = CharacterSelectVsSelfScene,
  endless = EndlessMenuScene,
  timeattack = TimeAttackMenuScene,
  challenge = CharacterSelectChallengeScene,
}

-- Picks the scene a room's players set up their matches on.
---@class MatchSetupScenes
local MatchSetupScenes = {}

---@param room BattleRoom
---@return Scene
function MatchSetupScenes.createForRoom(room)
  if DebugSettings.shouldUseColumnCharacterSelect() then
    return MatchSetupScene({battleRoom = room})
  end
  local sceneClass = assert(OLD_SCENES_BY_MODE_NAME[room.mode.name], "no scene sets up the mode " .. tostring(room.mode.name))
  return sceneClass({battleRoom = room})
end

return MatchSetupScenes
