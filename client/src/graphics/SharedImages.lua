local class = require("common.lib.class")
local GraphicsUtil = require("client.src.graphics.graphics_util")

-- The images builds of animation data draw, each loaded the first time a build draws it, so the drawables drawing it
-- share one texture and LÖVE can batch them. Made with SharedImages.standIns, it gives one stand-in image in place of
-- every image it finds, for builds that only check the data can be built.
---@class SharedImages
---@field givesStandIns boolean whether it gives the stand-in in place of each image it finds
---@field loaded table<string, {texture: love.Texture, wrap: string}> the images given so far by file path as the data writes it
---@overload fun(): SharedImages
local SharedImages = class(
---@param self SharedImages
function(self)
  self.givesStandIns = false
  self.loaded = {}
end)

-- the image stand-ins give, made the first time one is given
local standIn

-- Returns shared images that load no image, giving a stand-in for each image that is there
---@return SharedImages
function SharedImages.standIns()
  local images = SharedImages()
  images.givesStandIns = true
  return images
end

-- Returns the image at the path and name, or the stand-in for it, or nil if there is no file of it
---@param images SharedImages
---@param pathAndName string
---@return love.Texture?
local function imageAt(images, pathAndName)
  if not images.givesStandIns then
    return GraphicsUtil.loadImageFromSupportedExtensions(pathAndName)
  end
  if not GraphicsUtil.findImageFile(pathAndName) then
    return nil
  end
  standIn = standIn or GraphicsUtil.newTransparentImage()
  return standIn
end

-- Returns the image a file path names, from the first of the root folders that has it, loaded only the first time. Adds a problem
-- and returns nil if none of them has it, or if it was given with the other wrap.
---@param rootFolders string[] the folders image file paths are written from, each tried in order
---@param filePath string the image path as the file writes it, without extension
---@param wrap string "clamp" or "repeat"
---@param problems string[]
---@return love.Texture?
function SharedImages:get(rootFolders, filePath, wrap, problems)
  local loaded = self.loaded[filePath]
  if loaded then
    if loaded.wrap ~= wrap then
      problems[#problems + 1] = "The image " .. filePath .. " is used with both " .. loaded.wrap .. " and " .. wrap ..
        " wrap, use one wrap per image"
      return nil
    end
    return loaded.texture
  end

  local texture
  for _, rootFolder in ipairs(rootFolders) do
    texture = imageAt(self, rootFolder .. filePath)
    if texture then
      break
    end
  end
  if not texture then
    problems[#problems + 1] = "The image " .. filePath .. " is in none of " .. table.concat(rootFolders, " or ")
    return nil
  end
  if wrap == "repeat" then
    texture:setWrap("repeat", "repeat")
  end
  self.loaded[filePath] = {texture = texture, wrap = wrap}
  return texture
end

return SharedImages
