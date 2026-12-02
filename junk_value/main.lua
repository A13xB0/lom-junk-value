-- Junk Value: what your junk would sell for. /junkvalue lists it (/junk is
-- Junk Seller's).
--
-- Junk is what this character has no use for, and nothing else:
--
--   * gear that is WORSE (verdict.lua) than what you wear in its slot, or no
--     different (a duplicate), for your class;
--   * gear your class cannot wear at all;
--   * skill books for another class.
--
-- Never junk: anything you wear; anything locked; anything a shop will not
-- buy; upgrades (now, or for a coming level); gear you are not high enough
-- for yet that would be an upgrade once you are; potions, scrolls, ore,
-- charms, quest items and everything else that is not gear or a book.
--
-- The value is each row's sell_value, the same number the bag's own Sell
-- button adds up, so a whole stack counts once at its stack price.

local ADDON, SHARED = ...
local verdict = SHARED.verdict

local kScanMs = 500

local db = saved.open(ADDON)
local settings = db and db:get("settings", {}) or {}
if type(settings) ~= "table" then settings = {} end
for key, default in pairs({worse = true, same = true, other_class = true, books = true,
                           show = false}) do
  if type(settings[key]) ~= "boolean" then settings[key] = default end
end
-- 1.2: marks are on from the start. Turn them on once for anyone who had
-- the old default (off) saved; after that their choice stands.
if settings.marks_v2 ~= true then
  settings.show, settings.marks_v2 = true, true
  if db then db:set("settings", settings) end
end
if type(settings.pulse) ~= "boolean" then settings.pulse = true end
local function save() if db then db:set("settings", settings) end end

local junk = {}         -- bag: {row, value, why}, most valuable first
local junk_ids = {}     -- id -> true, bag and storage, for marking cells
local total, waiting = 0, 0

-- Storage. tlom.storage() is nil until the game has been sent the vault
-- (open your storage once); after that it is read like the bag. What was
-- last seen is kept per character, so the total still shows away from it.
local stored = {}       -- {row, value, why}, most valuable first
local stored_total = 0
local stored_known = false
local stored_at = nil   -- "14:02" when last read
local stored_sig = nil
local next_scan = 0

local function class_ok(info, class)
  local mask = info.required_class or 0
  if mask == 0 or (mask & 15) == 15 then return true end
  return (mask & (1 << class)) ~= 0
end

-- Why a row is junk, or nil when it is not.
local function junk_reason(gear, row, class)
  if row.locked then return nil end
  local info = row.item and tlom.item_info(row.item)
  if info == nil then return nil end
  if info.sellable == false or (row.sell_value or 0) <= 0 then return nil end

  if item_kind and info.kind == item_kind.book then
    if settings.books and not class_ok(info, class) then return L("a book for another class") end
    return nil
  end

  local v = gear.judge(row)
  if v == nil then return false end             -- not known yet: ask again next scan
  if v.state == "none" then return nil end      -- not gear
  if v.state == "worse" and settings.worse then return L("worse than what you wear") end
  if v.state == "same" and settings.same then return L("no better than what you wear") end
  if v.state == "cannot" then
    if not class_ok(info, class) then
      return settings.other_class and L("for another class") or nil
    end
    -- Too high a level or short of a stat: keep it if it will be an upgrade.
    if v.total ~= nil and v.total < 0 and settings.worse then
      return L("worse than what you wear, even once you can wear it")
    end
  end
  return nil
end

local function by_value(a, b) return a.value > b.value end

local function store_key()
  local p = tlom.player()
  return p and p.name and ("storage:" .. p.name) or nil
end

-- What was last seen in storage, from saved data, after a relog.
local function load_stored()
  local key = store_key()
  local s = key and db and db:get(key, nil)
  if type(s) == "table" and type(s.count) == "number" and type(s.gold) == "number" then
    stored_known, stored_total, stored_at = true, s.gold, type(s.at) == "string" and s.at or nil
    stored = {}
    for i = 1, s.count do stored[i] = false end   -- the count, without the rows
  end
end

local function scan()
  junk, junk_ids, total, waiting = {}, {}, 0, 0
  local gear = verdict
  local stats = tlom.stats()
  if not gear.ready() or stats == nil then return end
  local class = stats.class or 0
  for _, row in ipairs(tlom.items() or {}) do
    if row.equipped == nil or row.equipped == slot.none then
      local why = junk_reason(gear, row, class)
      if why == false then
        waiting = waiting + 1
      elseif why then
        junk[#junk + 1] = {row = row, value = row.sell_value, why = why}
        junk_ids[row.id] = true
        total = total + row.sell_value
      end
    end
  end
  table.sort(junk, by_value)

  local vault = tlom.storage and tlom.storage() or nil
  if vault and vault.items then
    local list, gold = {}, 0
    for _, row in ipairs(vault.items) do
      local why = junk_reason(gear, row, class)
      if why == false then
        waiting = waiting + 1
      elseif why then
        list[#list + 1] = {row = row, value = row.sell_value, why = why}
        junk_ids[row.id] = true
        gold = gold + row.sell_value
      end
    end
    table.sort(list, by_value)
    stored, stored_total, stored_known = list, gold, true
    local c = tlom.clock()
    stored_at = c and string.format("%02d:%02d", c.hour or 0, c.minute or 0) or nil
    -- Kept for the next login, written only when it changes.
    local sig = #list .. "/" .. gold
    local key = store_key()
    if sig ~= stored_sig and key and db then
      stored_sig = sig
      db:set(key, {count = #list, gold = gold, at = stored_at})
    end
  elseif not stored_known then
    load_stored()
  else
    for _, j in ipairs(stored) do if j then junk_ids[j.row.id] = true end end
  end
end

panels[#panels + 1] = function()
  if window.scene ~= "game" then return end
  local now = tlom.now()
  verdict.refresh()
  if now >= next_scan then
    next_scan = now + kScanMs
    scan()
  end
end

-- --- above the bag --------------------------------------------------------

-- Defined further down; the bar below calls it when Mark all is pressed.
local mark_all_for_seller

-- Junk Seller, when it is installed and on.
local function seller()
  return addons.use and addons.use("junk_seller") or nil
end


local function summary()
  if #junk == 0 then return L("No junk in your bag.") end
  return L("Junk: {count} items, worth {gold} gold", {count = #junk, gold = ui.commas(total)})
end

local function storage_summary()
  if not stored_known then return L("Storage: open it once to count its junk.") end
  if #stored == 0 then return L("No junk in storage.") end
  local words = {count = #stored, gold = ui.commas(stored_total), at = stored_at or "?"}
  local vault = tlom.storage and tlom.storage() or nil
  if vault then return L("Storage junk: {count} items, worth {gold} gold", words) end
  return L("Storage junk: {count} items, worth {gold} gold (as of {at})", words)
end

if window.inject then
  window.inject({
    id = "junk_value.bar", window = "inventory", slot = "top", height = 36,
    draw = function(w, x, y, width, height)
      local bw = 64
      height = 22
      art.text(x + 2, ui.text_y(y, height), summary(),
               #junk > 0 and theme.goldenrod or theme.grey)
      art.text(x + 2, y + 22, storage_summary(), #stored > 0 and theme.goldenrod or theme.grey)
      -- Right on the bar: keep books out of the junk.
      local label = L("Keep books")
      if ui.checkbox({x = x + width - theme.measure(label) - 22, y = y + 20,
                      checked = not settings.books, text = label, owner = w.id}) then
        settings.books = not settings.books
        save()
        next_scan = 0
      end
      if #junk > 0 and seller() then
        local unmarked = 0
        local js = seller()
        for _, j in ipairs(junk) do if not js.marked(j.row.id) then unmarked = unmarked + 1 end end
        if unmarked > 0 and ui.button({x = x + width - bw * 2 - 4, y = y + 2, width = bw, height = 18,
                      text = L("Mark all"), owner = w.id,
                      tip = L("Mark it all for Junk Seller, which sells it at the next shop")}) then
          mark_all_for_seller()
        end
      end
      if #junk > 0 then
        if ui.button({x = x + width - bw, y = y + 2, width = bw, height = 18,
                      text = settings.show and L("Hide") or L("Show"), owner = w.id,
                      tip = L("Mark the junk in your bag")}) then
          settings.show = not settings.show
          save()
        end
      end
    end,
  })
end

-- Taking storage junk out into the bag, so it can be sold. One item at a
-- time (the client allows one item action every 120 ms); it stops when an
-- item does not leave storage, which is what a full bag looks like.
local taking = nil      -- {ids = {...}, i, sent_at, last}

local function still_stored(id)
  local vault = tlom.storage and tlom.storage() or nil
  for _, row in ipairs(vault and vault.items or {}) do
    if row.id == id then return true end
  end
  return false
end

local function take_out_step()
  if taking == nil then return end
  local now = tlom.now()
  if taking.last and still_stored(taking.last) then
    if now - taking.sent_at < 1500 then return end
    tlom.notice(L("Stopped taking junk out: {n} left in storage. Is your bag full?",
                  {n = #taking.ids - taking.i + 2}))
    taking = nil
    return
  end
  if now - (taking.sent_at or 0) < 200 then return end
  local id = taking.ids[taking.i]
  if id == nil then
    tlom.notice(L("Took {n} junk items out of storage.", {n = #taking.ids}))
    taking = nil
    next_scan = 0
    return
  end
  if tlom.storage == nil or tlom.storage() == nil then taking = nil; return end
  tlom.retrieve_item(id)
  taking.last, taking.sent_at, taking.i = id, now, taking.i + 1
end

panels[#panels + 1] = function()
  if window.scene == "game" then take_out_step() end
end

if window.inject then
  window.inject({
    id = "junk_value.storage", window = "storage", slot = "top", height = 22,
    draw = function(w, x, y, width, height)
      local vault = tlom.storage and tlom.storage() or nil
      if vault == nil then return end
      local words = #stored == 0 and L("No junk here.")
                    or L("Junk here: {count} items, worth {gold} gold",
                         {count = #stored, gold = ui.commas(stored_total)})
      art.text(x + 2, ui.text_y(y, height), words, #stored > 0 and theme.goldenrod or theme.grey)
      if #stored > 0 and taking == nil then
        if ui.button({x = x + width - 74, y = y + 2, width = 74, height = 18,
                      text = L("Take out"), owner = w.id,
                      tip = L("Move the junk into your bag, to sell it")}) then
          local ids = {}
          for _, j in ipairs(stored) do if j then ids[#ids + 1] = j.row.id end end
          taking = {ids = ids, i = 1, sent_at = 0}
        end
      end
    end,
  })
end

-- --- marks on junk cells --------------------------------------------------

-- Very obvious on purpose: a red wash that breathes, a thick red frame and
-- a dark band across the top that says JUNK.
local kRed = {0.95, 0.12, 0.08, 1}
local kBand = {0.05, 0.02, 0.02, 0.85}
local kWord = {1.00, 0.85, 0.80, 1}

local function junk_mark(x, y, w, h)
  local wash = 0.38
  if settings.pulse then wash = 0.30 + 0.18 * (0.5 + 0.5 * math.sin(tlom.now() / 260)) end
  art.rect(x, y, w, h, {kRed[1], kRed[2], kRed[3], wash})
  local t = 2                                         -- frame thickness
  art.rect(x, y, w, t, kRed)
  art.rect(x, y + h - t, w, t, kRed)
  art.rect(x, y, t, h, kRed)
  art.rect(x + w - t, y, t, h, kRed)
  local word = L("JUNK")
  local line = theme.line()
  art.rect(x + t, y + t, w - t * 2, line, kBand)
  art.text(x + math.floor((w - theme.measure(word)) / 2), y + t, word, kWord)
end

if items.decorate then
  items.decorate(ADDON, function(cell)
    if not settings.show or cell.ghost or cell.item == nil then return end
    if (cell.window ~= "inventory" and cell.window ~= "storage") or not junk_ids[cell.item.id] then
      return
    end
    junk_mark(cell.x, cell.y, cell.width, cell.height)
  end)
end

-- --- handing the list to Junk Seller -------------------------------------
--
-- Junk Seller (the catalogue addon) sells everything marked with its coin
-- the next time a shop that buys is opened. Only when this button is
-- pressed is anything marked: Junk Value itself never sells.

mark_all_for_seller = function()
  local js = seller()
  if js == nil then return 0 end
  local n = 0
  for _, j in ipairs(junk) do
    if not js.marked(j.row.id) and js.mark(j.row.id) then n = n + 1 end
  end
  tlom.notice(L("Marked {n} items for Junk Seller: they sell the next time you open a shop that buys.",
                {n = n}))
  return n
end

-- --- /junkvalue -----------------------------------------------------------

commands.register("junkvalue", function(rest)
  local word = (rest or ""):match("^%s*(%S*)") or ""
  if word == "books" then
    settings.books = not settings.books
    save()
    next_scan = 0
    tlom.notice(settings.books and L("Books for other classes count as junk again.")
                or L("Keeping books: none count as junk."))
    return
  end
  if word == "mark" then
    scan()
    mark_all_for_seller()
    return
  end
  if word == "show" then
    settings.show = not settings.show
    save()
    return
  end
  scan()
  tlom.notice(summary())
  for i = 1, math.min(#junk, 12) do
    local j = junk[i]
    tlom.notice(L("{name}: {gold} gold, {why}", {
      name = ui.readable(j.row.name or j.row.item or "?"), gold = ui.commas(j.value), why = j.why}))
  end
  if #junk > 12 then
    tlom.notice(L("and {n} more.", {n = #junk - 12}))
  end
  tlom.notice(storage_summary())
  local shown = 0
  for _, j in ipairs(stored) do
    if j and shown < 12 then
      shown = shown + 1
      tlom.notice(L("{name}: {gold} gold, {why}", {
        name = ui.readable(j.row.name or j.row.item or "?"), gold = ui.commas(j.value), why = j.why}))
    end
  end
  if waiting > 0 then
    tlom.notice(L("{n} items are still being looked up and are not counted yet.", {n = waiting}))
  end
end, {use = "/junkvalue [show|mark|books]", about = L("What the junk in your bag would sell for.")})

-- --- settings page --------------------------------------------------------

addons.register({
  id = ADDON,
  name = "Junk Value",
  summary = "What your junk would sell for.",
  panel = function(w, x, y, width, height)
    local line = theme.line()
    local rows = {
      {"worse", L("Gear worse than what I wear")},
      {"same", L("Gear no better than what I wear")},
      {"other_class", L("Gear for other classes")},
      {"books", L("Skill books for other classes")},
    }
    if ui.checkbox({x = x + 260, y = y, checked = settings.show,
                    text = L("Mark junk in the bag and storage"), owner = w.id}) then
      settings.show = not settings.show
      save()
    end
    if ui.checkbox({x = x + 260, y = y + line * 1.5, checked = settings.pulse,
                    text = L("Make the marks pulse"), owner = w.id}) then
      settings.pulse = not settings.pulse
      save()
    end
    art.text(x, y, L("Count as junk:"), theme.text)
    for i, r in ipairs(rows) do
      if ui.checkbox({x = x, y = y + line * (i * 1.5), checked = settings[r[1]],
                      text = r[2], owner = w.id}) then
        settings[r[1]] = not settings[r[1]]
        save()
        next_scan = 0
      end
    end
    art.text(x, y + line * 8, summary(), theme.goldenrod)
    art.text(x, y + line * 9, storage_summary(), theme.goldenrod)
    art.text(x, y + line * 10,
             L("Locked items, upgrades and gear you will grow into are never junk."), theme.grey)
  end,
})
