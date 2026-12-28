-- Exercises onboarding before the first plan.
local G, S = ...
local eq, has = G.eq, G.has
local phase, text = S.phase, S.text
local C

---------------------------------------------------------------- professions whose recipes we do not know yet
do
  C = G.start() eq(text(), "Nothing to do now", "no professions")
  G.professions = { "Herbalism", false, "Mining", "Tailoring", false, "Fishing" }
  local step = C.NextStep()
  eq(step.text, "Open Tailoring", "past the empty slots") eq(step.spell, "Tailoring", "its spell") eq(step.run, nil, "the player casts it") eq(step.run, nil, "not us")
  G.learned = {} G.learn("Tailoring") step = C.NextStep()
  eq(step.text, "Open Mining", "nothing usable in Tailoring, not asked again") eq(step.spell, "Smelting", "Mining opens with Smelting")
  for _, view in ipairs({ "linked", "guild", "npc" }) do G.viewing = view G.learn("Mining") G.viewing = nil eq(text(), "Open Mining", view .. " window is not ours") end
  G.learn("Mining") eq(text(), "Nothing to do now", "gathering is never offered")
  G.fire("PLAYER_LOGIN") eq(text(), "Nothing to do now", "nor asked again after the next login")
  G.start() G.professions = { false, "Mining", false } eq(text(), "Open Mining", "between empty slots")

  C = G.start() G.learn("Mining") G.fire("MERCHANT_SHOW") G.fire("MERCHANT_CLOSED") C.MakePlan()
  G.bag = { [1] = 200, [2] = 100 } G.professions = { "Mining", "Tailoring" }
  eq(#phase("craft"), 1, "a craft is planned")
  eq(phase("craft")[1].spell, "Smelting", "its row opens the profession") G.profession = "Mining" eq(phase("craft")[1].spell, nil, "not when it is open") G.profession = nil
  -- A click on a craft finds its recipe in Blizzard's list, now or when its profession opens.
  local craft = phase("craft")[1].craft
  local function opens(prof) G.profession = prof G.fire("TRADE_SKILL_LIST_UPDATE") G.second() end
  local function closes() G.profession = nil G.fire("TRADE_SKILL_CLOSE") end
  G.ns.Craft.Find(craft) eq(G.search, nil, "still closed") opens("Mining") eq(G.search, "Recipe" .. craft.recipe, "found once open")
  G.search = nil opens("Mining") eq(G.search, nil, "only once: the player may search for something else")
  G.ns.Craft.Find(craft) eq(G.search, "Recipe" .. craft.recipe, "at once when open") closes()
  G.search = nil G.ns.Craft.Find(craft) opens("Tailoring") eq(G.search, nil, "not in another profession") closes()
  G.clock = G.clock + 10 opens("Mining") eq(G.search, nil, "forgotten after ten seconds") closes()
  OneButtonGoldCharDB.read.Tailoring = nil -- unread again, for the checks below
  eq(text(), "Open Tailoring", "before the plan we have") OneButtonGoldCharDB.read.Tailoring = true
  step = C.NextStep() has(step.text, "Craft ") eq(step.about, "Opens Mining", "then the plan") eq(step.spell, "Smelting", "same spell for a craft") OneButtonGoldCharDB.read.Tailoring = nil

  -- No new plan before every profession is read. The old one stays.
  local old = OneButtonGoldCharDB.plan
  G.professions = { "Mining", "Tailoring", "Cooking" } C.MakePlan()
  eq(OneButtonGoldCharDB.plan, old, "no new plan yet")
  step = C.NextStep() eq(step.text, "Open Tailoring", "before the old plan") eq(step.spell, "Tailoring", "one click opens it")
  G.learn("Tailoring") eq(text(), "Open Cooking", "then the next one") C.MakePlan() eq(OneButtonGoldCharDB.plan, old, "still not")
  G.learn("Cooking") eq(C.NextStep().about, "Opens Mining", "all read: on with the old plan") C.MakePlan() eq(OneButtonGoldCharDB.plan ~= old, true, "and a new one can be made")
  G.start() G.professions = { "Mining" } G.learn("Smelting") eq(text(), "Nothing to do now", "a window named after its spell locks nobody out")
end

G.new() G.restored = true G.login(true) OneButtonGoldFrame:Show() eq(OneButtonGoldFrame.go.text, "Nothing to do now", "never empty when the game has put it back")
G.start(true) G.professions = { "Mining" } OneButtonGoldFrame:Show() G.fire("PLAYER_MONEY")
eq(OneButtonGoldCastButton.shown, true, "offers the spell") eq(OneButtonGoldCastButton.attributes.spell, "Smelting", "the right one")
eq(#G.rows, 3, "a title, one profession and the scan") eq(G.rows[1].note, "1 of 2", "scanned before") eq(OneButtonGoldFrame.amount.shown, false, "no planning")
G.learn("Mining") eq(OneButtonGoldCastButton.shown, false, "read, so no spell") eq(OneButtonGoldFrame.go.text, "Nothing to do now", "next")
eq(G.rows[1].text, OneButtonGoldCharDB.plan.why[1][1], "unlocked: the plan says why it is empty") eq(OneButtonGoldFrame.amount.shown, true, "planning")
G.professions = { "Mining", "Tailoring" } G.fire("SKILL_LINES_CHANGED") eq(OneButtonGoldFrame.amount.shown, false, "a new profession locks it again")
