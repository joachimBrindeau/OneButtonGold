-- lua tests/size.lua: fails when the addon has more lines of code than MAX. Blank lines and comments are free.
-- Make room by deleting or reusing first. Raise MAX only in the commit that needs it, and say why there.
-- 7 more to visit the nearest vendor first.
-- 1 more for the current plan in a section of its own.
-- 11 more to judge new recipes over several plans, also those above our skill, and sales against the plan.
local MAX = 2920

local total = 0
for file in io.lines("OneButtonGold.toc") do
  file = file:match("^%s*([^#%s]+%.lua)%s*$")
  if file then
    for line in io.lines(file) do
      if line:find("%S") and not line:find("^%s*%-%-") then total = total + 1 end
    end
  end
end
assert(total > 0, "OneButtonGold.toc lists no Lua files")
print(total .. " of " .. MAX .. " lines of code")
if total > MAX then
  io.stderr:write("Too much code. Delete, reuse, or call the game instead. See Rules in docs/ARCHITECTURE.md.\n")
  os.exit(1)
end
