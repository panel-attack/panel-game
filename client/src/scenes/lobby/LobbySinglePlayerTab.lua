local GameModes = require("common.data.GameModes")

-- The lobby's tab of the single player modes played on the server, each opening a room of its own
local LobbySinglePlayerTab = {}

---@param netClient NetClient
---@param localPlayer Player you, who play the modes
---@return MenuRowsTabOptions
function LobbySinglePlayerTab.createOptions(netClient, localPlayer)
  return {title = loc("menu_single_player"), icon = "singlePlayer", heading = function()
    if netClient.lobbyDataV2.isClosedToNewRooms then
      return loc("lb_no_new_rooms")
    end
    return nil
  end, rows = {
    {icon = "endless", title = loc("menu_endless"), subtitle = loc("menu_endless_sub"), open = function()
      netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_ENDLESS))
    end},
    {icon = "timeAttack", title = loc("menu_time_attack"), subtitle = loc("menu_time_attack_sub"), open = function()
      netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_TIME_ATTACK))
    end},
    {icon = "vsYourself", title = loc("menu_vs_yourself"), subtitle = loc("menu_vs_yourself_sub"), open = function()
      netClient:useModernStyle(localPlayer)
      netClient:requestRoom(GameModes.getPreset(GameModes.IDs.ONE_PLAYER_VS_SELF))
    end},
  }}
end

return LobbySinglePlayerTab
