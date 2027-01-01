local utf8 = require("common.lib.utf8Additions")
local consts = require("common.engine.consts")
local logger = require("common.lib.logger")
local FileUtils = require("client.src.FileUtils")
local system = require("client.src.system")
local ClipStack = require("client.src.graphics.ClipStack")

-- Utility methods for drawing
local GraphicsUtil = {
  -- the global font's file, nil for LÖVE's own font, and the files of the letters it lacks, see setGlobalFont
  fontFile = nil,
  ---@type string[]
  fontFallbackPaths = {},
  fontSize = 12,
  fontDpiScale = 1,
  -- LÖVE's own font by size, the global font before one is set
  ---@type table<integer, love.Font>
  fontCache = {},
  -- the fonts made from a font file, by file and size
  ---@type table<string, love.Font>
  fileFontCache = {},
  -- each font file's contents, read once for all its sizes
  ---@type table<string, love.FileData>
  fontFileData = {},
  -- the fonts with fallbacks: by font file, then by fallback list, then by size
  ---@type table<string, table<string[], table<integer, love.Font>>>
  fallbackFontCache = {},
  -- what each font getFontWithFallbacks made reads its characters' shapes from, for getGlyphInk
  ---@type table<love.Font, {fontPaths: (string|false)[], size: integer, inkByCharacter: table<string, number[]>}>
  fontGlyphSources = setmetatable({}, {__mode = "k"}),
  -- the rasterizers getGlyphInk measures characters with, by font file, size and canvas scale
  ---@type table<string, love.Rasterizer>
  rasterizerCache = {},
  ---@type love.Quad[]
  quadPool = {},
  -- the clips limiting what is drawn; push a shape before drawing inside it and pop it after
  clipStack = ClipStack()
}

-- a local table to quickly crosscheck whether a quad is in the quadpool or not by using the quad as the index
-- the calling code can always try to release the same quad twice and by keeping a reference we can make sure that doesn't happen
---@type table<love.Quad, true?>
local quadReference = {}

---@class PixelFontMap
---@field charWidth number
---@field charHeight number
---@field atlas love.Texture
---@field charToQuad table<string, love.Quad>

---@param characters string
---@param atlas love.Texture
---@return PixelFontMap
function GraphicsUtil.createPixelFontMap(characters, atlas)
  local pixelFontMap = { atlas = atlas, charToQuad = {}}

  local atlasWidth, atlasHeight = atlas:getDimensions()
  local charWidth = atlasWidth / characters:len()

  pixelFontMap.charWidth = charWidth
  pixelFontMap.charHeight = atlasHeight

  for i = 1, characters:len() do
    local char = characters:sub(i, i)
    pixelFontMap.charToQuad[char] = GraphicsUtil:newRecycledQuad((i - 1) * charWidth, 0, charWidth, atlasHeight, atlasWidth, atlasHeight)
  end

  return pixelFontMap
end

function GraphicsUtil.privateLoadImage(path_and_name)
  local image = nil
  local status = pcall(
    function()
      image = love.graphics.newImage(path_and_name)
    end
  )
  if image == nil then
    return nil
  end
  logger.trace("loaded asset: " .. path_and_name)
  return image
end

-- Art at half its expected size or smaller is pixel art and gets nearest, anything bigger gets linear.
-- The expected size is the size the art is drawn at on the 1x canvas, a nil dimension is not checked.
-- Art without an expected size gets linear.
---@param texture love.Texture
---@param expectedWidth number?
---@param expectedHeight number?
function GraphicsUtil.setFilterForExpectedSize(texture, expectedWidth, expectedHeight)
  local isPixelArt = expectedWidth ~= nil or expectedHeight ~= nil
  if expectedWidth and texture:getPixelWidth() * 2 > expectedWidth then
    isPixelArt = false
  end
  if expectedHeight and texture:getPixelHeight() * 2 > expectedHeight then
    isPixelArt = false
  end
  if isPixelArt then
    texture:setFilter("nearest", "nearest")
  else
    texture:setFilter("linear", "linear")
  end
end

-- Art combined from several textures is pixel art only if every texture is.
---@param textures table<any, love.Texture> may have gaps, like a panel set's singles
---@return love.FilterMode
function GraphicsUtil.combinedFilter(textures)
  for _, texture in pairs(textures) do
    if texture:getFilter() == "linear" then
      return "linear"
    end
  end
  return "nearest"
end

-- A one pixel transparent image, standing in for an image that isn't loaded, such as an image file that is there but cannot be
-- loaded
---@return love.Texture
function GraphicsUtil.newTransparentImage()
  return love.graphics.newImage(love.image.newImageData(1, 1))
end

local supportedScales = {3, 2, 1}
-- Returns the file an image is in: the first supported extension and scale there is a file of the image's path and name in, with
-- that scale
---@param pathAndName string the image's path and name, without its scale or extension
---@return string? fileName nil if there is no file of the image
---@return integer? scale
function GraphicsUtil.findImageFile(pathAndName)
  for _, extension in ipairs(FileUtils.SUPPORTED_IMAGE_FORMATS) do
    for _, scale in ipairs(supportedScales) do
      local scaleSuffix = scale == 1 and "" or "@" .. scale .. "x"
      local fileName = pathAndName .. scaleSuffix .. extension
      if FileUtils.exists(fileName) then
        return fileName, scale
      end
    end
  end
  return nil
end

---@param pathAndName string
---@param expectedWidth number? the width the art is drawn at on the 1x canvas
---@param expectedHeight number? the height the art is drawn at on the 1x canvas
---@return love.Texture?
function GraphicsUtil.loadImageFromSupportedExtensions(pathAndName, expectedWidth, expectedHeight)
  local fileName, scale = GraphicsUtil.findImageFile(pathAndName)
  if not fileName then
    return nil
  end

  local result = GraphicsUtil.privateLoadImage(fileName)
  if result then
    assert(result:getDPIScale() == scale, "The image " .. pathAndName .. " wasn't created with the scale: " .. scale .. " did you make sure the width and height are divisible by the scale?")
    GraphicsUtil.setFilterForExpectedSize(result, expectedWidth, expectedHeight)
    return result
  end

  logger.error("Error loading image: " .. fileName .. " Check it is valid and try resaving it in an image editor. If you are not the owner please get them to update it or download the latest version.")
  return GraphicsUtil.newTransparentImage()
end

-- Draws an image, texture or canvas at the given spot
function GraphicsUtil.draw(img, x, y, rot, xScale, yScale, offsetX, offsetY)
  love.graphics.draw(img, x, y, rot, xScale, yScale, offsetX, offsetY)
end

-- Draws the given string with the given pixel font image atlas
-- string - the string to draw
-- atlas - the image to use as the pixel font
-- font map - a dictionary of a character mapped to the column number in the pixel font image
---@param str string
---@param fontMap PixelFontMap
---@param x number
---@param y number
---@param xScale number?
---@param yScale number?
---@param align ("left" | "center" | "right" | nil)
---@param characterSpacing integer
function GraphicsUtil.drawPixelFont(str, fontMap, x, y, xScale, yScale, align, characterSpacing)
  xScale = xScale or 1
  yScale = yScale or 1
  align = align or "left"
  fontMap = fontMap or themes[config.theme].fontMaps.pixelFontBlue

  characterSpacing = characterSpacing or 2
  local characterDistanceScaled = (fontMap.charWidth + characterSpacing) * xScale

  if str == nil or fontMap.charWidth == nil or fontMap.charHeight == nil then
    logger.error("Error initalizing draw pixel font")
    return
  end

  str = tostring(str)

  for i = 1, #str, 1 do
    local character = str:sub(i,i):upper()
    if character and character ~= " " then

      local characterIndex = i - 1
      local characterX = x + (characterIndex * characterDistanceScaled)
      if align == "center" then
        characterX = x + ((characterIndex-(#str/2))*characterDistanceScaled)
      elseif align == "right" then
        characterX = x + ((characterIndex-#str)*characterDistanceScaled)
      end

      GraphicsUtil.drawQuad(fontMap.atlas, fontMap.charToQuad[character], characterX, y, 0, xScale, yScale)

    end
  end

end

-- Draws a time centered horizontally using the theme's time pixel font which is 0-9, then : then '
function GraphicsUtil.draw_time(time, x, y, scale)
  GraphicsUtil.drawPixelFont(time, themes[config.theme].fontMaps.time, x, y, scale, scale, "center", 0)
end

local maxQuadPool = 100
-- Creates a new quad, recycling one if one exists in the pool to reduce memory.
---@param x number
---@param y number
---@param width number
---@param height number
---@param sw number Reference width of the texture the quad is used with
---@param sh number Reference height of the texture the quad is used with
---@return love.Quad
function GraphicsUtil:newRecycledQuad(x, y, width, height, sw, sh)
  local result = nil
  if #self.quadPool == 0 then
    result = love.graphics.newQuad(x, y, width, height, sw, sh)
  else
    result = self.quadPool[#self.quadPool]
    quadReference[result] = nil
    self.quadPool[#self.quadPool] = nil
    result:setViewport(x, y, width, height, sw, sh)
  end

  return result
end

-- Stop using a quad and add it to the pool for reuse
---@param quad love.Quad?
function GraphicsUtil:releaseQuad(quad)
  if quad then
    if quadReference[quad] then
      logger.warn("Tried to release quad that is already in quad pool")
    elseif #self.quadPool >= maxQuadPool then
      quad:release()
    else
      quadReference[quad] = true
      self.quadPool[#self.quadPool+1] = quad
    end
  end
end

-- Draws an image at the given position, using the quad for the viewport
function GraphicsUtil.drawQuad(image, quad, x, y, rotation, xScale, yScale, xOffset, yOffset, mirror)
  if mirror and mirror == 1 then
    local qX, qY, qW, qH = quad:getViewport()
    x = x - (qW*xScale)
  end

  love.graphics.draw(image, quad, x, y, rotation, xScale, yScale, xOffset, yOffset)
end

-- Returns the least scale a background made for the 1280x720 canvas is drawn at to cover the canvas, whatever its shape
---@return number
function GraphicsUtil.getCoveringScale()
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  return math.max(canvasWidth / consts.CANVAS_WIDTH, canvasHeight / consts.CANVAS_HEIGHT)
end

-- Draws a background made for the 1280x720 canvas covering the canvas, whatever its shape: scaled as one piece by the least
-- scale that covers it, never stretched, centered so what doesn't fit is cropped evenly from both sides
---@param background {draw: fun(self)}
function GraphicsUtil.drawBackgroundCovering(background)
  local canvasWidth, canvasHeight = GAME:getCanvasSize()
  local scale = GraphicsUtil.getCoveringScale()
  love.graphics.push()
  love.graphics.translate((canvasWidth - consts.CANVAS_WIDTH * scale) / 2, (canvasHeight - consts.CANVAS_HEIGHT * scale) / 2)
  love.graphics.scale(scale)
  background:draw()
  love.graphics.pop()
end

-- Draws a rectangle at the given coordinates
function GraphicsUtil.drawRectangle(mode, x, y, w, h, r, g, b, a, rx, ry)
  a = a or 1
  if r then
    GraphicsUtil.setColor(r, g, b, a)
  end

  love.graphics.rectangle(mode, x, y, w, h, rx, ry)
  GraphicsUtil.setColor(1, 1, 1, 1)
end

local FONT_HINTING = "normal"

-- Returns the font file's contents, read once for all its sizes
---@param fontPath string
---@return love.FileData
local function getFontFileData(fontPath)
  local fileData = GraphicsUtil.fontFileData[fontPath]
  if not fileData then
    fileData = love.filesystem.newFileData(fontPath)
    GraphicsUtil.fontFileData[fontPath] = fileData
  end
  return fileData
end

local function privateMakeFont(fontPath, size, dpiScale)
  if fontPath then
    return love.graphics.newFont(getFontFileData(fontPath), size, FONT_HINTING, dpiScale)
  end
  return love.graphics.newFont(size, FONT_HINTING, dpiScale)
end

-- Returns the rasterizer of the font file at the size and canvas scale, the shapes privateMakeFont's font draws
---@param fontPath string|false false for LÖVE's own font
---@param size integer
---@param dpiScale number
---@return love.Rasterizer
local function getRasterizer(fontPath, size, dpiScale)
  local key = tostring(fontPath) .. ":" .. size .. ":" .. dpiScale
  local rasterizer = GraphicsUtil.rasterizerCache[key]
  if not rasterizer then
    if fontPath then
      rasterizer = love.font.newRasterizer(getFontFileData(fontPath), size, FONT_HINTING, dpiScale)
    else
      rasterizer = love.font.newRasterizer(size, FONT_HINTING, dpiScale)
    end
    GraphicsUtil.rasterizerCache[key] = rasterizer
  end
  return rasterizer
end

-- Returns the global font at the size
---@param fontSize integer
---@return love.Font
function GraphicsUtil.getGlobalFontWithSize(fontSize)
  if GraphicsUtil.fontFile then
    return GraphicsUtil.getFontWithFallbacks(GraphicsUtil.fontFile, GraphicsUtil.fontFallbackPaths, fontSize)
  end
  local f = GraphicsUtil.fontCache[fontSize]
  if not f or f:getDPIScale() ~= GraphicsUtil.fontDpiScale then
    f = privateMakeFont(nil, fontSize, GraphicsUtil.fontDpiScale)
    GraphicsUtil.fontCache[fontSize] = f
  end
  return f
end

-- Returns the font file at the size, made once per file, size and canvas scale
---@param fontPath string
---@param fontSize integer
---@return love.Font
local function getFileFont(fontPath, fontSize)
  local key = fontPath .. ":" .. fontSize
  local f = GraphicsUtil.fileFontCache[key]
  if not f or f:getDPIScale() ~= GraphicsUtil.fontDpiScale then
    f = privateMakeFont(fontPath, fontSize, GraphicsUtil.fontDpiScale)
    GraphicsUtil.fileFontCache[key] = f
  end
  return f
end

-- Returns the font file at the size, with the letters it lacks drawn from the fallback files, in order, and then from
-- LÖVE's own font. Made once per file, fallback list, size and canvas scale: pass the same fallback list table each time.
---@param fontPath string
---@param fallbackPaths string[]
---@param fontSize integer
---@return love.Font
function GraphicsUtil.getFontWithFallbacks(fontPath, fallbackPaths, fontSize)
  local byFallbacks = GraphicsUtil.fallbackFontCache[fontPath]
  if not byFallbacks then
    byFallbacks = {}
    GraphicsUtil.fallbackFontCache[fontPath] = byFallbacks
  end
  local bySize = byFallbacks[fallbackPaths]
  if not bySize then
    bySize = {}
    byFallbacks[fallbackPaths] = bySize
  end
  local f = bySize[fontSize]
  if not f or f:getDPIScale() ~= GraphicsUtil.fontDpiScale then
    f = privateMakeFont(fontPath, fontSize, GraphicsUtil.fontDpiScale)
    local fallbacks = {}
    for i, fallbackPath in ipairs(fallbackPaths) do
      fallbacks[i] = getFileFont(fallbackPath, fontSize)
    end
    fallbacks[#fallbacks + 1] = privateMakeFont(nil, fontSize, GraphicsUtil.fontDpiScale)
    f:setFallbacks(unpack(fallbacks))
    bySize[fontSize] = f
    ---@type (string|false)[]
    local fontPaths = {fontPath}
    for i, fallbackPath in ipairs(fallbackPaths) do
      fontPaths[i + 1] = fallbackPath
    end
    fontPaths[#fontPaths + 1] = false
    GraphicsUtil.fontGlyphSources[f] = {fontPaths = fontPaths, size = fontSize, inkByCharacter = {}}
  end
  return f
end

-- Returns where a character's ink starts and ends right of where the font starts drawing it, and below the top of its line,
-- in the font's units, read from the first of the font's files that has the character; a character without ink, such as a
-- space, spans its width on its baseline
---@param font love.Font made by getFontWithFallbacks
---@param character string one character
---@return number left
---@return number right
---@return number top
---@return number bottom
function GraphicsUtil.getGlyphInk(font, character)
  local source = GraphicsUtil.fontGlyphSources[font]
  local ink = source.inkByCharacter[character]
  if not ink then
    local baseline = font:getBaseline()
    ink = {0, font:getWidth(character), baseline, baseline}
    local dpiScale = font:getDPIScale()
    for _, fontPath in ipairs(source.fontPaths) do
      local rasterizer = getRasterizer(fontPath, source.size, dpiScale)
      if rasterizer:hasGlyphs(character) then
        local glyph = rasterizer:getGlyphData(character)
        if glyph:getWidth() > 0 then
          local bearingX, bearingY = glyph:getBearing()
          local top = baseline - bearingY / dpiScale
          ink = {bearingX / dpiScale, (bearingX + glyph:getWidth()) / dpiScale, top, top + glyph:getHeight() / dpiScale}
        end
        break
      end
    end
    source.inkByCharacter[character] = ink
  end
  return ink[1], ink[2], ink[3], ink[4]
end

-- Returns the position on the canvas's pixel grid nearest to one
---@param position number in points
---@return number # in points
function GraphicsUtil.snapToPixel(position)
  local scale = GAME.globalCanvas:getDPIScale()
  return math.round(position * scale) / scale
end

-- Returns the middle of the ink of a line of text from where the font starts drawing it, in the font's units: the middle of
-- the letters' shapes rather than of the room the font gives them
---@param font love.Font made by getFontWithFallbacks
---@param text string one line, not empty
---@return number x
---@return number y
function GraphicsUtil.getTextInkCenter(font, text)
  local left = GraphicsUtil.getGlyphInk(font, utf8.char(utf8.codepoint(text, 1)))
  local lastStart = utf8.offset(text, -1)
  local _, lastRight = GraphicsUtil.getGlyphInk(font, text:sub(lastStart))
  local right = font:getWidth(text:sub(1, lastStart - 1)) + lastRight
  local top, bottom = math.huge, -math.huge
  for _, codepoint in utf8.codes(text) do
    local _, _, characterTop, characterBottom = GraphicsUtil.getGlyphInk(font, utf8.char(codepoint))
    top, bottom = math.min(top, characterTop), math.max(bottom, characterBottom)
  end
  return (left + right) / 2, (top + bottom) / 2
end

-- Sets the global font, which text that doesn't choose a font is written in: the font file at the size, with the letters it
-- lacks drawn from the fallback files, see getFontWithFallbacks
---@param fontPath string? nil for LÖVE's own font
---@param fallbackPaths string[] the same table each time for the same font
---@param size integer
---@param dpiScale number? the canvas scale fonts are drawn at, the current one if not given
function GraphicsUtil.setGlobalFont(fontPath, fallbackPaths, size, dpiScale)
  GraphicsUtil.setFontDpiScale(dpiScale)
  GraphicsUtil.fontFile = fontPath
  GraphicsUtil.fontFallbackPaths = fallbackPaths
  GraphicsUtil.fontSize = size
  love.graphics.setFont(GraphicsUtil.getGlobalFontWithSize(size))
end

function GraphicsUtil.setFontDpiScale(dpiScale)
  if dpiScale and tonumber(dpiScale) then
    GraphicsUtil.fontDpiScale = dpiScale
  end
end

-- Returns the current global font
function GraphicsUtil.getGlobalFont()
  return GraphicsUtil.getGlobalFontWithSize(GraphicsUtil.fontSize)
end

function GraphicsUtil.setFont(font)
  love.graphics.setFont(font)
end

function GraphicsUtil.setShader(shader)
  love.graphics.setShader(shader)
end

-- Draws text at the given spot
function GraphicsUtil.print(str, x, y, color, scale)
  x = x or 0
  y = y or 0
  scale = scale or 1
  color = color or nil
  GraphicsUtil.setColor(0, 0, 0, 1)
  love.graphics.print(str, x+1, y+1, 0, scale)

  local r, g, b, a = 1,1,1,1
  if color ~= nil then
    r,g,b,a = unpack(color)
  end
  GraphicsUtil.setColor(r,g,b,a)
  love.graphics.print(str, x, y, 0, scale)
  GraphicsUtil.setColor(1,1,1,1)
end

-- Draws a font with a given font delta from the standard font
function GraphicsUtil.printf(str, x, y, limit, halign, color, scale, font_delta_size)
  x = x or 0
  y = y or 0
  scale = scale or 1
  color = color or nil
  limit = limit or consts.CANVAS_WIDTH
  font_delta_size = font_delta_size or 0
  halign = halign or "left"
  GraphicsUtil.setColor(0, 0, 0, 1)
  if font_delta_size ~= 0 then
    GraphicsUtil.setFont(GraphicsUtil.getGlobalFontWithSize(GraphicsUtil.fontSize + font_delta_size))
  end
  love.graphics.printf(str, x+1, y+1, limit, halign, 0, scale)

  local r, g, b, a = 1,1,1,1
  if color ~= nil then
    r,g,b,a = unpack(color)
  end
  GraphicsUtil.setColor(r,g,b,a)
  love.graphics.printf(str, x, y, limit, halign, 0, scale)

  if font_delta_size ~= 0 then
    GraphicsUtil.setFont(GraphicsUtil.getGlobalFont())
  end
  GraphicsUtil.setColor(1,1,1,1)
end

local _r, _g, _b, _a
function GraphicsUtil.setColor(r, g, b, a)
  a = a or 1
  if _r~=r or _g~=g or _b~=b or _a~=a then
      _r,_g,_b,_a = r,g,b,a
      love.graphics.setColor(r, g, b, a)
    end
end

-- Whether the blend and alpha modes are LÖVE's defaults, which draw an image over what's below by its alpha
---@param blendMode love.BlendMode
---@param alphaMode love.BlendAlphaMode
---@return boolean
function GraphicsUtil.isDefaultBlendMode(blendMode, alphaMode)
  return blendMode == "alpha" and alphaMode == "alphamultiply"
end

-- Copies a texture's pixels from the GPU into a new ImageData at the texture's pixel size
-- LÖVE 12 replaced Canvas:newImageData with love.graphics.readbackTexture, which also reads Images
-- LÖVE 11 can only read a Canvas, so an Image is first copied into a canvas of its own pixel size and format
---@param texture love.Texture
---@return love.ImageData
function GraphicsUtil.readbackTexture(texture)
  if system.meetsLoveVersionRequirement(12, 0) then
    return love.graphics.readbackTexture(texture)
  elseif texture:typeOf("Canvas") then
    return texture:newImageData()
  else
    local width, height = texture:getDimensions()
    local format = texture:getFormat()
    -- a canvas defaults to the screen's dpi scale and rgba8, either of which would resample or truncate the image
    local settings = {dpiscale = texture:getDPIScale()}
    if love.graphics.getCanvasFormats(true)[format] then
      settings.format = format
    end
    local canvas = love.graphics.newCanvas(width, height, settings)
    love.graphics.push("all")
    -- the caller's colour, transform, shader and scissor would change the copy
    love.graphics.reset()
    love.graphics.setCanvas(canvas)
    -- any other blend mode, or alphamultiply, multiplies the colour by its alpha
    love.graphics.setBlendMode("replace", "premultiplied")
    love.graphics.draw(texture)
    love.graphics.pop()
    return canvas:newImageData()
  end
end

--- A wrapper function to create a love.Texture that persists in memory for drawing
---@param width number Canvas width
---@param height number Canvas height
---@param drawFunc function Function to call inside renderTo
---@param dpiscale number DPI scale for the canvas
---@param filterMin string filter mode
---@param filterMag string filter mode
---@return love.graphics.Texture
function GraphicsUtil.renderToTexture(width, height, drawFunc, dpiscale, filterMin, filterMag)
  love.graphics.push("all")
  love.graphics.reset()

  local canvas = love.graphics.newCanvas(width, height, {dpiscale = dpiscale})

  canvas:setFilter(filterMin, filterMag)

  canvas:renderTo(drawFunc)

  love.graphics.pop()

  if not system.meetsLoveVersionRequirement(12, 0) then
    -- in love 11.5 Image and Canvas are distinct types inheriting from the Texture type that behave differently in a number of things
    -- a main difference is that love.window.updateMode and love.window.setMode cause all Canvas objects to be cleared so that they need to be redrawn
    -- to avoid this, immediately use the canvas's ImageData to create an Image type object that does not get cleared by window updates
    local imageData = GraphicsUtil.readbackTexture(canvas)

    local image = love.graphics.newImage(imageData, {dpiscale = dpiscale})

    if filterMin and filterMag then
      image:setFilter(filterMin, filterMag)
    end
    imageData:release()
    canvas:release()

    return image
  else
    -- in love 12.0 the Canvas type does no longer exist, everything declared with newCanvas is a Texture and window updates don't clear these
    -- that means we can use the canvas directly
    return canvas
  end
end

if system.meetsLoveVersionRequirement(12, 0) then
  GraphicsUtil.newText = love.graphics.newTextBatch
else
  GraphicsUtil.newText = love.graphics.newText
end

return GraphicsUtil
