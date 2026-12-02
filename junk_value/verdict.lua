-- Junk Value: is a piece of gear better or worse than what you wear, for
-- your class? The same judgement Gear Check makes, carried here so Junk
-- Value needs nothing else installed. model.lua does the arithmetic.

local ADDON, SHARED = ...
local model = SHARED.model

local kBetter, kWorse = 0.005, -0.005   -- within half a percent is "the same"
local kAhead = 1                        -- an upgrade this many levels off is kept
local kFoeAgility = 20                  -- a plain monster, when none is targeted
local kPerFrame = 50                    -- new verdicts per frame, at most

local kSlots = {}
for _, name in ipairs({"weapon", "armour", "helmet", "necklace", "bracelet_l", "bracelet_r",
                       "ring_l", "ring_r", "shoes", "shield", "belt"}) do
  if slot[name] then kSlots[#kSlots + 1] = slot[name] end
end

local kRequires = {
  [2] = "max_ac", [3] = "max_mr", [4] = "max_dc", [5] = "max_mc", [6] = "max_sc",
  [7] = "max_health", [8] = "max_mana", [9] = "accuracy", [10] = "agility",
}

local V = {}
local ctx, cache, last_sig, last_foe = nil, {}, nil, nil
local budget = kPerFrame

local function stats_of(item, info)
  return item and tooltip.item_stats(item, info) or nil
end

local function base_stats(st, player, worn)
  local b = {
    min_dc = st.min_damage, max_dc = st.max_damage,
    min_mc = st.min_mc, max_mc = st.max_mc, min_sc = st.min_sc, max_sc = st.max_sc,
    min_ac = st.min_armour, max_ac = st.max_armour, min_mr = st.min_mr, max_mr = st.max_mr,
    accuracy = st.accuracy, agility = st.agility, luck = st.luck,
    attack_speed = st.attack_speed, critical_chance = st.critical_chance,
    critical_tenths = (st.critical_damage or 0) * 10 + (st.critical_damage_tenths or 0),
    max_health = st.max_health or (player and player.max_health),
    max_mana = st.max_mana or (player and player.max_mana),
    dc_percent = 0, mc_percent = 0, sc_percent = 0,
  }
  for _, row in pairs(worn) do
    local s = stats_of(row)
    if s then
      b.dc_percent = b.dc_percent + (s.dc_percent or 0)
      b.mc_percent = b.mc_percent + (s.mc_percent or 0)
      b.sc_percent = b.sc_percent + (s.sc_percent or 0)
    end
  end
  return b
end

local function current_foe()
  local t = tlom.target and tlom.target()
  if t and t.kind == 2 and not t.dead then
    local c = tlom.creature(t.id)
    if c and c.found ~= false and c.agility then
      last_foe = {min_ac = c.min_ac, max_ac = c.max_ac, min_mr = c.min_mr,
                  max_mr = c.max_mr, agility = c.agility}
    end
  end
  return last_foe or {agility = kFoeAgility}
end

-- Call once a frame: rebuilds the picture of the character, and forgets
-- old verdicts when anything that matters has changed.
function V.refresh()
  budget = kPerFrame
  local st, player = tlom.stats(), tlom.player()
  if st == nil or player == nil then ctx = nil; return end
  local worn, ids = {}, {}
  for _, row in ipairs(tlom.items() or {}) do
    if row.equipped ~= nil and row.equipped ~= slot.none then
      worn[row.equipped] = row
      ids[#ids + 1] = tostring(row.id)
    end
  end
  local foe = current_foe()
  ctx = {class = st.class or 0, level = player.level or 0, worn = worn, foe = foe,
         base = base_stats(st, player, worn)}
  local b = ctx.base
  local sig = table.concat(ids, ",") .. "|" .. table.concat({
    ctx.class, ctx.level, b.min_dc or 0, b.max_dc or 0, b.min_mc or 0, b.max_mc or 0,
    b.min_sc or 0, b.max_sc or 0, b.min_ac or 0, b.min_mr or 0, b.accuracy or 0,
    b.agility or 0, b.luck or 0, b.attack_speed or 0, b.max_health or 0,
    foe.agility or 0, foe.min_ac or 0, foe.min_mr or 0}, ",")
  if sig ~= last_sig then cache, last_sig = {}, sig end
end

function V.ready() return ctx ~= nil end

local function class_ok(info)
  local mask = info.required_class or 0
  if mask == 0 or (mask & 15) == 15 then return true end
  return (mask & (1 << ctx.class)) ~= 0
end

local function short(info)
  local key = kRequires[info.requirement or 0]
  local amount = info.requirement_amount or 0
  return key ~= nil and amount > 0 and (tonumber(ctx.base[key]) or 0) < amount
end

local function best_swap(item, info, fits)
  local on = stats_of(item, info)
  local v
  for _, s in ipairs(fits) do
    local total = model.compare(ctx.class, ctx.base, stats_of(ctx.worn[s]), on, ctx.foe)
    if v == nil or total > v.total then v = {total = total} end
  end
  if v.total > kBetter then v.state = "better"
  elseif v.total < kWorse then v.state = "worse"
  else v.state = "same" end
  return v
end

-- {state = "better" | "soon" | "worse" | "same" | "cannot" | "none", total}
-- or nil when it cannot be said yet (ask again later).
function V.judge(item)
  if ctx == nil or item == nil or item.item == nil then return nil end
  if item.equipped ~= nil and item.equipped ~= slot.none then return nil end
  local key = item.id or ("kind:" .. tostring(item.item))
  local hit = cache[key]
  if hit then return hit end
  if budget <= 0 then return nil end
  budget = budget - 1

  local info = tlom.item_info(item.item)
  if info == nil then return nil end
  local kind = item.kind or info.kind
  local fits = {}
  for _, s in ipairs(kSlots) do
    if items.goes_in(kind, s, item) then fits[#fits + 1] = s end
  end
  local v
  if #fits == 0 then
    v = {state = "none"}
  elseif item.max_durability and item.max_durability > 0 and (item.durability or 1) <= 0 then
    v = {state = "cannot", hypo = false}
  elseif not class_ok(info) then
    v = {state = "cannot"}
  elseif (info.required_level or 0) > ctx.level then
    if info.required_level - ctx.level <= kAhead then
      v = best_swap(item, info, fits)
      v.state = v.state == "better" and "soon" or "cannot"
    else
      v = {state = "cannot"}
    end
  elseif not items.can_use(info) or short(info) then
    v = {state = "cannot"}
  else
    v = best_swap(item, info, fits)
  end
  if v.state == "cannot" and v.total == nil and v.hypo ~= false and class_ok(info) then
    v.total = best_swap(item, info, fits).total
  end
  cache[key] = v
  return v
end

SHARED.verdict = V
return V
