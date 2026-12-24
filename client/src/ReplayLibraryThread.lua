-- Reads replay files for ReplayLibrary, sending each one's entry back: the files asked for, or a folder's, read next, or a walked
-- folder's whenever none is waiting. It also lists folders, and the files under a folder unread. Names only order the reading,
-- newest first; what a replay is comes from its file.
require("love.timer")
local fileUtils = require("client.src.FileUtils")
local ReplayEntry = require("client.src.ReplayEntry")

-- The channel ReplayLibrary sends its requests on
---@class ReplayLibraryRequestChannel : love.thread.Channel
---@field pop fun(self: ReplayLibraryRequestChannel): ReplayLibraryRequest?
---@field demand fun(self: ReplayLibraryRequestChannel): ReplayLibraryRequest

---@type ReplayLibraryRequestChannel, love.Channel
local requestChannel, resultChannel = ...

local SECONDS_BETWEEN_BATCHES = 1 / 30


---@type string[] # the paths still to read, the next one last
local queue = {}
---@type string[] # the folders still to walk, the next one last
local walkStack = {}
---@type string[] # the folders asked to be walked, each sent back as walked once it and its folders are read
local walkRoots = {}
---@type table<string, true>
local isRead = {}
local takenRequestId = 0
local batch = {}
local lastBatchTime = love.timer.getTime()

-- Puts the replay files not read yet on the queue, so they are read next, the last first
---@param paths string[]
local function queueFiles(paths)
  for _, path in ipairs(paths) do
    if not isRead[path] then
      queue[#queue + 1] = path
    end
  end
end

-- Puts the folder's replay files on the queue, so they are read next, newest first
---@param path string
---@return string[] folders the folder's folders
---@return string[] files the names of the replay files in it, oldest first
local function queueFilesOf(path)
  local folders, files = fileUtils.getFoldersAndFiles(path, ".json")
  table.sort(files, ReplayEntry.isOlderFileName)
  local paths = {}
  for i, file in ipairs(files) do
    paths[i] = path .. "/" .. file
  end
  queueFiles(paths)
  return folders, files
end

-- Sends the entries read since the last batch
local function sendBatch()
  if #batch > 0 then
    resultChannel:push({entries = batch})
    batch = {}
  end
  lastBatchTime = love.timer.getTime()
end

-- Takes a request: false once told to stop
---@param request ReplayLibraryRequest
---@return boolean
local function takeRequest(request)
  if request.stop then
    return false
  end
  takenRequestId = request.id
  if request.readFolder then
    local folders, files = queueFilesOf(request.readFolder)
    table.sort(folders)
    resultChannel:push({listed = request.readFolder, folders = folders, fileCount = #files, oldestFileName = files[1],
                        newestFileName = files[#files]})
  elseif request.readFiles then
    queueFiles(request.readFiles)
  elseif request.listNames then
    resultChannel:push({named = request.listNames, files = fileUtils.getFilteredFilesRecursive(request.listNames, ".json")})
  elseif request.walk then
    walkRoots[#walkRoots + 1] = request.walk
    walkStack[#walkStack + 1] = request.walk
  end
  return true
end

-- Puts the files of the next folder walked on the queue, and the folders in it on the walk, the last name in order next
local function walkNextFolder()
  local path = table.remove(walkStack)
  local folders = queueFilesOf(path)
  table.sort(folders)
  for _, folder in ipairs(folders) do
    walkStack[#walkStack + 1] = path .. "/" .. folder
  end
end

while true do
  local request = requestChannel:pop()
  while request do
    if not takeRequest(request) then
      return
    end
    request = requestChannel:pop()
  end
  local path = table.remove(queue)
  if path then
    if not isRead[path] then
      isRead[path] = true
      batch[#batch + 1] = ReplayEntry.createFromFile(path)
    end
    if love.timer.getTime() - lastBatchTime >= SECONDS_BETWEEN_BATCHES then
      sendBatch()
    end
  elseif #walkStack > 0 then
    walkNextFolder()
  else
    sendBatch()
    if #walkRoots > 0 then
      resultChannel:push({walked = walkRoots})
      walkRoots = {}
    end
    resultChannel:push({idle = takenRequestId})
    if not takeRequest(requestChannel:demand()) then
      return
    end
  end
end
