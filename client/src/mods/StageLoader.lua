local Stage = require("client.src.mods.Stage")
local consts = require("common.engine.consts")
local tableUtils = require("common.lib.tableUtils")
local logger = require("common.lib.logger")
local ModLoader = require("client.src.mods.ModLoader")

---@class StageLoader : ModTypeLoader
local StageLoader = {}

-- initializes the stage class
function StageLoader.initStages()
  local all, ids, filtered, visible, tree = ModLoader.initMods(Stage)
  ---@type table<string, Stage>
  ---@diagnostic disable-next-line: assign-type-mismatch
  allStages = all
  ---@type string[]
  stageIds = ids
  ---@type table<string, Stage>
  ---@diagnostic disable-next-line: assign-type-mismatch
  stages = filtered
  ---@type string[]
  visibleStages = visible
  StageLoader.tree = tree

  StageLoader.loadBundleThumbnails()
end

---Rebuilds the stage globals from the statuses and order in the mod settings
---@return nil
function StageLoader.refreshStages()
  stageIds, stages, visibleStages = ModLoader.listModsWithRandomEntry(Stage, StageLoader.tree)
end

function StageLoader.loadBundleThumbnails()
-- bundles without stage thumbnail display up to 4 thumbnails of their substages
  -- there is no guarantee the substages had been loaded previously so do it after everything got preloaded
  for _, stage in pairs(allStages) do
    if not stage.images.thumbnail then
      if stage:isBundle() then
        stage.images.thumbnail = stage:createBundleThumbnail()
        stage.hasMadeThumbnail = true
      else
        error("Can't find a thumbnail for stage " .. stage.id)
      end
    end
  end
end

-- Takes from the current theme again every image stages show of it: Random's tile, the images a stage leaves out, and the tiles
-- made of their stages' thumbnails for the bundles without one
function StageLoader.reloadThemeImages()
  Stage.getRandom():graphics_init(false, false)
  for _, stage in pairs(allStages) do
    if stage.hasThemeImages then
      stage:graphics_init(stage.fullyLoaded, false)
    elseif stage.hasMadeThumbnail then
      stage.images.thumbnail = nil
    end
  end
  StageLoader.loadBundleThumbnails()
end

function StageLoader.resolveStageSelection(stageId)
  if not stageId or not stages[stageId] then
    stageId = tableUtils.getRandomElement(visibleStages)
  end

  return stageId
end

function StageLoader.resolveBundle(stageId)
  while stages[stageId]:isBundle() do
    local subMods = stages[stageId]:getSubMods()
    stageId = tableUtils.getRandomElement(subMods).id
  end

  return stageId
end

function StageLoader.fullyResolveStageSelection(stageId)
  logger.debug("Resolving stageId " .. (stageId or ""))
  stageId = StageLoader.resolveStageSelection(stageId)
  stageId = StageLoader.resolveBundle(stageId)
  logger.debug("Resolved stageId to " .. stageId)
  return stageId
end

StageLoader.refresh = StageLoader.refreshStages

return StageLoader
