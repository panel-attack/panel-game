-- import is getting "live replaced" for intellisense via the lua LS plugin so the editor incorrectly detects it as unused-local
-- but without lua LS it is a real function that manages the relative require
---@diagnostic disable-next-line: unused-local
local import = require("common.lib.import")

--[[
tag each with
---@source relative path
that way "Go to source" on an import of ui elsewhere will lead to the respective source instead of this file
the "./" is assumed given for relative paths but it's still a path so adding the file extension is necessary
when addressing files in subdirectories of ui use forward slashes as the path separator
https://luals.github.io/wiki/annotations/#source

Intellisense for constructors that have their constructor annotated usually works fine if you type
ui.UiElement({})
and then navigate back into the {} and hit Ctrl+Space for suggestions

"Go to source" on functions will work after annotating either
---@operator call(argType): classname
or
---@overload fun(options: argType): classname
on the class itself as luaLS only then correctly infers the return from the constructor
]]


local ui = {
  ---@source ArrowButton.lua
  ArrowButton = import("./ArrowButton"),
  ---@source BackingPanel.lua
  BackingPanel = import("./BackingPanel"),
  ---@source BoolSelector.lua
  BoolSelector = import("./BoolSelector"),
  ---@source Button.lua
  Button = import("./Button"),
  ---@source ButtonGroup.lua
  ButtonGroup = import("./ButtonGroup"),
  ---@source ButtonGroupMenuItem.lua
  ButtonGroupMenuItem = import("./ButtonGroupMenuItem"),
  ---@source ButtonMenuItem.lua
  ButtonMenuItem = import("./ButtonMenuItem"),
  ---@source ButtonRowMenuItem.lua
  ButtonRowMenuItem = import("./ButtonRowMenuItem"),
  ---@source Carousel.lua
  Carousel = import("./Carousel"),
  ---@source ChangeInputButton.lua
  ChangeInputButton = import("./ChangeInputButton"),
  ---@source ConfirmOverlay.lua
  ConfirmOverlay = import("./ConfirmOverlay"),
  ---@source ConnectionWarning.lua
  ConnectionWarning = import("./ConnectionWarning"),
  ---@source FieldMenuItem.lua
  FieldMenuItem = import("./FieldMenuItem"),
  ---@source FieldSuggestionList.lua
  FieldSuggestionList = import("./FieldSuggestionList"),
  ---@source Grid.lua
  Grid = import("./Grid"),
  ---@source GridCursor.lua
  GridCursor = import("./GridCursor"),
  ---@source HintBar.lua
  HintBar = import("./HintBar"),
  ---@source HintGlyph.lua
  HintGlyph = import("./HintGlyph"),
  ---@source ImageButton.lua
  ImageButton = import("./ImageButton"),
  ---@source ImageContainer.lua
  ImageContainer = import("./ImageContainer"),
  ---@source InputField.lua
  InputField = import("./InputField"),
  ---@source KeyBindingMenuItem.lua
  KeyBindingMenuItem = import("./KeyBindingMenuItem"),
  ---@source Label.lua
  Label = import("./Label"),
  ---@source LeaderboardHeader.lua
  LeaderboardHeader = import("./LeaderboardHeader"),
  ---@source LeaderboardMenuItem.lua
  LeaderboardMenuItem = import("./LeaderboardMenuItem"),
  ---@source LeagueRatingCaption.lua
  LeagueRatingCaption = import("./LeagueRatingCaption"),
  ---@source LevelSlider.lua
  LevelSlider = import("./LevelSlider"),
  ---@source Menu.lua
  Menu = import("./Menu"),
  ---@source MenuButtonGroup.lua
  MenuButtonGroup = import("./MenuButtonGroup"),
  ---@source MenuButtonGroupChoice.lua
  MenuButtonGroupChoice = import("./MenuButtonGroupChoice"),
  ---@source MenuButtonGroupDivider.lua
  MenuButtonGroupDivider = import("./MenuButtonGroupDivider"),
  ---@source MenuCard.lua
  MenuCard = import("./MenuCard"),
  ---@source MenuCardTile.lua
  MenuCardTile = import("./MenuCardTile"),
  ---@source MenuItem.lua
  MenuItem = import("./MenuItem"),
  ---@source MenuItemBadge.lua
  MenuItemBadge = import("./MenuItemBadge"),
  ---@source MenuItemCheck.lua
  MenuItemCheck = import("./MenuItemCheck"),
  ---@source MenuPage.lua
  MenuPage = import("./MenuPage"),
  ---@source MenuRows.lua
  MenuRows = import("./MenuRows"),
  ---@source MenuSectionHeading.lua
  MenuSectionHeading = import("./MenuSectionHeading"),
  ---@source MenuSlider.lua
  MenuSlider = import("./MenuSlider"),
  ---@source MenuSwitch.lua
  MenuSwitch = import("./MenuSwitch"),
  ---@source MenuTabs.lua
  MenuTabs = import("./MenuTabs"),
  ---@source ModMenuItem.lua
  ModMenuItem = import("./ModMenuItem"),
  ---@source MultiPlayerSelectionWrapper.lua
  MultiPlayerSelectionWrapper = import("./MultiPlayerSelectionWrapper"),
  ---@source PagedUniGrid.lua
  PagedUniGrid = import("./PagedUniGrid"),
  ---@source PanelCarousel.lua
  PanelCarousel = import("./PanelCarousel"),
  ---@source PillMenuItem.lua
  PillMenuItem = import("./PillMenuItem"),
  ---@source PixelFontLabel.lua
  PixelFontLabel = import("./PixelFontLabel"),
  ---@source PopupPicker.lua
  PopupPicker = import("./PopupPicker"),
  ---@source PopupPickerMenuItem.lua
  PopupPickerMenuItem = import("./PopupPickerMenuItem"),
  ---@source PopupPickerList.lua
  PopupPickerList = import("./PopupPickerList"),
  ---@source RoundIconButton.lua
  RoundIconButton = import("./RoundIconButton"),
  ---@source ScreenBar.lua
  ScreenBar = import("./ScreenBar"),
  ---@source ScrollContainer.lua
  ScrollContainer = import("./ScrollContainer"),
  ---@source ScrollText.lua
  ScrollText = import("./ScrollText"),
  ---@source SettingRows.lua
  SettingRows = import("./SettingRows"),
  ---@source Slider.lua
  Slider = import("./Slider"),
  ---@source SliderMenuItem.lua
  SliderMenuItem = import("./SliderMenuItem"),
  ---@source StackElement.lua
  StackElement = import("./StackElement"),
  ---@source StackPanel.lua
  StackPanel = import("./StackPanel"),
  ---@source StageCarousel.lua
  StageCarousel = import("./StageCarousel"),
  ---@source SwitchMenuItem.lua
  SwitchMenuItem = import("./SwitchMenuItem"),
  ---@source TabsMenuItem.lua
  TabsMenuItem = import("./TabsMenuItem"),
  ---@source TextButton.lua
  TextButton = import("./TextButton"),
  ---@source TopBar.lua
  TopBar = import("./TopBar"),
  ---@source UiElement.lua
  UiElement = import("./UIElement"),
  ---@source ValueLabel.lua
  ValueLabel = import("./ValueLabel"),
}

return ui