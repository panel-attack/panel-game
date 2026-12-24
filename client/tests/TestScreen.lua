local UIElement = require("client.src.ui.UIElement")
local Layout = require("client.src.ui.Layout")

-- A screen for a scene or element a test makes on its own: a root of the canvas's size, as the game's ui root is, so what is
-- on it is sized and laid out as it is in the game
local TestScreen = {}

-- Puts the element on a new screen, the canvas's size unless given one, and returns the screen
---@param element UiElement
---@param width number? the canvas's width when nil
---@param height number? the canvas's height when nil
---@return UiElement screen
function TestScreen.put(element, width, height)
  if not width or not height then
    width, height = GAME:getCanvasSize()
  end
  local screen = UIElement({layoutRules = {sizing = Layout.fixedSize(width, height)}})
  screen:addChild(element)
  return screen
end

---@param scene Scene
local function layOutOnNewScreen(scene)
  scene.uiRoot:setVisibility(true)
  TestScreen.put(scene.uiRoot)
  scene:layOut()
end

-- Puts the scene's ui on a new screen of the canvas's size, as the navigation stack puts the scene it shows on the game's,
-- and lays it out
---@generic T : Scene
---@param scene T
---@return T scene
function TestScreen.layOutScene(scene)
  layOutOnNewScreen(scene)
  return scene
end

-- Returns the label under the element that shows the text
---@param element UiElement
---@param text string
---@return UiElement?
function TestScreen.findLabel(element, text)
  if element.TYPE == "Label" and element.shownText == text then
    return element
  end
  for _, child in ipairs(element.children) do
    local label = TestScreen.findLabel(child, text)
    if label then
      return label
    end
  end
end

return TestScreen
