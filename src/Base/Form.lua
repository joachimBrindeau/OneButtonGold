-- Brings what older versions saved to the form of today, once.
local _, ns = ...

-- Each step runs once for each character, in this order. To save something in another form, add a step at the end.
local STEPS = {
  function(db, char)
    for name, p in pairs(char.posted) do
      if not p.id then char.posted[name] = nil else p.most = p.most or p.cost / p.qty end
    end
    for _, k in ipairs(char.sold) do
      local qty, total = k.key:match(":(%d+):(%d+)$")
      k.unit = k.unit or total / qty
    end
    for _, market in pairs(db.sales) do
      for _, s in pairs(market) do
        if type(s) == "table" then s.since = s.since or s.at end -- a number: a sale from before each market had its own
      end
    end
    -- From before recipes had takes and gives: their profession must be opened again.
    for _, recipes in ipairs({ char.recipes, char.lessons }) do
      for id, r in pairs(recipes) do
        if r.inputs then
          recipes[id] = nil
          ns.Sources.ForgetRead(r.prof)
        end
      end
    end
  end,
  -- From before enchants without goods were kept: every profession must be opened again.
  function(_, char)
    for id, r in pairs(char.recipes) do if not r.takes then char.recipes[id] = nil end end
    for prof in pairs(char.read) do ns.Sources.ForgetRead(prof) end
  end,
  -- From before Blizzard's data told what teaches a recipe: items found by name, which two recipes can share.
  function(_, char)
    for _, r in pairs(char.lessons) do r.items, r.itemsLocale = nil, nil end
  end,
  -- From before scans told which bags there are.
  function(db) db.bags = nil end,
  -- From before enchants left out for lack of an item had a kind of their own in the log: they were told as a missing tool.
  function(_, char)
    for _, e in ipairs(char.log) do if e.kind == "skipped" and e.why == ns.Sources.NO_TARGET then e.kind = "targetless" end end
  end,
  -- From before special offers were kept by seller. All characters share them, so another one may have done it.
  function(db)
    for item, seen in pairs(db.special) do
      if type(seen.who) == "string" then
        local sellers = seen.others or {}
        sellers[seen.who], seen.others = seen, nil
        db.special[item] = sellers
        for _, offer in pairs(sellers) do offer.who = nil end
      end
    end
  end,
  -- Delivery crafts were already saved apart from the plan, without a line mark.
  function(_, char)
    for _, line in ipairs(char.deliveryCrafts or {}) do ns.Planner.MarkDelivery(line) end
  end,
}

ns.On("PLAYER_LOGIN", function()
  for i = (ns.char.form or 0) + 1, #STEPS do
    STEPS[i](ns.db, ns.char)
    ns.char.form = i
  end
end)
