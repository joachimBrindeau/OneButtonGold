-- Tests the shared native window contract. Real clamping and layout-cache I/O belong to the game.
local G = ...
local eq = G.eq
local main, log, settings
local function login()
  G.login(true)
  main, log = OneButtonGoldFrame, OneButtonGoldLogFrame
  settings = G.ns.UI.NewWindow("OneButtonGoldTestSettingsFrame", "Settings", "settingsSize", { main = main, insetTop = 28 })
end

G.new()
login()
for _, window in ipairs({ main, log, settings }) do
  eq(window.shown, false, "starts hidden")
  eq(window.template, "ButtonFrameTemplate,ClickToDragTemplate", "native frame and drag behavior")
  eq(window.strata, "HIGH", "same strata")
  eq(window.clamped, true, "clamped to the screen")
  eq(window.portraitHidden, true, "no portrait")
  eq(window.TopTileStreaks.shown, true, "keeps main window's native streaks")
  eq(window.Inset.points.TOPLEFT[3], 9, "keeps native no-portrait left inset")
  eq(window.Inset.points.TOPLEFT[4], window == main and -60 or -28, "allows room for the main toolbar")
  eq(window.Inset.points.BOTTOMRIGHT[3], -6, "keeps native right inset")
  eq(window.Inset.points.BOTTOMRIGHT[4], window == log and 30 or window == main and 44 or 66, "leaves room for the gold bar of the log, and for the main button")
  eq(window.grip.template, "PanelResizeButtonTemplate", "native resize grip")
  eq(window.grip.resizeTarget, window, "resizes its owner")
  if window ~= main then main:Show() end
  window:Show()
  eq(G.windowSounds[#G.windowSounds], SOUNDKIT.IG_CHARACTER_INFO_OPEN, "plays the same open sound")
  G.click(window.CloseButton)
  eq(window.shown, false, "native close button hides the window")
  eq(G.windowSounds[#G.windowSounds], SOUNDKIT.IG_CHARACTER_INFO_CLOSE, "plays the same close sound")
end
main:Hide()
eq(main.list ~= nil and log.list ~= nil, true, "both list windows have a scroll list")
eq(settings.list, nil, "a form needs no list")
eq(settings.title, "Settings", "uses the provided title")

local function dock(window, edge, offset)
  local own, other = "TOPRIGHT", "TOPLEFT"
  if edge == "right" then own, other = other, own end
  local point = assert(window.points[own], "wrong docked edge")
  eq(point[1], main, "anchors directly to the main window")
  eq(point[2], other, "lines up beside the main window")
  eq(point[3], offset, "does not overlap another docked window")
end

main.right = 1220
main:Show() log:Show()
dock(log, "right", 4)
eq(log.points.BOTTOMLEFT ~= nil, true, "matches main height until resized")
settings:Show() dock(settings, "left", -4)
main.right = 550
G.drag(main, 100, 800) -- leave enough room for both side windows at the right
dock(log, "right", 4) dock(settings, "right", 448)
log:Hide() dock(settings, "right", 4)
log:Show() dock(log, "right", 4) dock(settings, "right", 448)
settings:Hide() dock(log, "right", 4)
settings:Show() dock(settings, "right", 448)
main.right = 1900
G.drag(main, 1500, 800)
dock(log, "left", -4) dock(settings, "left", -448)
G.resize(log, 600, 500)
dock(log, "left", -4) dock(settings, "left", -608)
eq(log.points.BOTTOMRIGHT, nil, "resizing opts out of matching the main height")
eq(log.dontSave, true, "resizing cannot save a docked position")
eq(log.userPlaced, false, "resizing is not a drag")
eq(OneButtonGoldDB.logSize[1], 600, "keeps the existing log size key")
G.resize(settings, 450, 470)
eq(OneButtonGoldDB.settingsSize[2], 470, "settings has its own size")
eq(OneButtonGoldDB.size, nil, "side frames do not change the main size")

G.drag(settings, 1510, 400)
eq(settings.dontSave, false, "dragging enables native position persistence")
local place = settings.points.TOPLEFT
main.right = 760
G.drag(main, 320, 800)
dock(log, "right", 4)
eq(settings.points.TOPLEFT, place, "a dragged window no longer follows main")
main:Hide()
eq(log.shown or settings.shown, false, "both side windows close with the main window")
main:Show()
eq(log.shown or settings.shown, false, "side windows stay closed when main returns")
settings:Show()
eq(settings.points.TOPLEFT, place, "reopening keeps its own place")

login()
main:Show() settings:Show() log:Show()
eq(settings.points.TOPLEFT[1], UIParent, "dragged window is still independent after reload")
eq(settings.points.TOPLEFT[3], 1510, "keeps horizontal position after reload")
eq(settings.points.TOPLEFT[4], 400, "keeps vertical position after reload")
eq(settings:GetHeight(), 470, "keeps settings height after reload")
eq(log:GetWidth(), 600, "keeps old log width after reload")
eq(log:GetHeight(), 500, "keeps old log height after reload")
dock(log, "right", 4)
G.escape()
eq(main.shown or log.shown or settings.shown, false, "Escape closes all open windows")
-- Exclude main from Escape temporarily so its hide hook cannot mask missing side registrations.
table.remove(UISpecialFrames, 1)
main:Show() log:Show() settings:Show() G.escape()
eq(main.shown, true, "main is not registered for this check")
eq(log.shown or settings.shown, false, "Escape closes side windows directly")
