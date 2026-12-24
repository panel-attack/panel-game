local class = require("common.lib.class")
local DateFormat = require("client.src.DateFormat")
local fileUtils = require("client.src.FileUtils")
local logger = require("common.lib.logger")
local ReplayEntry = require("client.src.ReplayEntry")
local ReplayList = require("client.src.ReplayList")

local THREAD_PATH = "client/src/ReplayLibraryThread.lua"
local BASE_PATH = "replays"
local MOST_SECONDS_READING_A_FRAME = 0.004

-- What a folder holds, as listed on disk
---@class ReplayFolderListing
---@field folders string[] the names of the folders in it, in order
---@field fileCount integer how many replay files are right in it
---@field oldestFileName string? the name of the oldest of them by the names (see ReplayEntry.isOlderFileName)
---@field newestFileName string? the name of the newest of them

-- What the library asks its thread for: the replays right in a folder, or every replay in a folder and its folders; or to stop
---@class ReplayLibraryRequest
---@field id integer? counts the requests, so the thread can say which it took last
---@field readFolder string?
---@field readFiles string[]? the paths of replay files to read next, the last first
---@field listNames string? a folder to list the replay files in, and in its folders, without reading them
---@field walk string?
---@field stop boolean?

-- A replay file found by its name, which may not be read yet
---@class ReplayNamedFile
---@field path string
---@field name string
---@field dayKey integer? the day in the player's time zone its name says it was saved on, as ReplayLibrary.getDayKey writes it
---@field dayFolder string? the folder it is in under the folder of its day, as the game saves replays under a version's folder: ""
--- for one right in the day's folder, nil for one not in a day's folder

-- Reads replay files in a thread into entries kept while the browser is open: a folder's replays when the browser shows the
-- folder, and every replay in a folder when it is searched. Nothing is kept between visits, so the replays are read anew each
-- time.
---@class ReplayLibrary
---@field basePath string the folder the replays are found in, all its folders included
---@field ownName string? the name of the player playing the game, whose games are searched by whom they played
---@field entries ReplayEntry[] every entry read, in the order it was read
---@field all ReplayList every entry read, sorted when asked for, which a search walks so its matches come out sorted
---@field entriesByPath table<string, ReplayEntry>
---@field folders table<string, ReplayList> the replays right in each folder read, by the folder's path
---@field dayKeys table<ReplayEntry, integer> the day each replay that says when it was played was played on, worked out once
---@field namesWithPublicIds table<string, boolean> the names, lowercase, a player with a public id played under
---@field changeCount integer how many updates added entries
---@field readingChangeCount integer how many times reading started or finished, or a folder was walked
---@field walkedFolders table<string, boolean> the folders the thread was asked to walk, true once it read every replay in them
---@field folderListings table<string, ReplayFolderListing> what each folder listed holds
---@field namedFiles table<string, ReplayNamedFile[]|false> the replay files in each folder and its folders whose names were
--- listed, oldest first by their names; false while asked for
---@field requestCount integer how many requests were sent to the thread
---@field takenRequestCount integer how many of them the thread had taken when it last ran out of replays to read
---@field unsentRequests ReplayLibraryRequest[] the requests made before the thread started, sent once it does
---@field pendingEntries ReplayEntry[]? the last entries the thread sent that update hasn't added all of
---@field pendingPosition integer the next of pendingEntries to add
---@field thread love.Thread?
---@field requestChannel love.Channel?
---@field resultChannel love.Channel?
---@overload fun(basePath: string?, ownName: string?): ReplayLibrary
local ReplayLibrary = class(
---@param self ReplayLibrary
---@param basePath string? the replays folder when nil
---@param ownName string? the name of the player playing the game
function(self, basePath, ownName)
  self.basePath = basePath or BASE_PATH
  self.ownName = ownName
  self.entries = {}
  self.all = ReplayList()
  self.entriesByPath = {}
  self.folders = {}
  self.dayKeys = {}
  self.namesWithPublicIds = {}
  self.changeCount = 0
  self.readingChangeCount = 0
  self.walkedFolders = {}
  self.folderListings = {}
  self.namedFiles = {}
  self.requestCount = 0
  self.takenRequestCount = 0
  self.unsentRequests = {}
  self.pendingPosition = 1
end)

ReplayLibrary.BASE_PATH = BASE_PATH

-- Returns the key sorting the day before the next ones, as a ReplayFilter's days are given
---@param year integer
---@param month integer
---@param day integer
---@return integer
function ReplayLibrary.getDayKey(year, month, day)
  return year * 10000 + month * 100 + day
end

-- Returns the key of the day of the time in the player's time zone
---@param timestamp integer as a replay's metadata writes it
---@return integer
local function getDayKeyOfTime(timestamp)
  local date = DateFormat.toLocalDate(timestamp)
  return ReplayLibrary.getDayKey(date.year, date.month, date.day)
end

-- Returns the key of the day the replay was played on in the player's time zone, nil when it doesn't say
---@param entry ReplayEntry
---@return integer?
local function findDayKey(entry)
  local timestamp = entry:getTimestamp()
  if not timestamp then
    return nil
  end
  return getDayKeyOfTime(timestamp)
end

---@type table<string, integer> # the day in the player's time zone of each quarter of an hour in UTC a replay file's name was saved in
local dayKeysOfQuarterHours = {}

-- Returns the key of the day in the player's time zone the replay file's name says it was saved on, nil for a name not saying;
-- worked out once for each quarter of an hour, as it takes several of the system's date functions and no time zone's midnight
-- falls inside one
---@param fileName string
---@return integer?
function ReplayLibrary.getFileDayKey(fileName)
  local hour, minute = ReplayEntry.getFileAgeKey(fileName):match("^(%d%d%d%d%-%d%d%-%d%d%-%d%d)%-(%d%d)")
  if not hour then
    return nil
  end
  local quarterHourKey = hour .. "-" .. math.floor(tonumber(minute) / 15)
  local dayKey = dayKeysOfQuarterHours[quarterHourKey]
  if not dayKey then
    local timestamp = ReplayEntry.getFileTimestamp(fileName)
    if not timestamp then
      return nil
    end
    dayKey = getDayKeyOfTime(timestamp)
    dayKeysOfQuarterHours[quarterHourKey] = dayKey
  end
  return dayKey
end

-- Returns the key of the day the library's replay was played on in the player's time zone, nil when it doesn't say
---@param entry ReplayEntry
---@return integer?
function ReplayLibrary:getDayKeyOf(entry)
  return self.dayKeys[entry]
end

-- Starts the thread reading the replays the browser asks for, sending it what was asked for already
function ReplayLibrary:start()
  local requestChannel, resultChannel = love.thread.newChannel(), love.thread.newChannel()
  local thread = love.thread.newThread(THREAD_PATH)
  self.requestChannel, self.resultChannel, self.thread = requestChannel, resultChannel, thread
  thread:start(requestChannel, resultChannel)
  for _, request in ipairs(self.unsentRequests) do
    requestChannel:push(request)
  end
  self.unsentRequests = {}
end

-- Tells the thread to stop after the file it is reading; the entries read so far stay
function ReplayLibrary:stop()
  local requestChannel = self.requestChannel
  if requestChannel then
    requestChannel:push({stop = true})
  end
  self.thread = nil
  self.requestChannel = nil
  self.resultChannel = nil
  self.pendingEntries = nil
end

---@param request ReplayLibraryRequest
function ReplayLibrary:sendRequest(request)
  self.requestCount = self.requestCount + 1
  self.readingChangeCount = self.readingChangeCount + 1
  request.id = self.requestCount
  local requestChannel = self.requestChannel
  if requestChannel then
    requestChannel:push(request)
  else
    self.unsentRequests[#self.unsentRequests + 1] = request
  end
end

-- Asks for the names of the folders in the folder, and the replays right in it not read yet, read before any others still to read
---@param path string
function ReplayLibrary:readFolder(path)
  self:sendRequest({readFolder = path})
end

-- Lists the folder at once, rather than waiting for the thread to
---@param path string
---@return ReplayFolderListing
function ReplayLibrary:listFolderNow(path)
  local folders, files = fileUtils.getFoldersAndFiles(path, ".json")
  table.sort(folders)
  table.sort(files, ReplayEntry.isOlderFileName)
  self.folderListings[path] = {folders = folders, fileCount = #files, oldestFileName = files[1], newestFileName = files[#files]}
  self.readingChangeCount = self.readingChangeCount + 1
  return self.folderListings[path]
end

-- Returns what the folder holds, nil until it was listed
---@param path string
---@return ReplayFolderListing?
function ReplayLibrary:getFolderListing(path)
  return self.folderListings[path]
end

-- Asks for the names of the replay files in the folder and its folders, listed without reading them before any replays still to
-- read
---@param path string
function ReplayLibrary:listNames(path)
  if self.namedFiles[path] == nil then
    self.namedFiles[path] = false
    self:sendRequest({listNames = path})
  end
end

-- Lists the names of the replay files in the folder and its folders at once, rather than waiting for the thread to
---@param path string
---@return ReplayNamedFile[]
function ReplayLibrary:listNamesNow(path)
  local files = self.namedFiles[path]
  if not files then
    files = fileUtils.getFilteredFilesRecursive(path, ".json")
    self:setNamedFiles(path, files)
  end
  return files
end

-- Returns the folder a file is in past the folders of its year, month and day, "" for none, or nil for a file that isn't in a year's
---@param folder string the path of the file's folder under an engine version's
---@return string?
function ReplayLibrary.getDayFolder(folder)
  local rest = (folder .. "/"):match("^%d%d%d%d/(.*)$")
  if not rest then
    return nil
  end
  local pastMonth = rest:match("^%d%d/(.*)$") or rest
  local pastDay = pastMonth:match("^%d%d/(.*)$") or pastMonth
  return pastDay:sub(1, -2)
end

-- Keeps the replay files found in the folder and its folders
---@param path string
---@param records {directory: string, filename: string}[]
function ReplayLibrary:setNamedFiles(path, records)
  local files = {}
  for i, record in ipairs(records) do
    files[i] = {path = record.directory .. "/" .. record.filename, name = record.filename,
                dayKey = ReplayLibrary.getFileDayKey(record.filename), dayFolder = ReplayLibrary.getDayFolder(record.directory:sub(#path + 2))}
  end
  local ageKeys = {}
  for _, file in ipairs(files) do
    ageKeys[file] = ReplayEntry.getFileAgeKey(file.name)
  end
  table.sort(files, function(a, b)
    if ageKeys[a] ~= ageKeys[b] then
      return ageKeys[a] < ageKeys[b]
    elseif a.name ~= b.name then
      return a.name < b.name
    end
    return a.path < b.path
  end)
  self.namedFiles[path] = files
  self.readingChangeCount = self.readingChangeCount + 1
end

-- Returns the replay files in the folder and its folders by their names, oldest first, nil until they were listed
---@param path string
---@return ReplayNamedFile[]?
function ReplayLibrary:getNamedFiles(path)
  return self.namedFiles[path] or nil
end

-- Returns the day the file's replay was played on in the player's time zone: as the replay says once read, else as its name says
---@param file ReplayNamedFile
---@return integer?
function ReplayLibrary:getDayKeyOfFile(file)
  local entry = self.entriesByPath[file.path]
  if entry and self.dayKeys[entry] then
    return self.dayKeys[entry]
  end
  return file.dayKey
end

-- Asks for the replay files not read yet, read before any others still to read, the last first
---@param paths string[]
function ReplayLibrary:readFiles(paths)
  local unread = {}
  for _, path in ipairs(paths) do
    if not self.entriesByPath[path] then
      unread[#unread + 1] = path
    end
  end
  if #unread > 0 then
    self:sendRequest({readFiles = unread})
  end
end

-- Returns the path of the newest replay the game saved, going down its folders by their names: the newest engine version, year,
-- month and day, then the newest file in the day's folders. Nil when there is none.
---@return string?
function ReplayLibrary:findNewestSavedReplay()
  local path = self.basePath
  local versions = {}
  for _, folder in ipairs(self:listFolderNow(path).folders) do
    local version = tonumber(folder:match("^v(%d+)$"))
    if version then
      versions[#versions + 1] = {folder = folder, version = version}
    end
  end
  table.sort(versions, function(a, b)
    return a.version > b.version
  end)
  for _, version in ipairs(versions) do
    local newest = self:findNewestReplayUnder(path .. "/" .. version.folder, 3)
    if newest then
      return newest
    end
  end
  return nil
end

-- Returns the newest replay file under the folder of the depth's dated folders, trying older ones when the newest is empty
---@param path string
---@param datedDepth integer how many levels of year, month and day folders are under it
---@return string?
function ReplayLibrary:findNewestReplayUnder(path, datedDepth)
  local folders = self:listFolderNow(path).folders
  if datedDepth > 0 then
    for i = #folders, 1, -1 do
      if folders[i]:match("^%d+$") then
        local newest = self:findNewestReplayUnder(path .. "/" .. folders[i], datedDepth - 1)
        if newest then
          return newest
        end
      end
    end
    return nil
  end
  local newestPath, newestName
  local folderPaths = {path}
  for _, folder in ipairs(folders) do
    folderPaths[#folderPaths + 1] = path .. "/" .. folder
  end
  for _, folderPath in ipairs(folderPaths) do
    local _, files = fileUtils.getFoldersAndFiles(folderPath, ".json")
    for _, file in ipairs(files) do
      if not newestName or ReplayEntry.isOlderFileName(newestName, file) then
        newestPath, newestName = folderPath .. "/" .. file, file
      end
    end
  end
  return newestPath
end

-- Returns the folder asked to be walked that the path is, or is in, nil when there is none
---@param path string
---@return string?
function ReplayLibrary:findWalkedFolder(path)
  local folder = path
  while folder do
    if self.walkedFolders[folder] ~= nil then
      return folder
    end
    folder = folder:match("^(.*)/[^/]*$")
  end
  return nil
end

-- Asks for every replay in the folder and in its folders, read whenever no folder asked for is waiting
---@param path string
function ReplayLibrary:walk(path)
  if not self:findWalkedFolder(path) then
    self.walkedFolders[path] = false
    self:sendRequest({walk = path})
  end
end

-- Returns whether every replay in the folder and its folders was read
---@param path string
---@return boolean
function ReplayLibrary:isWalked(path)
  local folder = self:findWalkedFolder(path)
  return folder ~= nil and self.walkedFolders[folder]
end

-- Returns whether the thread has replays still to read, or update entries still to add
---@return boolean
function ReplayLibrary:isReading()
  return self.thread ~= nil and (self.takenRequestCount ~= self.requestCount or self.pendingEntries ~= nil)
end

-- Returns how many replays have entries
---@return integer
function ReplayLibrary:getEntryCount()
  return #self.entries
end

-- Adds a new entry to the library and its folder; an entry of a path the library has is left out
---@param entry ReplayEntry
---@return boolean added
function ReplayLibrary:addEntry(entry)
  local path = entry:getPath()
  if self.entriesByPath[path] then
    return false
  end
  self.entries[#self.entries + 1] = entry
  self.all:add(entry)
  self.entriesByPath[path] = entry
  local folderPath = entry:getFolder()
  self.folders[folderPath] = self.folders[folderPath] or ReplayList()
  self.folders[folderPath]:add(entry)
  self.dayKeys[entry] = findDayKey(entry)
  for index = 1, entry:getPlayerCount() do
    local name = entry:getPlayerName(index)
    if name and entry:getPlayerPublicId(index) then
      self.namesWithPublicIds[name:lower()] = true
    end
  end
  return true
end

-- Reads the replay file now, adding its entry, and returns it; nil when the file isn't there. For the replay the browser opens
-- on, which it can't wait for the thread to reach.
---@param path string
---@return ReplayEntry?
function ReplayLibrary:readEntryNow(path)
  if self.entriesByPath[path] then
    return self.entriesByPath[path]
  end
  if not love.filesystem.getInfo(path, "file") then
    return nil
  end
  local entry = ReplayEntry.createFromFile(path)
  if self:addEntry(entry) then
    self.changeCount = self.changeCount + 1
  end
  return entry
end

-- Takes what the thread sent, for a few milliseconds at most so a frame isn't held up, adding the entries it read
function ReplayLibrary:update()
  local thread, resultChannel = self.thread, self.resultChannel
  if not thread or not resultChannel then
    return
  end
  local startTime = love.timer.getTime()
  local addedCount = 0
  while love.timer.getTime() - startTime <= MOST_SECONDS_READING_A_FRAME do
    local pendingEntries = self.pendingEntries
    if pendingEntries then
      local entry = ReplayEntry.restore(pendingEntries[self.pendingPosition])
      if self:addEntry(entry) then
        addedCount = addedCount + 1
      end
      self.pendingPosition = self.pendingPosition + 1
      if self.pendingPosition > #pendingEntries then
        self.pendingEntries = nil
      end
    else
      local message = resultChannel:pop()
      if message == nil then
        break
      elseif message.entries then
        self.pendingEntries, self.pendingPosition = message.entries, 1
      elseif message.idle then
        self.takenRequestCount = message.idle
        self.readingChangeCount = self.readingChangeCount + 1
      elseif message.listed then
        self.folderListings[message.listed] = {folders = message.folders, fileCount = message.fileCount,
                                               oldestFileName = message.oldestFileName, newestFileName = message.newestFileName}
        self.readingChangeCount = self.readingChangeCount + 1
      elseif message.named then
        self:setNamedFiles(message.named, message.files)
      elseif message.walked then
        for _, path in ipairs(message.walked) do
          self.walkedFolders[path] = true
        end
        self.readingChangeCount = self.readingChangeCount + 1
      end
    end
  end
  local threadError = thread:getError()
  if threadError then
    logger.error("The replay library stopped reading replays: " .. threadError)
    self:stop()
  end
  if addedCount > 0 then
    self.changeCount = self.changeCount + 1
    self.all:getSortedEntries()
  end
end

-- Returns the entry of the replay file, nil when the library hasn't read it
---@param path string
---@return ReplayEntry?
function ReplayLibrary:getEntry(path)
  return self.entriesByPath[path]
end

-- Returns the list of the replays read right in the folder
---@param path string
---@return ReplayList
function ReplayLibrary:getFolder(path)
  self.folders[path] = self.folders[path] or ReplayList()
  return self.folders[path]
end

-- Reads the entry's whole replay from its file, or nothing and why not
---@param entry ReplayEntry
---@return ReplayV3?
---@return string? error
function ReplayLibrary.loadReplay(entry)
  local data, failure, decodeError = fileUtils.readJsonFile(entry:getPath())
  if not data then
    return nil, decodeError or failure
  end
  return ReplayEntry.readReplay(data)
end

return ReplayLibrary
