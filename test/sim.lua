-- Junk Value on top of the real Gear Check, against stand-ins for the game.
-- lua5.4 test/sim.lua junk_value ../lom-gear-check/gear_check
local jdir, gdir = arg[1], arg[2]
slot = {none=0, weapon=1, ring_l=4, ring_r=5}
item_kind = {weapon=1, ring=3, book=7, potion=9}
local K = item_kind
local defs = {
  sword1 = {kind=K.weapon, stats={{key="min_dc",value=10},{key="max_dc",value=30}}, required_level=1},
  sword2 = {kind=K.weapon, stats={{key="min_dc",value=12},{key="max_dc",value=40}}, required_level=1},
  stick  = {kind=K.weapon, stats={{key="min_dc",value=2},{key="max_dc",value=5}}, required_level=1},
  dup    = {kind=K.weapon, stats={{key="min_dc",value=10},{key="max_dc",value=30}}, required_level=1},
  wand   = {kind=K.weapon, stats={{key="min_mc",value=10},{key="max_mc",value=30}}, required_level=1, required_class=2},
  future = {kind=K.weapon, stats={{key="min_dc",value=30},{key="max_dc",value=60}}, required_level=50},
  oldbig = {kind=K.weapon, stats={{key="min_dc",value=1},{key="max_dc",value=2}}, required_level=50},
  wizbook= {kind=K.book, required_level=1, required_class=2, stats={}},
  wbook  = {kind=K.book, required_level=1, required_class=1, stats={}},
  potion = {kind=K.potion, required_level=1, stats={}},
  noshop = {kind=K.weapon, stats={{key="min_dc",value=1},{key="max_dc",value=2}}, required_level=1, sellable=false},
}
local rows = {
  {id=1,  item="sword1", name="Old Sword",  equipped=1, kind=K.weapon, sell_value=100},
  {id=2,  item="sword2", name="New Sword",  equipped=0, kind=K.weapon, sell_value=200},
  {id=3,  item="stick",  name="Stick",      equipped=0, kind=K.weapon, sell_value=10},
  {id=4,  item="dup",    name="Old Sword 2",equipped=0, kind=K.weapon, sell_value=90},
  {id=5,  item="wand",   name="Wand",       equipped=0, kind=K.weapon, sell_value=300},
  {id=6,  item="future", name="Future Axe", equipped=0, kind=K.weapon, sell_value=500},
  {id=7,  item="oldbig", name="Bad Lv50",   equipped=0, kind=K.weapon, sell_value=40},
  {id=8,  item="wizbook",name="Wizard Book",equipped=0, kind=K.book, sell_value=60},
  {id=9,  item="wbook",  name="My Book",    equipped=0, kind=K.book, sell_value=60},
  {id=10, item="potion", name="Potion",     equipped=0, kind=K.potion, sell_value=5, count=20},
  {id=11, item="stick",  name="Locked Stick",equipped=0, kind=K.weapon, sell_value=10, locked=true},
  {id=12, item="noshop", name="Unsellable", equipped=0, kind=K.weapon, sell_value=0},
}
local vault = {capacity = 40, items = {
  {id=101, item="stick", name="Stored Stick", kind=1, sell_value=10},
  {id=102, item="wand",  name="Stored Wand",  kind=1, sell_value=300},
  {id=103, item="sword2",name="Stored Sword", kind=1, sell_value=200},
}}
local vault_open = true
local bag_full = false
local NOW = 1000
local store = {settings = {show = false}}   -- an old saved "off"
local apis, notices, decorators, injects, cmds = {}, {}, {}, {}, {}
tlom = {stats=function() return {class=0, min_damage=20, max_damage=50, accuracy=15, agility=20,
          luck=0, attack_speed=0, critical_chance=0, max_health=600} end,
        player=function() return {id=1, level=30, name="Alex"} end,
        items=function() return rows end, item_info=function(id) return defs[id] end,
        target=function() return nil end, now=function() return NOW end,
        storage=function() return vault_open and vault or nil end,
        clock=function() return {hour=14, minute=2} end,
        retrieve_item=function(id)
          if bag_full then return end
          for i, r in ipairs(vault.items) do if r.id == id then table.remove(vault.items, i); break end end
        end,
        nearby=function() return {} end, notice=function(t) notices[#notices+1] = t end, log=print}
tooltip = {item_stats=function(item, info) info = info or defs[item.item]; local v = {}
             for _, s in ipairs(info.stats) do v[s.key] = s.value end; return v end,
           beside=function() end, change_lines=function() return {} end}
items = {goes_in=function(kind, s) return (kind==K.weapon and s==1) or (kind==K.ring and (s==4 or s==5)) end,
         can_use=function(info) return true end, decorate=function(_, fn) decorators[#decorators+1] = fn end}
saved = {open=function() return {get=function(_,k,d) if store[k] ~= nil then return store[k] end return d end,
                                  set=function(_,k,v) store[k] = v end} end}
commands = {register=function(name, fn) cmds[name] = fn end}
addons = {register=function() end, api=function(id, t) apis[id] = t end, use=function(id) return apis[id] end}
window = {scene="game", inject=function(d) injects[#injects+1] = d end}
panels, overlays = {}, {}
theme = {measure=function(s) return #s*6 end, lime=1, red=2, text=3, grey=4, primary=5, goldenrod=6, line=function() return 12 end}
ui = {checkbox=function() return false end, readable=function(s) return s end, commas=function(n) return tostring(n) end, text_y=function(y) return y end,
      button=function() return false end}
L = function(s, t) return (s:gsub("{(%w+)}", function(k) return tostring((t or {})[k]) end)) end
art = {rect=function() end, text=function(_, _, s) notices[#notices+1] = "BAR: " .. s end, on_ground=function(f) f() end}
local SHARED = {}
assert(loadfile(gdir .. "/model.lua"))("gear_check", SHARED)
assert(loadfile(gdir .. "/main.lua"))("gear_check", SHARED)
assert(loadfile(jdir .. "/main.lua"))("junk_value", {})
for _, p in ipairs(panels) do p() end
cmds.junkvalue("")
print("-- storage open:")
injects[2].draw({id="storage"}, 0, 0, 300, 22)
local marks = {}
apis.junk_seller = {marked=function(id) return marks[id] end, mark=function(id) marks[id]=true; return true end}
cmds.junkvalue("mark")
local m = {} for id in pairs(marks) do m[#m+1]=id end table.sort(m) print("junk seller marked ids:", table.concat(m, ","))
injects[1].draw({id="inventory"}, 0, 0, 300, 22)
for _, n in ipairs(notices) do print(n) end

local function frames(n) for _ = 1, n do NOW = NOW + 50; for _, p in ipairs(panels) do p() end end end
notices = {}
print("-- storage closed, same session:")
vault_open = false; NOW = NOW + 1000; frames(1)
injects[1].draw({id="inventory"}, 0, 0, 300, 22)
for _, n in ipairs(notices) do print(n) end
print("-- saved:", store["storage:Alex"] and (store["storage:Alex"].count .. " items " .. store["storage:Alex"].gold .. "g at " .. store["storage:Alex"].at))

print("-- take out (bag fills after the first):")
vault_open = true; frames(12)
notices = {}
local function press(win, label)
  local old = ui.button
  ui.button = function(d) return d.text == label end
  injects[win].draw({id = "x"}, 0, 0, 300, 22)
  ui.button = old
end
local real_retrieve = tlom.retrieve_item
local n_calls = 0
tlom.retrieve_item = function(id) n_calls = n_calls + 1; if n_calls > 1 then bag_full = true end; real_retrieve(id) end
press(2, "Take out")
frames(60)
for _, n in ipairs(notices) do if not n:match("^BAR") then print(n) end end
local left = {} for _, r in ipairs(vault.items) do left[#left+1] = r.name end
print("left in storage:", table.concat(left, ", "))

print("-- relog, storage not opened yet:")
vault_open = false
panels, injects, notices = {}, {}, {}
assert(loadfile(jdir .. "/main.lua"))("junk_value", {})
NOW = NOW + 1000; for _, p in ipairs(panels) do p() end
injects[1].draw({id="inventory"}, 0, 0, 300, 22)
for _, n in ipairs(notices) do print(n) end

print("-- marks:")
for _, p in ipairs(panels) do p() end
local drawn = {}
art.text = function(x, y, s) if s == "JUNK" then drawn[#drawn+1] = x end end
for i, r in ipairs(rows) do decorators[#decorators]({item=r, x=i*100, y=0, width=36, height=36, window="inventory"}) end
local names = {}
for _, x in ipairs(drawn) do names[#names+1] = rows[(x - (x % 100)) / 100].name end
print("JUNK drawn on:", table.concat(names, ", "))
print("show after upgrade from old 'off':", tostring(store.settings.show))

print("-- keep books ticked:")
local old = ui.checkbox
ui.checkbox = function(d) return d.text == "Keep books" end
injects[1].draw({id="inventory"}, 0, 0, 300, 22)
ui.checkbox = old
NOW = NOW + 1000; for _, p in ipairs(panels) do p() end
drawn = {}
for i, r in ipairs(rows) do decorators[#decorators]({item=r, x=i*100, y=0, width=36, height=36, window="inventory"}) end
names = {}
for _, x in ipairs(drawn) do names[#names+1] = rows[(x - (x % 100)) / 100].name end
print("JUNK drawn on:", table.concat(names, ", "))

print("-- pressing Mark all on the bag bar:")
apis.junk_seller = {marked=function() return false end, mark=function() return true end}
notices = {}
local oldb = ui.button
ui.button = function(d) return d.text == "Mark all" end
local ok, err = pcall(injects[1].draw, {id="inventory"}, 0, 0, 300, 22)
ui.button = oldb
print(ok and "ok" or ("ERROR " .. tostring(err)))
for _, n in ipairs(notices) do if n:match("Marked") then print(n) end end
