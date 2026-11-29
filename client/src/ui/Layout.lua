-- Builds the tables LayoutRules are made of, as Clay's CLAY_SIZING_* and CLAY_PADDING_ALL macros do.
-- Each call returns a new table, so rules are built once and kept; the constants below are shared and never changed.
local Layout = {}

---@type LayoutSizing
Layout.FIT = {type = "fit"}
---@type LayoutSizing
Layout.GROW = {type = "grow"}
---@type LayoutChildAlignment
Layout.CENTER = {x = "center", y = "center"}
---@type LayoutChildAlignment
Layout.CENTER_HORIZONTALLY = {x = "center"}
---@type LayoutChildAlignment
Layout.CENTER_VERTICALLY = {y = "center"}
-- the least height of anything a touch picks, such as a menu row, Apple's 44 points
Layout.TOUCH_TARGET_SIZE = 44
-- the floating rule of an element left out of its parent's flow, taking no room there, usually while it is hidden
---@type LayoutFloating
Layout.OUT_OF_FLOW = {attachTo = "parent"}
-- a selection stacking its players' elements top to bottom across its whole cell
---@type LayoutRules
Layout.COLUMN_SELECTION_RULES = {sizing = {horizontal = Layout.GROW}}
-- a selection putting its players' elements side by side as tall as its cell, centered on each other
---@type LayoutRules
Layout.ROW_SELECTION_RULES = {sizing = {vertical = Layout.GROW}, childAlignment = Layout.CENTER_VERTICALLY}

-- A sizing of exactly the size
---@param size number
---@return LayoutSizing
function Layout.fixed(size)
  return {type = "fixed", min = size, max = size}
end

-- A sizing as large as the content, within the bounds
---@param min number?
---@param max number?
---@return LayoutSizing
function Layout.fit(min, max)
  return {type = "fit", min = min, max = max}
end

-- A sizing taking the room left in the parent, within the bounds
---@param min number?
---@param max number?
---@return LayoutSizing
function Layout.grow(min, max)
  return {type = "grow", min = min, max = max}
end

-- The floating rule pinning a point of the element to the same point of its parent, moved by the offset
---@param point LayoutAttachPoint
---@param x number?
---@param y number?
---@return LayoutFloating
function Layout.floatAt(point, x, y)
  return {attachTo = "parent", attachPoints = {element = point, parent = point}, offset = {x = x or 0, y = y or 0}}
end

-- Sizing rules fixing both axes
---@param width number
---@param height number
---@return LayoutSizingAxes
function Layout.fixedSize(width, height)
  return {horizontal = Layout.fixed(width), vertical = Layout.fixed(height)}
end

-- The same padding on every side
---@param all number the padding on every side
---@return LayoutPadding
function Layout.padding(all)
  return {left = all, right = all, top = all, bottom = all}
end

-- Returns the size the rules fix along the axis, nil if that axis isn't fixed
---@param rules LayoutRules
---@param axis "horizontal"|"vertical"
---@return number?
function Layout.fixedLength(rules, axis)
  local sizing = rules.sizing and rules.sizing[axis]
  if sizing and sizing.type == "fixed" then
    return sizing.min
  end
end

return Layout
