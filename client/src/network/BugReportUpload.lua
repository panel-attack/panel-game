local class = require("common.lib.class")
local logger = require("common.lib.logger")
local TcpClient = require("client.src.network.TcpClient")
local Request = require("client.src.network.Request")
local ClientProtocol = require("common.network.ClientProtocol")

---@enum BugReportUploadState
local States = {
  CONNECTING = "connecting",
  AWAITING_ANSWER = "awaitingAnswer",
  SENT = "sent",
  FAILED = "failed",
}

-- Sends one bug report to the server on a connection of its own, so a player logged in to a server stays logged in,
-- and waits for the server to answer that it stored the report. Call update every frame until it is done.
---@class BugReportUpload
---@field state BugReportUploadState
---@field failureReason string? the localization key of why the upload failed, once it has
---@field report table
---@field serverAddress string
---@field port integer
---@field tcpClient TcpClient
---@field answerDeadline number? love.timer time after which the upload gives up waiting for the server's answer
---@overload fun(report: table, serverAddress: string, port: integer): BugReportUpload
local BugReportUpload = class(
---@param self BugReportUpload
function(self, report, serverAddress, port)
  self.report = report
  self.serverAddress = serverAddress
  self.port = port
  self.tcpClient = TcpClient()
  self.state = States.CONNECTING
end)

BugReportUpload.States = States
BugReportUpload.ANSWER_TIMEOUT_SECONDS = 30

---@return boolean # true once the upload has succeeded or failed
function BugReportUpload:isDone()
  return self.state == States.SENT or self.state == States.FAILED
end

---@param reason string localization key
function BugReportUpload:fail(reason)
  logger.info("Bug report upload failed: " .. reason)
  self.state = States.FAILED
  self.failureReason = reason
  self.tcpClient:resetNetwork()
end

-- Connects and starts sending on the first call, then sends what is left and reads the server's answer
function BugReportUpload:update()
  if self.state == States.CONNECTING then
    if not self.tcpClient:connectToServer(self.serverAddress, self.port) then
      self:fail("bug_report_no_connection")
      return
    end
    self.tcpClient:send(Request.toJsonMessage(ClientProtocol.sendBugReport(self.report).messageText))
    self.answerDeadline = love.timer.getTime() + BugReportUpload.ANSWER_TIMEOUT_SECONDS
    self.state = States.AWAITING_ANSWER
  elseif self.state == States.AWAITING_ANSWER then
    self.tcpClient:sendQueuedMessages()
    if not self.tcpClient:isConnected() or not self.tcpClient:processIncomingMessages() then
      self:fail("bug_report_connection_lost")
      return
    end
    local answer = self.tcpClient.receivedMessageQueue:pop_next_with("bugReportResult")
    if answer then
      if answer.bugReportResult.saved then
        self.state = States.SENT
        self.tcpClient:resetNetwork()
      else
        self:fail("bug_report_not_stored")
      end
    elseif love.timer.getTime() > self.answerDeadline then
      self:fail("bug_report_no_answer")
    end
  end
end

return BugReportUpload
