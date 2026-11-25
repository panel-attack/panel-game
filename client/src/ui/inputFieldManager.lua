local input = require("client.src.inputManager")

-- receives love events and passes them to the correct inputField object
local inputFieldManager = {
  -- weak so a field leaving with its scene does not have to unregister first
  inputFields = setmetatable({}, {__mode = "v"}),
  selectedInputField = nil
}

function inputFieldManager.update()
  if not inputFieldManager.selectedInputField or not inputFieldManager.selectedInputField.isEnabled then
    return
  end

  if input.allKeys:isPressedWithRepeat("backspace") then
    inputFieldManager.selectedInputField:onBackspace()
  end
  
  if input.allKeys:isPressedWithRepeat("left") then
    inputFieldManager.selectedInputField:onMoveCursor(-1)
  end
  
  if input.allKeys:isPressedWithRepeat("right") then
    inputFieldManager.selectedInputField:onMoveCursor(1)
  end

  if input.allKeys.isDown["return"] then
    inputFieldManager.selectedInputField:confirm()
  elseif input.allKeys.isDown["escape"] then
    inputFieldManager.selectedInputField:cancel()
  end
end

function inputFieldManager.textInput(t)
  if inputFieldManager.selectedInputField and inputFieldManager.selectedInputField.isEnabled then
    inputFieldManager.selectedInputField:textInput(t)
  end
end

return inputFieldManager