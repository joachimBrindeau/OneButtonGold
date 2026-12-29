-- The gold and time it takes to earn a balance.
local _, ns = ...
local P = ns.Planner

function P.Earn(key, qty, env)
  local best, score, why
  local held, steps, buys, gold, seconds = {}, {}, {}, 0, 0
  local used, pending, reserved = {}, {}, {}
  local function have(k) return held[k] or env.have(k) end
  -- Inputs reserved for a later step still occupy room until that step spends them.
  local function room(k) return env.room(k) - (have(k) + (reserved[k] or 0) - env.have(k)) end
  local function reserve(k, n) reserved[k] = (reserved[k] or 0) + n end
  local function spend(costs, runs)
    for _, cost in ipairs(costs) do reserve(cost.key, -cost.qty * runs) end
  end
  local function give(outputs, runs)
    for _, g in ipairs(outputs) do held[g.key] = have(g.key) + g.qty * runs end
  end
  local function yield(r, k)
    local n = 0
    for _, g in ipairs(r.gives) do
      if not g.qty then return 0, "Unknown reward amount for " .. g.key .. " from " .. r.id end
      if g.key == k then n = n + g.qty end
    end
    return n
  end
  local source
  local function take(costs, i, runs, depth, done)
    local cost = costs[i]
    if not cost then return done() end
    if not cost.qty then why = "Unknown input amount for " .. cost.key return end
    local k, need = cost.key, cost.qty * runs
    source(k, need, depth, function()
      held[k] = have(k) - need
      reserve(k, need)
      take(costs, i + 1, runs, depth, done)
      reserve(k, -need)
      held[k] = have(k) + need
    end, true)
  end

  source = function(k, need, depth, done, input)
    env.pause()
    local before = have(k)
    if need <= before then return done() end
    local id = input and tonumber(k:match("^i(%d+)$"))
    local price = id and env.price(id)
    if price then
      local old, sum = buys[id], gold
      held[k], buys[id], gold = need, (old or 0) + need - before, gold + (need - before) * price
      done()
      held[k], buys[id], gold = before, old, sum
    end
    local records = env.giving(k)
    if not records[1] then
      if not price then why = (id and "No known price or exchange for " or "No known exchange for ") .. k end
      return
    end
    if depth <= 0 then why = "Exchange depth reached for " .. k return end

    for _, r in ipairs(records) do
      env.pause()
      local open, reason = env.open(r)
      local old = used[r.id] or 0
      local left = env.left(r) - old
      local amount, missing = yield(r, k)
      local duration = open and env.seconds(r)
      if not open then why = reason or ("Exchange closed: " .. r.id)
      elseif left < 1 then why = "Exchange run limit reached for " .. r.id
      elseif missing then why = missing
      elseif not r.takes then why = "Unknown inputs for " .. r.id
      elseif not duration then why = "Unknown time for " .. r.id
      elseif amount > 0 and not pending[r.id] then
        local runs = math.min(math.floor(left), math.ceil((need - before) / amount), math.floor(room(k) / amount))
        if runs < 1 then why = "Not enough room for " .. k .. " from " .. r.id
        else
          for alt, costs in ipairs(r.takes) do
            pending[r.id], used[r.id] = true, old + runs
            take(costs, 1, runs, depth - 1, function()
              spend(costs, runs)
              give(r.gives, runs)
              for _, output in ipairs(r.gives) do
                if room(output.key) < 0 then
                  give(r.gives, -runs)
                  spend(costs, -runs)
                  why = "Not enough room for " .. output.key .. " from " .. r.id
                  return
                end
              end
              local time = seconds
              pending[r.id] = nil
              seconds = seconds + runs * duration
              steps[#steps + 1] = { id = r.id, alt = alt, runs = runs }
              if have(k) > before then source(k, need, depth, done, input) end
              steps[#steps], seconds = nil, time
              give(r.gives, -runs)
              spend(costs, -runs)
              pending[r.id] = true
            end)
            pending[r.id], used[r.id] = nil, old
          end
        end
      end
    end
  end

  source(key, have(key) + qty, env.depth, function()
    local net = gold + env.have("g") - have("g")
    local total = net + env.wage * seconds
    if score and score <= total then return end
    score = total
    best = { gold = net, seconds = seconds, steps = {}, buys = {} }
    for i, step in ipairs(steps) do best.steps[i] = step end
    for id, n in pairs(buys) do best.buys[id] = n end
  end)
  if best then return best end
  return nil, why or ("No known exchange for " .. key)
end
