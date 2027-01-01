-- Talks with the program beside the game, tools/link.py, when the player runs it. See docs/adr/0002.
-- We tell through the game's log. It answers in small addons that load on demand, one for each answer, and puts the
-- sound file of one back when its answer is complete.
local _, ns = ...
local L = {}
ns.Link = L

local SLOT = "OneButtonGoldLink%d"
local FILLER, LINES = ("x"):rep(800), 170 -- the game keeps the last lines of its log in memory: these push ours to the disk
local session = time() .. "-" .. math.random(1e6) -- each login and /reload is a new one: every slot loads once in it
local slot = 1 -- where the next answer comes
local armed -- the program heard us: until then a sound file tells nothing
local asked, takers = {}, {} -- what we ask each time it hears us, and who takes each kind of answer

local function tell(text)
  C_Log.LogMessage(("OBG %s %d %s"):format(session, slot, text))
  for i = 1, LINES do C_Log.LogMessage("OBGPAD " .. i .. " " .. FILLER) end
end

-- True while the sound file of a slot is there. It is empty, and makes no sound.
local function ready(n)
  local plays, handle = PlaySoundFile(("Interface\\AddOns\\%s\\ready.wav"):format(SLOT:format(n)), "Master")
  if handle then StopSound(handle) end
  return plays
end

-- The program takes every sound file away when it hears this, or when it starts and hears nothing.
local function hello()
  armed = false
  tell("hello")
end

local function listen()
  if not armed then
    if ready(slot) then return end
    armed = true
    for _, text in ipairs(asked) do tell(text) end
  elseif ready(slot) then
    OneButtonGoldAnswer = nil
    C_AddOns.LoadAddOn(SLOT:format(slot))
    local answer = OneButtonGoldAnswer
    slot, OneButtonGoldAnswer = slot + 1, nil
    if not (answer and answer.session == session) then return hello() end -- a program that just started put every sound file back
    local take = takers[answer.kind]
    if take then take(answer) end
  end
end

-- Asks the program, each time it hears us. Without it nothing is asked, and no answer comes.
function L.Ask(text)
  asked[#asked + 1] = text
  if armed then tell(text) end
end
-- take(answer) gets each answer of this kind: the table the program wrote.
function L.On(kind, take) takers[kind] = take end

ns.On("PLAYER_LOGIN", function()
  if not C_AddOns.DoesAddOnExist(SLOT:format(1)) then return end -- the program never installed its slots
  hello()
  C_Timer.NewTicker(1, listen)
  ns.On("PLAYER_LOGOUT", function() tell("bye") end) -- it puts every sound file back: the game only knows those it starts with
end)
