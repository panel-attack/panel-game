local KeyDataEncoding = require("common.data.KeyDataEncoding")
local TouchDataEncoding = require("common.data.TouchDataEncoding")

-- The encodings of what players press, by their input method
local InputEncoding = {
  BY_INPUT_METHOD = {controller = KeyDataEncoding, touch = TouchDataEncoding},
}

-- Returns if any of the inputs is a press, which giving up isn't
---@param inputs string[] one for each frame
---@param inputMethod InputMethod
---@return boolean
function InputEncoding.hasPressedAnything(inputs, inputMethod)
  local idleInput = InputEncoding.BY_INPUT_METHOD[inputMethod].idle
  for _, input in ipairs(inputs) do
    if input ~= idleInput and input ~= KeyDataEncoding.giveUp then
      return true
    end
  end
  return false
end

return InputEncoding
