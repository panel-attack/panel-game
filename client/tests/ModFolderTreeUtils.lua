-- What the tests of mod folders share
local ModFolderTreeUtils = {}

-- Returns the tree's node for the key, failing the test when the tree has none
---@param tree ModFolderTree
---@param key string
---@return ModFolderNode
function ModFolderTreeUtils.getNode(tree, key)
  return assert(tree:getNodeByKey(key), "the tree should have a node for " .. key)
end

return ModFolderTreeUtils
