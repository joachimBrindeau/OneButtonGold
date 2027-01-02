-- The profiles: how a player likes to make gold. All tuning is here, and the planner only reads it.
-- What keeps the gold safe is no part of a profile: price limits, days of history and the cost floor are the same in all.
local _, ns = ...
local P = ns.Planner

-- What a profile can set, with the value it has when it does not.
P.BASE = {
  craft = 1, -- what a second of crafting counts for, 0 when the player is away from the keyboard
  point = 0, -- the seconds of work that a skill point is worth. Above 0, a craft may lose gold for one: what the player accepts
  skillTime = 1, -- what a second of crafting counts for in runs that give skill and lose no gold. Trips always count in full
  plain = 1, -- 0: only runs that give skill, so nothing just for gold. Only where a point is worth something
  typical = 0, -- 1: what gives skill is planned at its usual price, not at the low end. In 23 days of scans, with no loss accepted, the
  -- crafts this adds gained on average in early and late days, about one in four at a loss. Today's price alone lost in the early days
  least = 0, -- crafts that give less skill than this only count for it when the plan then gives more, see P.Plan
  gold = 0.5, -- the part of the gold we carry that a plan may spend, when the player set no limit
  small = 0, -- up to this much copper, a plan may spend most of a small purse instead, see C.Budget
  share = 0.34, -- most of that one product may use
  days = 10, -- where the daily sales are known, those of this many days count instead of what is listed: a fifth to half of a day, see P.Share
  hold = 0.1, -- the part of their cost that goods count as losing for each day they wait for a buyer, after the first
  listed = 0.02, maxListed = 0.05, -- how much of what is listed we add of a product: at first, and at most, to use the gold
  collect = 0, -- 1: makes no plan for gold, but leads to every recipe of one profession
  payback = 10, -- plans within which a new recipe must repay its cost
  clean = 0, -- 1: sells what the character holds, and only crafts what uses some of it
}

-- In the order of the menu. The first is the default. key is saved: never change one. about: its tooltip.
P.PROFILES = {
  -- days: larger batches sell a smaller part, but pay better for the way. With 100g, plans for five past days, at the prices of the
  -- next scan and the part that our own batches sold, earned 9 to 19g an hour after deposits, against 7 to 10g with 10 days.
  { key = "earner", label = "Earner", about = "The most gold per hour, for as long as you play.", days = 30 },
  { key = "crafter", label = "Crafter", about = "More AFK: crafting time does not count, so long crafts are fine.", craft = 0 },
  { key = "leveler", label = "Leveler", about = "Only crafts that give profession skill. The gear sets the most to lose for a point.",
    point = 60, skillTime = 0, plain = 0, typical = 1, least = 0.5, small = 10000 },
  { key = "learner", label = "Learner", about = "Leads to every recipe of the profession you choose. Makes no new plans for gold.", collect = 1 },
  { key = "cleaner", label = "Cleaner", about = "Sells what is in your bags and bank for the most gold. Crafts it first when that pays more.",
    clean = 1, craft = 0, payback = 0 },
}
for _, p in ipairs(P.PROFILES) do setmetatable(p, { __index = P.BASE }) end

-- The label of the first profile that turns this setting on, for texts about it. No other file names a profile.
function P.LabelWith(setting)
  for _, p in ipairs(P.PROFILES) do if p[setting] > P.BASE[setting] then return p.label end end
end
