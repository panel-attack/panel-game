local IdleMatchTestingUtils = require("client.tests.IdleMatchTestingUtils")
local StackGridLayout = require("client.src.graphics.StackGridLayout")
local StackLayout = require("client.src.graphics.StackLayout")

local function test(func)
  func()
end

---@return {x: number, y: number, width: number, height: number}
local function getFollowedHealthArea()
  local place = StackGridLayout.getFollowedPlace()
  ---@diagnostic disable-next-line: missing-fields
  return StackLayout.getHealthArea({
    gfxScale = place.scale,
    frameOriginX = place.x / place.scale,
    frameOriginY = place.y / place.scale,
    mirror_x = 1,
  })
end

-- Returns what a grid shows, nothing unless it is said
---@param shownParts table<string, boolean>
---@return StackGridContent
local function getContent(shownParts)
  return {
    showsWinCounts = shownParts.showsWinCounts == true,
    showsHealth = shownParts.showsHealth == true,
    showsBoosts = shownParts.showsBoosts == true,
    showsMultibars = shownParts.showsMultibars == true,
    hasUsualPlates = shownParts.hasUsualPlates == true
  }
end

local function testTheFollowedStackIsTheLargest()
  local followed = StackGridLayout.getFollowedPlace()
  for stackCount = 2, 98 do
    assert(StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(stackCount), getContent({showsHealth = true})).sizes.scale < followed.scale)
  end
end

test(testTheFollowedStackIsTheLargest)

local function testFewerStacksAreDrawnLarger()
  local previous = StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(98), getContent({showsHealth = true})).sizes
  for stackCount = 97, 1, -1 do
    local sizes = StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(stackCount), getContent({showsHealth = true})).sizes
    local isMakingRoomForNames = sizes.nameHeight > previous.nameHeight
    assert(sizes.scale >= previous.scale or isMakingRoomForNames, stackCount .. " stacks are smaller than " .. stackCount + 1)
    previous = sizes
  end
end

test(testFewerStacksAreDrawnLarger)

local function testHealthStaysLargeEnoughToReadInSmallStacks()
  for stackCount = 1, 98 do
    local sizes = StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(stackCount), getContent({showsHealth = true})).sizes
    assert(sizes.healthHeight >= 18, "the health of " .. stackCount .. " stacks is " .. sizes.healthHeight .. " high")
  end
end

test(testHealthStaysLargeEnoughToReadInSmallStacks)

local function testStacksWithoutHealthToShowAreLarger()
  local groups = IdleMatchTestingUtils.createGroupsOfOne(8)
  assert(StackGridLayout.getGrid(726, 662, groups, getContent({showsWinCounts = true})).sizes.scale > StackGridLayout.getGrid(726, 662, groups, getContent({showsWinCounts = true, showsHealth = true})).sizes.scale)
end

test(testStacksWithoutHealthToShowAreLarger)

local function testBoostsOnlyTakeRoomWhereTheyAreShown()
  local groups = IdleMatchTestingUtils.createGroupsOfOne(19)
  local sizes = StackGridLayout.getGrid(726, 662, groups, getContent({showsWinCounts = true, showsHealth = true})).sizes
  local sizesWithBoosts = StackGridLayout.getGrid(726, 662, groups, getContent({showsWinCounts = true, showsHealth = true, showsBoosts = true})).sizes
  assert(sizes.boostHeight == 0 and sizesWithBoosts.boostHeight > 0)
  assert(sizesWithBoosts.scale > sizes.scale * 0.9, "the stacks are much smaller with boosts")
end

test(testBoostsOnlyTakeRoomWhereTheyAreShown)

local function testNamesAreLeftOutOnlyWhereTheyWouldBeTooSmallToRead()
  assert(StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(19), getContent({showsHealth = true})).sizes.nameHeight > 0)
  assert(StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(98), getContent({showsHealth = true})).sizes.nameHeight == 0)
end

test(testNamesAreLeftOutOnlyWhereTheyWouldBeTooSmallToRead)

local function testTheFollowedStacksHealthLeavesItsPanelsUncovered()
  local place = StackGridLayout.getFollowedPlace()
  local health = getFollowedHealthArea()
  local panelsBottom = place.y + 196 * place.scale
  assert(health.y >= panelsBottom)
  assert(health.x + health.width == place.x + StackLayout.BOARD_WIDTH * place.scale, "it ends with the stack's frame")
end

test(testTheFollowedStacksHealthLeavesItsPanelsUncovered)

local function testGroupsAreKeptTogetherWithGapsBetweenThem()
  local grid = StackGridLayout.getGrid(726, 662, {1, 2}, getContent({showsWinCounts = true, showsHealth = true}))
  assert(#grid.rows == 1 and table.concat(grid.rows[1].stackCounts, " ") == "1 2")
  assert(grid.sizes.groupGap > 10)

  grid = StackGridLayout.getGrid(726, 662, {4, 5}, getContent({showsWinCounts = true, showsHealth = true}))
  assert(#grid.rows == 2, "a group that fits in a row of its own is split")
  assert(grid.rows[1].stackCounts[1] == 4 and grid.rows[2].stackCounts[1] == 5)
end

test(testGroupsAreKeptTogetherWithGapsBetweenThem)

local function testStacksWithoutTeammatesHaveNoGapsBetweenGroups()
  assert(StackGridLayout.getGrid(726, 662, IdleMatchTestingUtils.createGroupsOfOne(3), getContent({showsWinCounts = true, showsHealth = true})).sizes.groupGap == 0)
end

test(testStacksWithoutTeammatesHaveNoGapsBetweenGroups)

local function testMultibarsOnlyTakeRoomWhereTheyAreShown()
  local groups = IdleMatchTestingUtils.createGroupsOfOne(4)
  local sizes = StackGridLayout.getGrid(726, 662, groups, getContent({showsHealth = true})).sizes
  local sizesWithMultibars = StackGridLayout.getGrid(726, 662, groups, getContent({showsHealth = true, showsMultibars = true})).sizes
  assert(sizes.multibarWidth == 0 and sizesWithMultibars.multibarWidth >= StackLayout.MULTIBAR_WIDTH * sizesWithMultibars.scale)
end

test(testMultibarsOnlyTakeRoomWhereTheyAreShown)

local function testThreeAndFourLargeStacksFillTheCanvasUpToSmallMargins()
  local content = getContent({showsHealth = true, showsWinCounts = true, showsBoosts = true, showsMultibars = true, hasUsualPlates = true})
  local margins = StackGridLayout.MARGINS
  local width, height = 1280 - margins.left - margins.right, 720 - margins.top - margins.bottom
  for _, stackCount in ipairs({3, 4}) do
    local grid = StackGridLayout.getGrid(width, height, IdleMatchTestingUtils.createGroupsOfOne(stackCount), content)
    local sizes = grid.sizes
    local usedWidth = stackCount * (sizes.multibarWidth + sizes.stackWidth) + (stackCount - 1) * sizes.stackGap
    local usedHeight = sizes.winCountHeight + sizes.telegraphHeight + sizes.stackHeight + sizes.healthHeight
    assert(#grid.rows == 1, stackCount .. " stacks are in " .. #grid.rows .. " rows")
    assert(math.max(usedWidth / width, usedHeight / height) > 0.97,
           stackCount .. " stacks take " .. usedWidth .. " of " .. width .. " and " .. usedHeight .. " of " .. height)
  end
end

test(testThreeAndFourLargeStacksFillTheCanvasUpToSmallMargins)
