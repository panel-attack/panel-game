---@class PanelAttackJoystick
---@field getGUID fun(self): string
---@field getName fun(self): string
---@field getID fun(self): integer
---@field isGamepad fun(self): boolean
---@field getGamepadMapping fun(self, button: string): string?, integer?, string? the kind, index and hat direction of the input

---@class JoystickProvider
---@field getJoysticks fun(self): PanelAttackJoystick[]
