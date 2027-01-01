-- Exercises the data file built from Blizzard's Game Data API: the addon reads what the build wrote.
local G = ...
local eq = G.eq

G.start()
eq(G.ns.Published.version, "1.60.1", "the game version the data was built from")
eq(G.ns.Published.build, 70399, "and its build")
eq(G.ns.Published.built, 1798824877, "and when it was built")
