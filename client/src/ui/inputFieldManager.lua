local input = require("client.src.inputManager")

-- receives love events and passes them to the correct inputField object
---@class InputFieldManager
---@field inputFields table<string, InputField> each field on screen by its ID
---@field selectedInputField InputField? the field being edited, which typed text goes to
local inputFieldManager = {
  -- weak so a field leaving with its scene does not have to unregister first
  inputFields = setmetatable({}, {__mode = "v"}),
  selectedInputField = nil
}

function inputFieldManager.update()
  local field = inputFieldManager.selectedInputField
  if not field or not field.isEnabled then
    return
  end

  if input.allKeys:isPressedWithRepeat("backspace") then
    field:onBackspace()
  end
  
  if input.allKeys:isPressedWithRepeat("left") then
    field:onMoveCursor(-1)
  end
  
  if input.allKeys:isPressedWithRepeat("right") then
    field:onMoveCursor(1)
  end

  if input.allKeys.isDown["return"] then
    field:confirm()
  elseif input.allKeys.isDown["escape"] then
    field:cancel()
  end
end

function inputFieldManager.textInput(t)
  local field = inputFieldManager.selectedInputField
  if field and field.isEnabled then
    field:textInput(t)
  end
end

return inputFieldManager