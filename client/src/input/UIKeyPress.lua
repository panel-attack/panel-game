local class = require("common.lib.class")

-- What a player can ask of the UI with a key. Each is named for what it does and reads one of a player's configured keys,
-- so the key that does something can change here without touching the screens that read it.
--
-- A screen that gives a key a job of its own has its own press for it, even where another press reads the same key.
---@class UIKeyPress
---@field keyName string the configured key it is read from
---@field fallbackKeys string[]? keyboard keys that press too for the any-player source, each only while no configuration binds it
---@overload fun(keyName: string): UIKeyPress
local UIKeyPress = class(
---@param self UIKeyPress
---@param keyName string
function(self, keyName)
  self.keyName = keyName
  self.fallbackKeys = self.FALLBACK_KEYS[keyName]
end)

-- per configured key, so a press keeps a keyboard key wherever its configured key goes
---@type table<string, string[]>
UIKeyPress.FALLBACK_KEYS = {
  Swap1 = {"return", "kpenter", "z"}, Swap2 = {"escape", "x", "backspace"},
  Up = {"up"}, Down = {"down"}, Left = {"left"}, Right = {"right"},
}
-- keys held along with others for a shortcut, which are no press of their own for a screen that goes on at any key
---@type table<string, boolean>
UIKeyPress.MODIFIER_KEYS = {lalt = true, ralt = true, lctrl = true, rctrl = true, lshift = true, rshift = true, lgui = true, rgui = true}

UIKeyPress.SELECT = UIKeyPress("Swap1")
UIKeyPress.BACK = UIKeyPress("Swap2")
UIKeyPress.UP = UIKeyPress("Up")
UIKeyPress.DOWN = UIKeyPress("Down")
UIKeyPress.LEFT = UIKeyPress("Left")
UIKeyPress.RIGHT = UIKeyPress("Right")

-- turning the pages of a grid
UIKeyPress.PREVIOUS_PAGE = UIKeyPress("Raise1")
UIKeyPress.NEXT_PAGE = UIKeyPress("Raise2")
-- moving through a long text or list by its height
UIKeyPress.SCROLL_PAGE_UP = UIKeyPress("Left")
UIKeyPress.SCROLL_PAGE_DOWN = UIKeyPress("Right")

UIKeyPress.PAUSE = UIKeyPress("Start")

-- picking a row of a list up to move it, and dropping it again
UIKeyPress.MOVE_ROW = UIKeyPress("TauntUp")
UIKeyPress.SHOW_SIMILAR_REPLAYS = UIKeyPress("TauntDown")

UIKeyPress.RESET_PUZZLE = UIKeyPress("TauntUp")
UIKeyPress.SHOW_PUZZLE_HELP = UIKeyPress("TauntDown")

UIKeyPress.REPLAY_ADVANCE_FRAME = UIKeyPress("Swap1")
UIKeyPress.REPLAY_FASTER = UIKeyPress("Right")
UIKeyPress.REPLAY_SLOWER = UIKeyPress("Left")

return UIKeyPress
