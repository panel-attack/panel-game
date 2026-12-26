local PATH = (...):gsub('%.[^%.]+$', '')
local UIElement = require(PATH .. ".UIElement")
local ImageContainer = require(PATH .. ".ImageContainer")
local LeagueRatingCaption = require(PATH .. ".LeagueRatingCaption")
local Layout = require(PATH .. ".Layout")
local class = require("common.lib.class")

---@class LeagueRatingPictureOptions : UiElementOptions
---@field size number the width and height of the picture
---@field fontSize integer the rating's

-- The picture of a player's league with their rating over it, or the rating alone in the picture's room without a league.
---@class LeagueRatingPicture : UiElement
---@field size number
---@field fontSize integer
---@field picture ImageContainer? the picture of the league, nil without a league or where the theme has none for it
---@field caption LeagueRatingCaption? nil until there is a rating to show
---@overload fun(options: LeagueRatingPictureOptions): LeagueRatingPicture
local LeagueRatingPicture = class(
---@param self LeagueRatingPicture
---@param options LeagueRatingPictureOptions
function(self, options)
  self.size = options.size
  self.fontSize = options.fontSize
  self:setLayoutRule("sizing", Layout.fixedSize(options.size, options.size))
end, UIElement)
LeagueRatingPicture.TYPE = "LeagueRatingPicture"

---@param rating number|string the player's rating, or their progress while they are in placement
---@param leagueName string? the name of the rating's league, nil without one
function LeagueRatingPicture:showRating(rating, leagueName)
  while #self.children > 0 do
    self.children[1]:detach()
  end
  self.picture = nil
  local image = leagueName and GAME.theme:loadLeaguePicture(leagueName)
  local captionRoom = self
  if image then
    captionRoom = ImageContainer({image = image, layoutRules = {sizing = Layout.fixedSize(self.size, self.size)}})
    self.picture = captionRoom
    self:addChild(captionRoom)
  end
  self.caption = LeagueRatingCaption({rating = rating, leagueName = leagueName, fontSize = self.fontSize})
  captionRoom:addChild(self.caption)
end

return LeagueRatingPicture
