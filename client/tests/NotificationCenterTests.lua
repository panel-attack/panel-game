local class = require("common.lib.class")
local NavigationStack = require("client.src.NavigationStack")
local SceneRecorder = require("client.tests.SceneRecorder")
local NotificationCenter = require("client.src.ui.NotificationCenter")
local Notification = require("client.src.ui.Notification")
local consts = require("common.engine.consts")
local Scene = require("client.src.scenes.Scene")
local UIElement = require("client.src.ui.UIElement")
local InputSource = require("client.src.input.InputSource")
local touchHandler = require("client.src.ui.touchHandler")
local TestScreen = require("client.tests.TestScreen")

local FRAME = 1 / 60

-- Runs the center frame by frame for the given number of seconds, the way Game:update does, laying it out after each frame
---@param center NotificationCenter
---@param seconds number
local function runFor(center, seconds)
  for _ = 1, math.ceil(seconds / FRAME) do
    center:update(FRAME)
    center:getRoot():layOut()
  end
end

-- Seconds a lone notification takes from being shown until it has faded away
local LIFETIME = Notification.ENTER_SECONDS + Notification.HOLD_SECONDS + Notification.LEAVE_SECONDS

-- Where the layout put the notification's left edge in the center, laying its tree out first
---@param notification Notification
---@return number
local function leftOf(notification)
  notification:getRoot():layOut()
  return notification.layoutRect.x
end

-- Where the layout put the notification's top edge in the center, laying its tree out first
---@param notification Notification
---@return number
local function topOf(notification)
  notification:getRoot():layOut()
  return notification.layoutRect.y
end

-- How far right of its place the notification is drawn, laying its tree out first so a new notification's slide has started
---@param notification Notification
---@return number
local function slideOffsetOf(notification)
  notification:getRoot():layOut()
  return notification.slideOffset
end

local function testANotificationSlidesInFromTheRight()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]

  assert(leftOf(notification) + slideOffsetOf(notification) >= consts.CANVAS_WIDTH,
         "a new notification should start past the right edge, but its left edge was drawn at "
           .. leftOf(notification) + slideOffsetOf(notification))

  runFor(center, Notification.ENTER_SECONDS + 0.1)

  assert(slideOffsetOf(notification) == 0,
         "a notification should sit in its place once it has slid in, but was " .. slideOffsetOf(notification) .. " pixels off")
end

testANotificationSlidesInFromTheRight()

local function testANotificationStaysForItsHold()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]

  runFor(center, Notification.ENTER_SECONDS + Notification.HOLD_SECONDS - 0.1)

  assert(center.notifications[1] == notification, "a notification should still be shown before its hold is over")
  assert(slideOffsetOf(notification) == 0,
         "a notification should stay in its place during its hold, but was " .. slideOffsetOf(notification) .. " pixels off")
end

testANotificationStaysForItsHold()

local function testANotificationLeavesOnItsOwn()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]

  runFor(center, LIFETIME + 0.1)

  assert(#center.notifications == 0,
         "a notification should be gone after sliding in, holding and leaving, but " .. #center.notifications .. " were left")
  assert(notification.parent == nil, "a notification that left should no longer be drawn by the center")
end

testANotificationLeavesOnItsOwn()

local function testALeavingNotificationSlidesOutTheRightSide()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]

  runFor(center, Notification.ENTER_SECONDS + Notification.HOLD_SECONDS + Notification.LEAVE_SECONDS / 2)
  assert(slideOffsetOf(notification) > 0,
         "a leaving notification should slide toward the right edge, but was " .. slideOffsetOf(notification) .. " pixels off")
  local left = leftOf(notification)

  -- it is taken out of the center once it left, so its last layout in the center says where it was last drawn
  runFor(center, Notification.LEAVE_SECONDS)
  assert(left + notification.slideOffset >= consts.CANVAS_WIDTH,
         "a notification should have left past the right edge, but its left edge was last drawn at "
           .. left + notification.slideOffset)
end

testALeavingNotificationSlidesOutTheRightSide()

local function testANotificationSitsAtTheTopRight()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]

  assert(leftOf(notification) + notification.layoutRect.width == consts.CANVAS_WIDTH - NotificationCenter.RIGHT_MARGIN,
         "a notification should end " .. NotificationCenter.RIGHT_MARGIN .. " pixels from the right edge, but ended at "
           .. leftOf(notification) + notification.layoutRect.width)
  assert(topOf(notification) == NotificationCenter.TOP_MARGIN,
         "a lone notification should start below the match HUD at " .. NotificationCenter.TOP_MARGIN .. ", but started at "
           .. topOf(notification))
end

testANotificationSitsAtTheTopRight()

local function testNotificationsStackDownward()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("first", false)
  center:show("second", false)
  local first, second = center.notifications[1], center.notifications[2]

  assert(topOf(second) == topOf(first) + first.layoutRect.height + NotificationCenter.GAP,
         "a second notification should sit one gap below the first, but started at " .. topOf(second) .. " with the first ending at "
           .. topOf(first) + first.layoutRect.height)
end

testNotificationsStackDownward()

local function testShortNotificationsAreTheStandardWidth()
  local notification = Notification({text = "Saved", translate = false})
  notification:layOut()

  assert(Notification.MIN_WIDTH and notification.layoutRect.width == Notification.MIN_WIDTH,
         "a short notification should be the standard width so stacked notifications line up, but was "
           .. notification.layoutRect.width .. " wide")
end

testShortNotificationsAreTheStandardWidth()

local function testNotificationsShownTogetherSlideInOneAfterAnother()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("first", false)
  center:show("second", false)
  local first, second = center.notifications[1], center.notifications[2]

  runFor(center, Notification.ENTER_SECONDS + 0.1)

  assert(slideOffsetOf(first) == 0, "the first notification should have slid in, but was " .. slideOffsetOf(first) .. " pixels off")
  assert(slideOffsetOf(second) > 0,
         "the second notification should wait " .. NotificationCenter.STAGGER_SECONDS .. " seconds before sliding in")

  runFor(center, NotificationCenter.STAGGER_SECONDS)

  assert(slideOffsetOf(second) == 0,
         "the second notification should have slid in after its wait, but was " .. slideOffsetOf(second) .. " pixels off")
end

testNotificationsShownTogetherSlideInOneAfterAnother()

local function testNotificationsKeepTheirPlaceWhenOneAboveLeaves()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("first", false)
  runFor(center, 1)
  center:show("second", false)
  local second = center.notifications[2]
  local secondY = topOf(second)

  runFor(center, LIFETIME - 1 + 0.1)
  assert(#center.notifications == 1 and center.notifications[1] == second,
         "only the second notification should be left after the first leaves")

  runFor(center, Notification.ENTER_SECONDS + 0.1)

  assert(topOf(second) == secondY, "the second notification should stay in its place at " .. secondY .. ", but moved to " .. topOf(second))
end

testNotificationsKeepTheirPlaceWhenOneAboveLeaves()

local function testANewNotificationTakesTheTopmostFreePlace()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("first", false)
  local topY = topOf(center.notifications[1])
  runFor(center, 1)
  center:show("second", false)
  runFor(center, LIFETIME - 1 + 0.1)

  center:show("third", false)
  local third = center.notifications[#center.notifications]

  assert(topOf(third) == topY, "a new notification should take the free place at the top at " .. topY .. ", but went to " .. topOf(third))
end

testANewNotificationTakesTheTopmostFreePlace()

local function testNotificationsPastTheLimitWait()
  local center = NotificationCenter({})
  TestScreen.put(center)
  for i = 1, NotificationCenter.MAX_SHOWN + 2 do
    center:show("notification " .. i, false)
  end

  assert(#center.notifications == NotificationCenter.MAX_SHOWN,
         "only " .. NotificationCenter.MAX_SHOWN .. " notifications should be shown, but " .. #center.notifications .. " were")
  assert(#center.children == NotificationCenter.MAX_SHOWN,
         "only the shown notifications should be drawn, but " .. #center.children .. " elements were")
end

testNotificationsPastTheLimitWait()

local function testAWaitingNotificationComesInWhenOneLeaves()
  local center = NotificationCenter({})
  TestScreen.put(center)
  for i = 1, NotificationCenter.MAX_SHOWN + 1 do
    center:show("notification " .. i, false)
  end
  local topY = topOf(center.notifications[1])

  runFor(center, LIFETIME - 0.05)
  assert(#center.children == NotificationCenter.MAX_SHOWN, "the waiting notification should wait until the first one has fully left")

  runFor(center, 0.15)

  local waiting = center.notifications[#center.notifications]
  assert(waiting.label.text == "notification " .. NotificationCenter.MAX_SHOWN + 1,
         "the waiting notification should be shown once the first one left")
  assert(topOf(waiting) == topY,
         "the waiting notification should take the first one's place at " .. topY .. ", but is at " .. topOf(waiting))

  runFor(center, Notification.ENTER_SECONDS + 0.1)

  assert(slideOffsetOf(waiting) == 0, "the waiting notification should slide in, but was " .. slideOffsetOf(waiting) .. " pixels off")
end

testAWaitingNotificationComesInWhenOneLeaves()

local function testAWaitingNotificationGetsItsWholeHold()
  local center = NotificationCenter({})
  TestScreen.put(center)
  for i = 1, NotificationCenter.MAX_SHOWN + 1 do
    center:show("notification " .. i, false)
  end

  runFor(center, LIFETIME + 0.1)
  local waiting = center.notifications[NotificationCenter.MAX_SHOWN]
  runFor(center, Notification.ENTER_SECONDS + Notification.HOLD_SECONDS - 0.2)

  assert(waiting.parent == center and slideOffsetOf(waiting) == 0, "a notification that waited should still hold for its whole hold")
end

testAWaitingNotificationGetsItsWholeHold()

local function testACustomNotificationIsShownLikeAnyOther()
  local center = NotificationCenter({})
  TestScreen.put(center)
  local notification = Notification({text = "custom", translate = false, holdSeconds = 1})
  center:add(notification)

  assert(center.notifications[1] == notification, "an added notification should be shown")

  runFor(center, Notification.ENTER_SECONDS + 1 + Notification.LEAVE_SECONDS + 0.1)

  assert(#center.notifications == 0, "a notification should leave after its own hold")
end

testACustomNotificationIsShownLikeAnyOther()

local function testTheCenterCanSkipOneDraw()
  local center = NotificationCenter({})
  TestScreen.put(center)
  center:show("Screenshot saved", false)
  local notification = center.notifications[1]
  local draws = 0
  notification.draw = function()
    draws = draws + 1
  end

  center:skipNextDraw()
  center:draw()
  assert(draws == 0, "the notifications should not be drawn on the skipped frame")

  center:draw()
  assert(draws == 1, "the notifications should be drawn again on the frame after")
end

testTheCenterCanSkipOneDraw()

-- Runs test with a notification shown by the game's own center, taking it back out afterwards even if the test fails
---@param test fun(center: NotificationCenter, notification: Notification)
local function withGameNotification(test)
  local center = GAME.notificationCenter
  local notification = Notification({text = "Screenshot saved", translate = false})
  center:add(notification)

  local ok, err = pcall(test, center, notification)

  for _, shown in ipairs(center.notifications) do
    shown:detach()
  end
  center.notifications, center.places, center.waiting = {}, {}, {}
  assert(ok, err)
end

local function testTheGameShowsNotificationsInItsUiRoot()
  assert(GAME.notificationCenter.parent == GAME.uiRoot, "the game's notification center should be a child of its uiRoot")
end

testTheGameShowsNotificationsInItsUiRoot()

local function testNotificationsAreDrawnAboveTheScenes()
  local sceneIndex, centerIndex
  for i, child in ipairs(GAME.uiRoot.children) do
    if child == GAME.navigationStack then
      sceneIndex = i
    elseif child == GAME.notificationCenter then
      centerIndex = i
    end
  end
  assert(sceneIndex and centerIndex and centerIndex > sceneIndex,
         "the notification center should come after the scenes in uiRoot so it is drawn over them, but was at "
         .. tostring(centerIndex) .. " with the scenes at " .. tostring(sceneIndex))
end

testNotificationsAreDrawnAboveTheScenes()

-- A scene to switch to
---@class OtherScene : Scene
local OtherScene = class(function(self) end, Scene)
OtherScene.name = "OtherScene"

local function testNotificationsLastAcrossSceneChanges()
  local stack = NavigationStack({})
  local gameStack = SceneRecorder.swapGameStack(stack)
  stack:push(OtherScene({}))
  withGameNotification(function(center, notification)
    local clock = center.clock
    stack:push(OtherScene({}))
    GAME.uiRoot:update(FRAME)

    assert(center.parent == GAME.uiRoot and notification.parent == center, "a notification should still be shown after the scene changed")
    assert(center.clock > clock, "updating uiRoot should run the notifications on through the scene change")
  end)
  SceneRecorder.swapGameStack(gameStack)
end

testNotificationsLastAcrossSceneChanges()

local function testNotificationsNeverTakeTouches()
  withGameNotification(function(center, notification)
    GAME.uiRoot:layOut()
    local x, y = notification:getScreenPos()

    touchHandler:touch(x + notification.layoutRect.width / 2, y + notification.layoutRect.height / 2)
    local pressed = touchHandler.touchedElement
    touchHandler:release(x + notification.layoutRect.width / 2, y + notification.layoutRect.height / 2)

    while pressed do
      assert(pressed ~= center, "a touch on a notification should go to the scene under it")
      pressed = pressed.parent
    end
  end)
end

testNotificationsNeverTakeTouches()

local function testNotificationsNeverTakeInput()
  withGameNotification(function(center, notification)
    assert(center.handlePress == UIElement.handlePress and not center.activate and not center.back, "the notification center should use no presses")
    assert(not next(center.focusedFrom) and not next(notification.focusedFrom), "nothing should focus the notifications")
  end)
end

testNotificationsNeverTakeInput()

local function testAScreenshotFrameDrawsUiRootWithoutTheNotifications()
  local gameStack = SceneRecorder.swapGameStack(NavigationStack({}))
  GAME.navigationStack:push(OtherScene({}))
  withGameNotification(function(center, notification)
    local draws = 0
    notification.draw = function()
      draws = draws + 1
    end
    local canvas = love.graphics.newCanvas(consts.CANVAS_WIDTH, consts.CANVAS_HEIGHT)
    love.graphics.setCanvas({canvas, stencil = true})

    center:skipNextDraw()
    GAME.uiRoot:layOut()
    GAME.uiRoot:draw()
    local skippedDraws = draws
    GAME.uiRoot:draw()
    love.graphics.setCanvas()

    assert(skippedDraws == 0, "the frame a screenshot is taken at should draw uiRoot without the notifications")
    assert(draws == 1, "drawing uiRoot should draw the notifications again on the frame after")
  end)
  SceneRecorder.swapGameStack(gameStack)
end

testAScreenshotFrameDrawsUiRootWithoutTheNotifications()
