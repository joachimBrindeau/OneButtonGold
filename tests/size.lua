-- lua tests/size.lua: fails when the addon has more lines of code than MAX. Blank lines and comments are free.
-- Make room by deleting or reusing first. Raise MAX only in the commit that needs it, and say why there.
-- 2880: setting up in one list, what to do about an empty plan, progress, and the visible row menu (#1 to #10).
-- 20 more for the Auction House, the steps, the map and the log in files of their own: only headers and shared names.
-- 5 more to collect only what the plan needs: one rule for the step, the list and the time.
local MAX = 2891

local total = 0
for file in io.lines("NextGold.toc") do
  file = file:match("^%s*([^#%s]+%.lua)%s*$")
  if file then
    for line in io.lines(file) do
      if line:find("%S") and not line:find("^%s*%-%-") then total = total + 1 end
    end
  end
end
assert(total > 0, "NextGold.toc lists no Lua files")
print(total .. " of " .. MAX .. " lines of code")
if total > MAX then
  io.stderr:write("Too much code. Delete, reuse, or call the game instead. See Rules in docs/ARCHITECTURE.md.\n")
  os.exit(1)
end
