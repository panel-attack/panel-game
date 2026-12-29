local ModValidationScene = require("client.src.scenes.ModValidationScene")
local ModLoader = require("client.src.mods.ModLoader")
local Theme = require("client.src.mods.Theme")

-- Each problem of an invalid mod is on its own line under the mod, so a theme with several problems lists them all
local function testEachProblemOfAModIsOnItsOwnLine()
  local theme = {id = "Broken", path = "themes/Broken"}

  local text = ModValidationScene.describeInvalidMods({[theme] = "The fonts are wrong\nThe text colors are wrong"})

  assert(text:find("Failed to validate mod Broken at path themes/Broken:\n- The fonts are wrong\n- The text colors are wrong\n", 1, true),
         "Each problem should be a line of its own under the mod, got: " .. text)
end

-- The mods are listed in the order of their paths, so the screen reads the same each time the game starts
local function testModsAreListedInPathOrder()
  local later = {id = "B", path = "themes/B"}
  local earlier = {id = "A", path = "themes/A"}

  local text = ModValidationScene.describeInvalidMods({[later] = "wrong", [earlier] = "wrong"})

  assert(text:find("themes/A", 1, true) < text:find("themes/B", 1, true), "The mods should be in path order, got: " .. text)
end

-- A file of the player's that can't be used, such as a broken attack file, is listed by its path like a mod
local function testAnInvalidFileIsListedByItsPath()
  local invalidMods = ModLoader.invalidMods
  ModLoader.invalidMods = {}
  ModLoader.setInvalidFiles("training", {["training/cutOff.json"] = "it isn't valid JSON"})
  local text = ModValidationScene.describeInvalidMods(ModLoader.invalidMods)
  ModLoader.invalidMods = invalidMods

  assert(text:find("Failed to validate file cutOff.json at path training/cutOff.json:\n- it isn't valid JSON\n", 1, true),
         "The file should be listed by its name and path, got: " .. text)
end

-- The scene shows the mods that were found invalid
local function testTheSceneListsTheInvalidMods()
  local invalidMods = ModLoader.invalidMods
  ModLoader.invalidMods = {[{id = "Broken", path = "themes/Broken"}] = "The fonts are wrong"}
  local ok, scene = pcall(function()
    return ModValidationScene()
  end)
  ModLoader.invalidMods = invalidMods
  assert(ok, scene)

  local text = scene.warningLabel.text
  assert(text:find("- The fonts are wrong", 1, true), "The scene should list the mod's problem, got: " .. text)
end

-- The warning is written in the theme's strong font, kept off the screen's edges, and left with a button every input can select,
-- touch included, rather than a key only a keyboard has
local function testTheWarningIsLeftWithAContinueButton()
  local invalidMods = ModLoader.invalidMods
  ModLoader.invalidMods = {[{id = "Broken", path = "themes/Broken"}] = "The fonts are wrong"}
  local scene = ModValidationScene()
  ModLoader.invalidMods = invalidMods

  assert(scene.warningLabel.fontName == Theme.FONT_NAMES.STRONG, "The warning should be in the strong font, got: " ..
         tostring(scene.warningLabel.fontName))
  local padding = scene.uiRoot.children[1].layoutRules.padding
  assert(padding and (padding.left or 0) > 0 and (padding.right or 0) > 0 and (padding.top or 0) > 0 and (padding.bottom or 0) > 0,
         "The warning should be padded on every side")
  assert(not scene.warningLabel.text:find("Escape", 1, true), "The warning shouldn't name a keyboard key, got: " ..
         scene.warningLabel.text)

  local popped = false
  local navigationStack = GAME.navigationStack
  GAME.navigationStack = {pop = function() popped = true end}
  scene.continueButton:onClick()
  GAME.navigationStack = navigationStack
  assert(popped, "Selecting Continue should leave the warning")
end

-- The screen is in the player's language, and names each mod and its path in all of them
local function testTheWarningIsTranslated()
  for _, languageCode in ipairs(Localization:get_list_codes()) do
    for _, key in ipairs({"mod_errors_mod", "mod_errors_file"}) do
      local text = Localization.localize(languageCode, key, "Broken", "themes/Broken")
      assert(text:find("Broken", 1, true) and text:find("themes/Broken", 1, true), key .. " in " .. languageCode .. " is " .. text)
    end
    for _, key in ipairs({"mod_errors_left_out", "hint_continue"}) do
      local text = Localization.localize(languageCode, key)
      assert(text:sub(1, 1) ~= "#", key .. " has no " .. languageCode .. " translation")
    end
  end
end

testEachProblemOfAModIsOnItsOwnLine()
testTheWarningIsTranslated()
testModsAreListedInPathOrder()
testAnInvalidFileIsListedByItsPath()
testTheSceneListsTheInvalidMods()
testTheWarningIsLeftWithAContinueButton()
