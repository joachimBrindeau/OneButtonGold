-- Presents what remains before planning is available.
local _, ns = ...

-- Instead of the plan, until all is set up. A click on a profession opens it.
function ns.UI.SetupRows(todo)
  local rows, done = {}, 0
  for i, p in ipairs(todo) do
    if p.read then done = done + 1 end
    rows[i + 1] = { text = p.name, note = p.read and "Done" or p.spell and "Click to open" or "To do", done = p.read,
      item = not p.read and p or nil,
      icon = p.read and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  rows[1] = { text = "Set up to unlock planning", note = ("%d of %d"):format(done, #todo), active = true, icon = "Interface\\Icons\\INV_Misc_Book_09" }
  if not GetBindingKey(ns.UI.NEXT_BINDING) then
    rows[#rows + 1] = { text = "Optional: key for the next step", note = "Click to set", item = { setKey = true },
      icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
  end
  return rows
end
