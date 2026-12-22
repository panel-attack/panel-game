---@diagnostic disable: invisible
local json = require("common.lib.dkjson")
local ClientProtocol = require("common.network.ClientProtocol")
local FileIO = require("server.FileIO")
local MockConnection = require("server.tests.MockConnection")
local ServerTesting = require("server.tests.ServerTesting")

local sep = package.config:sub(1, 1)
local REPORT_DIRECTORY = "errorReportTests"

local function removeReportDirectory()
  for _, name in ipairs(love.filesystem.getDirectoryItems(REPORT_DIRECTORY)) do
    love.filesystem.remove(REPORT_DIRECTORY .. "/" .. name)
  end
  love.filesystem.remove(REPORT_DIRECTORY)
end

-- empties the save directory's folder for test reports and returns its full path for the server
local function makeReportDirectory()
  removeReportDirectory()
  return love.filesystem.getSaveDirectory() .. sep .. REPORT_DIRECTORY
end

-- the names of the report files written, sorted
local function reportFileNames()
  local names = love.filesystem.getDirectoryItems(REPORT_DIRECTORY)
  table.sort(names)
  return names
end

-- sends one error report the way the client does: on a new connection, which the server closes afterwards
local function sendErrorReportFrom(server, ipAddress, report)
  local connection = MockConnection()
  connection.socket.getpeername = function()
    return ipAddress, 50000
  end
  server:addConnection(connection)
  connection:receiveMessage(json.encode(ClientProtocol.sendErrorReport(report).messageText))
  server:update()
end

-- sends one bug report the way the client does: on a new connection, which stays open for the server's answer, and
-- returns that connection
local function sendBugReportFrom(server, ipAddress, report)
  local connection = MockConnection()
  connection.socket.getpeername = function()
    return ipAddress, 50000
  end
  server:addConnection(connection)
  connection:receiveMessage(json.encode(ClientProtocol.sendBugReport(report).messageText))
  server:update()
  return connection
end

-- the content of every bug report answer the server sent on the connection
local function bugReportAnswers(connection)
  local answers = {}
  while connection.outgoingMessageQueue:len() > 0 do
    local message = connection.outgoingMessageQueue:pop().messageText
    if message.type == "bugReportResult" then
      answers[#answers + 1] = message.content
    end
  end
  return answers
end

-- bug reports are large, so all addresses together may only store so many bytes of them per window, whatever each
-- address's own limit
local function storedBugReportsStopAtTheBytesEveryAddressShares()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory
  local report = {engine_version = "047", name = "Many", log = string.rep("x", 1000)}
  server.BUG_REPORT_BYTES_PER_WINDOW = 2 * #json.encode(report)

  local lastConnection
  ServerTesting.collectLogs(function()
    for i = 1, 3 do
      lastConnection = sendBugReportFrom(server, "198.51.100." .. i, report)
    end
  end)

  assert(#reportFileNames() == 2, "Bug reports over the bytes every address shares should not be kept")
  local answers = bugReportAnswers(lastConnection)
  assert(#answers == 1 and answers[1].saved == false, "The server should answer that it did not save the report")
  removeReportDirectory()
end

-- a player's stored reports count toward their limit whichever server run stored them, and no other player's do, even of a name
-- that ends the same
local function aPlayersStoredBugReportsStopAtTheirLimit()
  local directory = makeReportDirectory()
  local report = {engine_version = "047", name = "Bob", log = string.rep("x", 1000)}
  local limit = FileIO.BUG_REPORT_MAXIMUM_BYTES + #json.encode(report)
  local function createServer()
    local server = ServerTesting.getTestServer()
    server.errorReportDirectory = directory
    server.BUG_REPORT_BYTES_PER_PLAYER = limit
    return server
  end

  local lastConnection
  local logged = ServerTesting.collectLogs(function()
    sendBugReportFrom(createServer(), "198.51.100.31", {engine_version = "047", name = "Big_Bob", log = report.log})
    sendBugReportFrom(createServer(), "198.51.100.32", report)
    sendBugReportFrom(createServer(), "198.51.100.33", report)
    lastConnection = sendBugReportFrom(createServer(), "198.51.100.34", report)
  end)

  local storedByName = {}
  for _, fileName in ipairs(reportFileNames()) do
    local name = FileIO.readJson(directory .. sep .. fileName).name
    storedByName[name] = (storedByName[name] or 0) + 1
  end
  assert(storedByName.Bob == 2, "Bob's reports up to the limit should be kept, kept " .. tostring(storedByName.Bob))
  assert(storedByName.Big_Bob == 1, "Another player's report should be kept")
  local answers = bugReportAnswers(lastConnection)
  assert(#answers == 1 and answers[1].saved == false, "The server should answer that it did not save the report")
  assert(ServerTesting.countMatching(logged, "Dropping a bug report from Bob") == 1, "The dropped report should be logged")
  removeReportDirectory()
end

-- reports the server refuses take nothing from the bytes every address shares, or junk could use them up
local function aBugReportTheServerDoesNotStoreUsesNoneOfTheShare()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory
  local report = {engine_version = "047", name = "Real", log = string.rep("x", 1000)}
  server.BUG_REPORT_BYTES_PER_WINDOW = #json.encode(report)

  ServerTesting.collectLogs(function()
    for i = 1, 3 do
      sendBugReportFrom(server, "198.51.100." .. (10 + i), {engine_version = "047", name = "Junk", screenshot = "TVqQAAMAAAAEAAAA"})
    end
    sendBugReportFrom(server, "198.51.100.20", report)
  end)

  local names = reportFileNames()
  assert(#names == 1 and names[1]:find("Real", 1, true), "The real report should be kept")
  removeReportDirectory()
end

-- a report is stored for developers to read, so it holds only what the game sends, as the game sends it
local function aBugReportKeepsOnlyTheFieldsAReportHas()
  local directory = makeReportDirectory()

  assert(FileIO.writeBugReport({name = "Bob", description = "it broke", settings = {theme = "x"}, scene = {"GameBaseScene"},
    command = "rm -rf /"}, directory, os.time()))

  local stored = FileIO.readJson(directory .. sep .. reportFileNames()[1])
  assert(stored.description == "it broke" and stored.settings.theme == "x", "The report's fields should be kept")
  assert(stored.command == nil, "A field reports don't have should not be kept")
  assert(stored.scene == nil, "A field of the wrong type should not be kept")
  removeReportDirectory()
end

-- the connection a bug report came on carries nothing more, so a client cannot send report after report on it
local function aConnectionClosesOnceItsBugReportIsAnswered()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory

  local connection
  ServerTesting.collectLogs(function()
    connection = sendBugReportFrom(server, "203.0.113.30", {engine_version = "047", name = "First"})
    connection:receiveMessage(json.encode(ClientProtocol.sendBugReport({engine_version = "047", name = "Second"}).messageText))
    server:update()
  end)

  assert(connection.closesOnceSent, "The connection should close once the answer is sent")
  assert(#reportFileNames() == 1, "A second report on the connection should not be kept")
  removeReportDirectory()
end

-- the screenshot is stored for developers to open, so it has to be a PNG in base64 and nothing else
local function aBugReportWhoseScreenshotIsNoPngIsNotStored()
  local directory = makeReportDirectory()
  local png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="

  assert(FileIO.writeBugReport({name = "Bob", screenshot = png}, directory, os.time()), "A PNG should be stored")
  assert(not FileIO.writeBugReport({name = "Bob", screenshot = "TVqQAAMAAAAEAAAA"}, directory, os.time()), "Another kind of file should not")
  assert(not FileIO.writeBugReport({name = "Bob", screenshot = png .. "<script>"}, directory, os.time()), "Text that isn't base64 should not")
  assert(not FileIO.writeBugReport({name = "Bob", screenshot = {png}}, directory, os.time()), "A screenshot that isn't text should not")
  assert(#reportFileNames() == 1)
  removeReportDirectory()
end

-- a bug report is large, so a message the server cannot read is logged only in part, rather than filling its log
local function aMessageTheServerCannotReadIsLoggedInPart()
  local server = ServerTesting.getTestServer()
  local connection = MockConnection()
  server:addConnection(connection)
  local unreadable = "{" .. string.rep("x", 100000)

  local logged = ServerTesting.collectLogs(function()
    connection:receiveMessage(unreadable)
    server:update()
  end)

  assert(ServerTesting.countMatching(logged, "caused an error") == 1, "The unreadable message should be logged")
  for _, message in ipairs(logged) do
    assert(#message < 2000, "The log should hold only the start of the message, held " .. #message .. " bytes")
  end
end

local function reportsInTheSameSecondAreAllKept()
  local directory = makeReportDirectory()
  local timestamp = os.time({year = 2026, month = 11, day = 24, hour = 10, min = 0, sec = 0})

  assert(FileIO.write_error_report({engine_version = "047", name = "Bob", detail = "first"}, directory, timestamp))
  assert(FileIO.write_error_report({engine_version = "047", name = "Bob", detail = "second"}, directory, timestamp))

  local names = reportFileNames()
  assert(#names == 2, "Two reports in the same second should make two files, made " .. #names)
  local details = {}
  for _, name in ipairs(names) do
    assert(name:match("^v047%-%d%d%d%d%-%d%d%-%d%d%-%d%d%-%d%d%-%d%d_Bob%-ErrorReport.*%.json$"), "Unexpected report file name " .. name)
    details[FileIO.readJson(directory .. sep .. name).detail] = true
  end
  assert(details.first and details.second, "Both reports should keep their own contents")
  removeReportDirectory()
end

-- the report files written, which must all be in the report folder and named in the report format
local function assertReportFilesAreWellNamed(expectedCount)
  local names = reportFileNames()
  assert(#names == expectedCount, "Expected " .. expectedCount .. " report files, found " .. #names)
  for _, name in ipairs(names) do
    assert(name:match("^v[%w_]+%-%d%d%d%d%-%d%d%-%d%d%-%d%d%-%d%d%-%d%d_[%w_]+%-ErrorReport[%-%d]*%.json$"), "Unexpected report file name " .. name)
  end
  return names
end

local function reportFieldsCannotLeaveTheReportFolder()
  local directory = makeReportDirectory()
  local timestamp = os.time()

  assert(FileIO.write_error_report({engine_version = "/../../escaped", name = "..\\..\\escaped"}, directory, timestamp), "A report with separators in its fields should still be written")

  assertReportFilesAreWellNamed(1)
  removeReportDirectory()
end

-- io.open stops a path at a NUL, so a NUL in a field would give every copy number the same file
local function aNulInAReportFieldDoesNotStopNewNames()
  local directory = makeReportDirectory()
  local timestamp = os.time()

  assert(FileIO.write_error_report({engine_version = "\0", name = "a\0b"}, directory, timestamp))
  assert(FileIO.write_error_report({engine_version = "\0", name = "a\0b"}, directory, timestamp))

  assertReportFilesAreWellNamed(2)
  removeReportDirectory()
end

local function reportFieldsThatAreNotTextAreReplaced()
  local directory = makeReportDirectory()

  assert(FileIO.write_error_report({engine_version = {}, name = {nested = true}}, directory, os.time()))

  local names = assertReportFilesAreWellNamed(1)
  assert(names[1]:match("^v000%-.*_Unknown%-ErrorReport%.json$"), "Fields that aren't text should use the defaults, got " .. names[1])
  removeReportDirectory()
end

local function reportsFromOneAddressStopAtTheLimit()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory
  local limit = server.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW

  local logged = ServerTesting.collectLogs(function()
    for i = 1, limit + 5 do
      sendErrorReportFrom(server, "203.0.113.7", {engine_version = "047", name = "Flooder", detail = i})
    end
  end)

  assert(#reportFileNames() == limit, "Only " .. limit .. " reports from one address should be kept, kept " .. #reportFileNames())
  assert(ServerTesting.countMatching(logged, "203.0.113.7") == 1, "Hitting the limit should be logged once, logged " .. ServerTesting.countMatching(logged, "203.0.113.7"))
  assert(ServerTesting.countMatching(logged, "Received an error report") == limit, "Dropped reports should not each be logged")

  sendErrorReportFrom(server, "198.51.100.2", {engine_version = "047", name = "Other"})
  assert(#reportFileNames() == limit + 1, "Another address should still be able to report")

  server.errorReportWindowsByAddress["203.0.113.7"].startTime = os.time() - server.ERROR_REPORT_WINDOW_SECONDS
  sendErrorReportFrom(server, "203.0.113.7", {engine_version = "047", name = "Flooder", detail = "later"})
  assert(#reportFileNames() == limit + 2, "An address should be able to report again once its window has passed")
  removeReportDirectory()
end

local function aBugReportIsStoredWithTheErrorReportsAndAnswered()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory

  local connection
  ServerTesting.collectLogs(function()
    connection = sendBugReportFrom(server, "203.0.113.9", {engine_version = "047", name = "Bob", description = "garbage fell twice"})
  end)

  local names = reportFileNames()
  assert(#names == 1, "The bug report should make one file, made " .. #names)
  assert(names[1]:match("^v047%-%d%d%d%d%-%d%d%-%d%d%-%d%d%-%d%d%-%d%d_Bob%-BugReport%.json$"), "Unexpected bug report file name " .. names[1])
  assert(FileIO.readJson(directory .. sep .. names[1]).description == "garbage fell twice", "The file should hold the report")
  assert(connection.socket, "The connection should stay open for the answer to reach the client")
  local answers = bugReportAnswers(connection)
  assert(#answers == 1 and answers[1].saved == true, "The server should answer that it saved the report")
  removeReportDirectory()
end

-- a log and a replay make a bug report far larger than an error report may be
local function aBugReportMayBeLargerThanAnErrorReport()
  local directory = makeReportDirectory()
  local log = string.rep("x", FileIO.ERROR_REPORT_MAXIMUM_BYTES * 20)

  assert(not FileIO.write_error_report({engine_version = "047", name = "Bob", log = log}, directory, os.time()))
  assert(FileIO.writeBugReport({engine_version = "047", name = "Bob", log = log}, directory, os.time()))
  assert(not FileIO.writeBugReport({engine_version = "047", name = "Bob", log = string.rep("x", FileIO.BUG_REPORT_MAXIMUM_BYTES)}, directory, os.time()),
    "A bug report over its limit should not be written")
  assert(#reportFileNames() == 1)
  removeReportDirectory()
end

local function aBugReportTheServerDoesNotKeepIsAnsweredAsNotSaved()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory

  local connection
  ServerTesting.collectLogs(function()
    connection = sendBugReportFrom(server, "203.0.113.10", {engine_version = "047", name = "Bob", log = string.rep("x", FileIO.BUG_REPORT_MAXIMUM_BYTES)})
  end)

  local answers = bugReportAnswers(connection)
  assert(#answers == 1 and answers[1].saved == false, "The server should answer that it did not save the report")
  assert(#reportFileNames() == 0)
  removeReportDirectory()
end

local function bugReportsCountAgainstTheErrorReportLimit()
  local server = ServerTesting.getTestServer()
  local directory = makeReportDirectory()
  server.errorReportDirectory = directory
  local limit = server.ERROR_REPORTS_PER_ADDRESS_PER_WINDOW

  local lastConnection
  ServerTesting.collectLogs(function()
    for i = 1, limit do
      sendErrorReportFrom(server, "203.0.113.11", {engine_version = "047", name = "Flooder", detail = i})
    end
    lastConnection = sendBugReportFrom(server, "203.0.113.11", {engine_version = "047", name = "Flooder"})
  end)

  assert(#reportFileNames() == limit, "A bug report over the address's limit should not be kept")
  local answers = bugReportAnswers(lastConnection)
  assert(#answers == 1 and answers[1].saved == false, "The server should answer that it did not save the report")
  removeReportDirectory()
end

reportsInTheSameSecondAreAllKept()
reportFieldsCannotLeaveTheReportFolder()
aNulInAReportFieldDoesNotStopNewNames()
reportFieldsThatAreNotTextAreReplaced()
reportsFromOneAddressStopAtTheLimit()
aBugReportIsStoredWithTheErrorReportsAndAnswered()
aBugReportMayBeLargerThanAnErrorReport()
aBugReportTheServerDoesNotKeepIsAnsweredAsNotSaved()
bugReportsCountAgainstTheErrorReportLimit()
storedBugReportsStopAtTheBytesEveryAddressShares()
aPlayersStoredBugReportsStopAtTheirLimit()
aBugReportTheServerDoesNotStoreUsesNoneOfTheShare()
aBugReportKeepsOnlyTheFieldsAReportHas()
aConnectionClosesOnceItsBugReportIsAnswered()
aBugReportWhoseScreenshotIsNoPngIsNotStored()
aMessageTheServerCannotReadIsLoggedInPart()
