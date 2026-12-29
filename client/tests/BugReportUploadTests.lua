local BugReportUpload = require("client.src.network.BugReportUpload")
local NetworkProtocol = require("common.network.NetworkProtocol")
local ServerProtocol = require("common.network.ServerProtocol")
local json = require("common.lib.dkjson")
local socket = require("socket")

-- a listener on a free port on localhost stands in for the server, so the tests need no network
local function createLocalServer()
  local server = socket.tcp()
  assert(server:bind("127.0.0.1", 0))
  assert(server:listen(1))
  server:settimeout(5)
  local ip, port = server:getsockname()
  return server, ip, port
end

-- Updates the upload while the server side reads, until the server has the whole report; returns the report
local function receiveReport(upload, serverSideSocket)
  serverSideSocket:settimeout(0)
  local received = ""
  local deadline = love.timer.getTime() + 10
  while love.timer.getTime() < deadline do
    upload:update()
    assert(not upload:isDone(), "The upload should wait for the server's answer, failed with " .. tostring(upload.failureReason))
    local data, _, partial = serverSideSocket:receive("*a")
    received = received .. (data or partial)
    local messageType, messageText = NetworkProtocol.getMessageFromString(received, false)
    if messageType then
      assert(messageType == NetworkProtocol.clientMessageTypes.jsonMessage.prefix)
      return json.decode(messageText).bug_report
    end
  end
  error("The server never received the whole report")
end

local function answer(serverSideSocket, saved)
  local message = ServerProtocol.sendBugReportResult(saved)
  serverSideSocket:send(NetworkProtocol.markedMessageForTypeAndBody(message.messageType.prefix, json.encode(message.messageText)))
end

local function updateUntilDone(upload)
  local deadline = love.timer.getTime() + 5
  while not upload:isDone() and love.timer.getTime() < deadline do
    upload:update()
  end
  assert(upload:isDone(), "The upload should have finished")
end

-- Uploads the report to a local server that answers saved, returning the upload and the report the server got
local function uploadTo(report, saved)
  local server, ip, port = createLocalServer()
  local upload = BugReportUpload(report, ip, port)
  upload:update()
  local serverSideSocket = assert(server:accept())
  local receivedReport = receiveReport(upload, serverSideSocket)
  answer(serverSideSocket, saved)
  updateUntilDone(upload)
  serverSideSocket:close()
  server:close()
  return upload, receivedReport
end

local function aStoredReportIsSent()
  local upload, receivedReport = uploadTo({description = "garbage fell twice"}, true)
  assert(receivedReport.description == "garbage fell twice")
  assert(upload.state == BugReportUpload.States.SENT, "Expected sent, got " .. upload.state)
  assert(not upload.tcpClient:isConnected(), "The upload should close its connection once answered")
end

-- a report with a log and a replay is larger than one send takes
local function aLargeReportArrivesWhole()
  local log = string.rep("a line of the log\n", 40000)
  local upload, receivedReport = uploadTo({description = "big", log = log}, true)
  assert(receivedReport.log == log, "The server should receive the whole log")
  assert(upload.state == BugReportUpload.States.SENT)
end

local function aReportTheServerDidNotStoreFails()
  local upload = uploadTo({description = "too many"}, false)
  assert(upload.state == BugReportUpload.States.FAILED)
  assert(upload.failureReason == "bug_report_not_stored", tostring(upload.failureReason))
end

local function noServerFailsToConnect()
  local server, ip, port = createLocalServer()
  server:close()
  local upload = BugReportUpload({description = "nobody home"}, ip, port)
  upload:update()
  assert(upload.state == BugReportUpload.States.FAILED)
  assert(upload.failureReason == "bug_report_no_connection", tostring(upload.failureReason))
end

local function aServerThatHangsUpFails()
  local server, ip, port = createLocalServer()
  local upload = BugReportUpload({description = "hung up on"}, ip, port)
  upload:update()
  local serverSideSocket = assert(server:accept())
  receiveReport(upload, serverSideSocket)
  serverSideSocket:close()
  server:close()
  updateUntilDone(upload)
  assert(upload.failureReason == "bug_report_connection_lost", tostring(upload.failureReason))
end

aStoredReportIsSent()
aLargeReportArrivesWhole()
aReportTheServerDidNotStoreFails()
noServerFailsToConnect()
aServerThatHangsUpFails()
