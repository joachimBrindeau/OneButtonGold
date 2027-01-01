-- Names things in plans, and in what the player never wants.
local _, ns = ...

-- How goods to resell and recipes are named in plans, and in what the player never wants.
function ns.VendorKey(id) return "v" .. id end
function ns.RecipeKey(id) return "r" .. id end
-- What the player skips when he keeps goods he could sell.
function ns.SellKey(id) return "sell" .. id end
-- The same for anything worth getting: a recipe, or a bag.
function ns.LessonKey(l) return l.slots and "b" .. l.item or ns.RecipeKey(l.recipe) end
