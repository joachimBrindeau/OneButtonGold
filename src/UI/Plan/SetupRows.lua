-- Presents what remains before planning is available.
local _, ns = ...

local TO_DO = "Interface\\RaidFrame\\ReadyCheck-Waiting"
-- Instead of the plan, until all is set up. A click on a profession opens it.
function ns.UI.SetupRows(todo)
  local rows, done = {}, 0
  for i, p in ipairs(todo) do
    if p.read then done = done + 1 end
    rows[i + 1] = ns.UI.Line(p.name, p.read and "Done" or p.spell and "Click to open" or "To do",
      p.read and "Interface\\RaidFrame\\ReadyCheck-Ready" or TO_DO, { done = p.read, item = not p.read and p or nil })
  end
  rows[1] = ns.UI.Line("Set up to unlock planning", ("%d of %d"):format(done, #todo), "Interface\\Icons\\INV_Misc_Book_09", { active = true })
  if not GetBindingKey(ns.UI.NEXT_BINDING) then
    rows[#rows + 1] = ns.UI.Line("Optional: key for the next step", "Click to set", TO_DO, { item = { setKey = true } })
  end
  tAppendAll(rows, ns.UI.AddonLines())
  return rows
end
