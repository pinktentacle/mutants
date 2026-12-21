-- the controllers, all optional, found when they are plugged in: a grid of any
-- size, an arc, a Midi Fighter Twister, a 16n, and any other MIDI device as a
-- keyboard. What they show and do is the script's own: see the app table in
-- mutants.lua.

local Splash = include("lib/splash")

local C = {}

local app, F, View
local floor = math.floor
local clamp = util.clamp
local function blink(rate) return floor(util.time() * rate) % 2 == 0 end

-- The song of one of the eight in 64 parts: nothing where it is silent, and the
-- higher it sings the nearer to 1.
local lives = {}
local function life_of(s)
  local song = app.song(s)
  local l = lives[s]
  if l and l.song == song then return l end
  l = { song = song }
  for i = 1, 64 do l[i] = 0 end
  for k = 1, 32 do
    local e = song[k]
    if e then
      for i = 2 * k - 1, 2 * (k + e.n) - 3 do l[(i - 1) % 64 + 1] = 0.6 + 0.3 * e.x end
      l[2 * k - 1] = 1
    end
  end
  lives[s] = l
  return l
end

---------------------------------------------------------------------------
-- the grid. What a key is: a kind, and the creature it is for.
--   sing   it sings on, or not
--   keep   a parent to be; two held together breed
--   rate   one of six rates
--   life   an eighth of its life: go there on the beat; two held: loop
--   tree   one of the last eight generations (256 only)
--   body   the chosen one itself, alive: press it to breed (256 only)

local g
local shown = {}              -- [y * 100 + x] the level it has
local shown_on                -- and on which grid
local down = {}               -- [kind .. slot] { the numbers held, the first one first }

local RATES = { 3, 4, 5, 6, 8, 9 }       -- 1/2 2/3 3/4 1 3/2 2, of F.RATES

local LAYOUT = {}
do
  local function cell(l, kind, x, y, s, n, on) l[#l + 1] = { kind = kind, x = x, y = y, s = s, n = n, on = on } end
  local function rows(l, narrow)
    for s = 1, 8 do
      cell(l, "sing", 1, s, s)
      cell(l, "keep", 2, s, s)
      for i, r in ipairs(RATES) do cell(l, "rate", 2 + i, s, s, r, narrow and "up") end
      -- a narrow grid has its life under the same keys, while K1 is held
      for m = 1, 8 do cell(l, "life", narrow and m or 8 + m, s, s, m, narrow and "k1") end
    end
    return l
  end
  LAYOUT[64] = rows({}, true)
  LAYOUT[128] = rows({})
  LAYOUT[256] = rows({})
  for y = 1, 8 do
    for x = 1, 8 do
      cell(LAYOUT[256], "tree", x, 8 + y, x, y - 8)
      cell(LAYOUT[256], "body", 8 + x, 8 + y, x, y)
    end
  end
end

local function size()
  local cols, rows = g.cols or 0, g.rows or 0
  return cols < 16 and 64 or rows < 16 and 128 or 256
end

-- on the small grid, with K1 held, all eight columns are the life
local function is_on(c)
  if size() ~= 64 then return true end
  return (c.kind == "life") == app.k1()
end

-- the rate key nearest to a rate, and whether it is that rate
local function near_rate(i)
  local best, gap = 1, 100
  for _, r in ipairs(RATES) do
    local d = math.abs(math.log(F.ratio(r) / F.ratio(i)))
    if d < gap then best, gap = r, d end
  end
  return best, gap < 1e-6
end

local now, line                           -- the time of this frame; the ancestors of the one walked on
local here = {}                           -- [slot] its moment, 1 to 8

-- the generation of a tree's key: the last row is the last one, unless the
-- walker is further up
local function tree_gen(c)
  local last = math.min(#F.gens, (app.walker()) + 7)
  return math.max(last, math.min(8, #F.gens)) + c.n
end

local function tree_level(c)
  local gen, slot = app.walker()
  local n = tree_gen(c)
  if n < 1 then return 0 end
  if n == gen and c.s == slot and app.page() == 2 then return blink(4) and 15 or 9 end
  local id = F.slots(n)[c.s]
  if line[id] and n <= gen then return 10 end
  return n == F.now and 4 or 1
end

-- the chosen one, four columns each side of its middle
local function body_level(c)
  local s = app.chosen()
  local e = app.egg(s)
  if e and not e.open then
    local dx, dy = c.s - 4.5, c.n - 4.5
    local d = dx * dx / 7 + dy * dy / 14
    return d < 1 and (4 + floor(math.random() * 5)) or 0
  end
  local creature = app.stage(s)
  local body, k = View.body(creature), View.look(s)
  local col = c.s <= 4 and 5 - c.s or c.s - 4
  local lift = (k.hop or 0) > 0.5 and 1 or 0
  local r = c.n + lift
  local v = r <= 8 and body.tone[r][col] or 0
  if r == body.eye and col == 2 then return util.time() > k.blink and 5 or 15 end
  if v == 0 then return 0 end
  local glow = app.heard(s) and k.glow[r] and (k.glow[r] - 0.5) * 8 or -2
  return clamp(floor(1 + v * 2.4 + glow), 1, 11)
end

local function level(c)
  local s = c.s
  local kind = c.kind
  if kind == "tree" then return tree_level(c) end
  if kind == "body" then return body_level(c) end
  local e = app.egg(s)
  if e then
    -- the egg trembles; when it opens, the row lights from the left and fades
    if not e.open then return now > e.t0 and floor(math.random() * 4) + (e.c and 2 or 0) or 1 end
    local a = now - e.open
    local front = a * 40
    if c.x > front then return 1 end
    local f = 15 - floor((front - c.x) * 0.8)
    if f > 5 then return f end
  end
  local chosen = s == app.chosen()
  if kind == "sing" then
    if app.sings(s) then return chosen and app.heard(s) and 15 or 10 end
    -- heard only because it is the one chosen
    return app.heard(s) and (blink(2) and 8 or 5) or 1
  elseif kind == "keep" then
    if app.kept(s) then return clock.get_beats() % 1 < 0.25 and 15 or 11 end
    return 1
  elseif kind == "rate" then
    local r, exact = near_rate(app.stage(s).rate)
    if r == c.n then return exact and (chosen and 14 or 9) or 5 end
    return c.n == F.ONE and 2 or (chosen and 1 or 0)
  else
    local first, n = app.loop_of(s)
    local h = life_of(s)
    local hum = 0
    for i = c.n * 8 - 7, c.n * 8 do hum = hum + h[i] / 8 end
    local heard = app.heard(s)
    local w = app.pending(s)
    if w and c.n == w[1] and blink(8) then return 13 end
    if c.n == here[s] then return heard and 15 or 7 end
    local inside = n == 8 or (c.n >= first and c.n < first + n)
    if n < 8 and inside then return 7 end
    return inside and floor(1 + hum * (heard and 3 or 1) + 0.3) or 0
  end
end

local function grid_redraw()
  if not g.device then return end
  local n = size()
  local on = tostring(g.device) .. (g.cols or 0) .. "x" .. (g.rows or 0)
  if on ~= shown_on then
    shown, shown_on, down = {}, on, {}
    g:all(0)
  end
  local t = app.opening()
  now = util.time()
  if not t then
    for s = 1, 8 do here[s] = floor(app.t_of(s) / app.MOMENT) % 8 + 1 end
    if n == 256 then
      local gen, slot = app.walker()
      line = F.line(gen, slot)
      -- the screen draws its life, but for the tree's page
      local s = app.chosen()
      if app.page() == 2 then View.live(View.look(s), app.stage(s), app.t_of(s), app.heard(s), app.note(s)) end
    end
  end
  local changed = false
  for _, c in ipairs(LAYOUT[n]) do
    if t or is_on(c) then
      local v = t and Splash.light(c.x, c.y, g.cols, g.rows, t) or level(c)
      local at = c.y * 100 + c.x
      if shown[at] ~= v then
        shown[at] = v
        g:led(c.x, c.y, floor(v))
        changed = true
      end
    end
  end
  if changed then g:refresh() end
end

local function press(c)
  local s, kind = c.s, c.kind
  local id = kind .. (kind == "life" and s or "")
  local held = down[id] or {}
  down[id] = held
  if kind == "sing" then
    if s == app.chosen() then app.toggle_voice(s) else params:set("sing_" .. s, app.sings(s) and 1 or 2) end
  elseif kind == "keep" then
    if held[1] and held[1] ~= s then
      app.keep_two(held[1], s)
      app.breed()
      down[id] = {}
      return
    end
    app.toggle_kept(s)
    app.choose(s)
    held[#held + 1] = s
  elseif kind == "rate" then
    app.choose(s)
    params:set("rate_" .. s, c.n)
    app.show_rate(s)
  elseif kind == "life" then
    held[#held + 1] = c.n
    if #held == 1 then app.jump(s, c.n)
    else app.jump(s, math.min(held[1], c.n), math.abs(held[1] - c.n) + 1) end
    app.show_loop(s)
  elseif kind == "tree" then
    local gen, slot = app.walker()
    local n = tree_gen(c)
    if n < 1 then return end
    if n == gen and s == slot and app.page() == 2 then app.bring_back(F.at(s, n))
    else app.point(n, s) end
  else app.breed() end
end

local function grid_key(x, y, z)
  if z == 1 and app.skip_splash() then return end
  if z == 0 then
    -- let go: whatever it was for
    for _, c in ipairs(LAYOUT[size()]) do
      if c.x == x and c.y == y then
        local held = down[c.kind .. (c.kind == "life" and c.s or "")]
        local what = c.kind == "keep" and c.s or c.n
        for k = #(held or {}), 1, -1 do if held[k] == what then table.remove(held, k) end end
      end
    end
    return
  end
  for _, c in ipairs(LAYOUT[size()]) do
    if c.x == x and c.y == y and is_on(c) then press(c) return end
  end
end

---------------------------------------------------------------------------
-- the arc. Four rings: the level of the chosen one, its rate, its life, the
-- radiation; two rings: its life, its rate.

local ring
local rings_shown = {}                    -- [ring * 100 + led] the level it has
local turned = {}                         -- [ring] what is not yet a whole unit
local RINGS = { [2] = { "life", "rate" }, [4] = { "level", "rate", "life", "radiation" } }
local SPEED = { 0.5, 1, 2 }

local function rings()
  return RINGS[ring.device and tostring(ring.device.name):match("arc 2") and 2 or 4]
end

local function ring_delta(r, d)
  if app.skip_splash() then return end
  local what, s = rings()[r], app.chosen()
  if not what then return end
  -- a turn is the whole life: the light is under the hand
  if what == "life" then app.scrub(s, d * 128) return end
  d = d * SPEED[params:get("arc_speed")]
  if what == "rate" then
    turned[r] = (turned[r] or 0) + d / 80
    local k = turned[r] >= 0 and floor(turned[r]) or math.ceil(turned[r])
    turned[r] = turned[r] - k
    if k ~= 0 then
      params:delta("rate_" .. s, k)
      app.show_rate(s)
    end
  elseif what == "level" then
    params:delta("level_" .. s, d / 7.68)
    app.show_level(s)
  else
    params:delta("radiation", d / 7.68)
    app.show("radiation")
  end
end

local wave, flies = {}, {}
local DRAW = {}

-- as wide as it is loud, and made of its wave as it goes: 48 lights, from the
-- bottom left
function DRAW.level(put, s)
  local x = params:get("level_" .. s) / 100
  local heard = app.heard(s)
  F.fill(app.stage(s))(wave, floor(app.t_of(s)), 48, 4)
  for k = 0, 47 do
    local v = 1
    if k < x * 48 then v = heard and 2 + floor(wave[k + 1] / 255 * 12) or 4 end
    put((k - 24) % 64 + 1, v)
  end
  for k = 48, 63 do put((k - 24) % 64 + 1, 0) end
end

-- a rate p/q: p marks and q marks round the ring, and a light that turns once
-- in q beats, so it passes the q on the clock's beats, the p on the creature's
function DRAW.rate(put, s)
  local p, q = F.parts(app.stage(s).rate)
  for k = 1, 64 do wave[k] = 0 end
  for i = 0, q - 1 do local at = floor(i * 64 / q + 0.5) wave[at + 1] = 5 wave[(at + 1) % 64 + 1] = 2 wave[(at - 1) % 64 + 1] = 2 end
  for i = 0, p - 1 do wave[floor(i * 64 / p + 0.5) + 1] = 12 end
  local at = floor(clock.get_beats() / q % 1 * 64)
  for k = 1, 64 do
    local d = (at - (k - 1)) % 64
    put(k, d == 0 and 15 or d < 4 and math.max(wave[k], 8 - d * 2) or wave[k])
  end
end

-- its life, once round; what goes round in a loop is brighter
function DRAW.life(put, s)
  local h = life_of(s)
  local lo, len = app.loop(s)
  local at = floor(app.t_of(s) / 2048)
  local heard = app.heard(s)
  for k = 0, 63 do
    local inside = k * 2048 >= lo and k * 2048 < lo + len
    local v = inside and 1 + h[k + 1] ^ 1.5 * (heard and 8 or 3) or (k % 8 == 0 and 1 or 0)
    if len < 131072 and inside then v = v + 2 end
    local d = (at - k) % 64
    if d == 0 then v = heard and 15 or 8 elseif d == 1 or d == 2 then v = math.max(v, 11 - d * 3) end
    put(k + 1, floor(v))
  end
end

-- a heap that shines, and sparks that leave it, the more the stronger
function DRAW.radiation(put)
  local x = params:get("radiation") / 100
  for k = 0, 47 do
    put((k - 24) % 64 + 1, k < x * 48 and 3 + floor((math.random() ^ 2) * (3 + 9 * x)) or 1)
  end
  for k = 48, 63 do put((k - 24) % 64 + 1, 0) end
  if #flies < x * 6 and math.random() < x then flies[#flies + 1] = { x * 48, 0.5 + math.random() * 1.5, 13 } end
  for i = #flies, 1, -1 do
    local f = flies[i]
    f[1], f[3] = f[1] + f[2], f[3] - 1
    if f[3] < 2 then table.remove(flies, i)
    else put((floor(f[1]) - 24) % 64 + 1, f[3]) end
  end
end

local frame = {}
local function rings_redraw()
  if not ring.device then return end
  local changed = false
  local t = app.opening()
  for r, what in ipairs(rings()) do
    for x = 1, 64 do frame[x] = 0 end
    if t then
      -- a crack that goes round the shell
      for x = 1, 64 do
        local a = t * 32 - r * 6 - x
        frame[x] = a > 0 and clamp(floor(13 - a * 0.25), 3, 15) or 0
      end
      if t > Splash.DUR - 0.3 then for x = 1, 64 do frame[x] = floor(frame[x] * (Splash.DUR - t) / 0.3) end end
    else DRAW[what](function(x, v) frame[x] = v end, app.chosen()) end
    for x = 1, 64 do
      local at = r * 100 + x
      if rings_shown[at] ~= frame[x] then
        rings_shown[at] = frame[x]
        ring:led(r, x, floor(clamp(frame[x], 0, 15)))
        changed = true
      end
    end
  end
  if changed then ring:refresh() end
end

---------------------------------------------------------------------------
-- A share (0 to 1) of a parameter's range, and back.

local function share(id)
  local p = params:lookup_param(id)
  if p.t == params.tCONTROL then return params:get_raw(id) end
  if p.t == params.tOPTION then return (params:get(id) - 1) / (p.count - 1) end
  local a, b = p.min, p.max
  if id == "clock_tempo" then a, b = 30, 120 end
  return clamp((params:get(id) - a) / (b - a), 0, 1)
end

local function set_share(id, x)
  local p = params:lookup_param(id)
  if p.t == params.tCONTROL then params:set_raw(id, x)
  elseif p.t == params.tOPTION then params:set(id, 1 + floor(x * (p.count - 1) + 0.5))
  else
    local a, b = p.min, p.max
    if id == "clock_tempo" then a, b = 30, 120 end
    params:set(id, floor(a + x * (b - a) + 0.5))
  end
  local s = tonumber(id:match("^%a+_(%d)$"))
  if not s then app.show(id)
  elseif id:match("^rate") then app.show_rate(s)
  else app.show_level(s) end
end

-- the 16 faders: levels, then rates. One acts once it reaches the value it
-- moves (the parameter "faders"), so nothing jumps.
local faders = {}
local function fader_move(n, v)
  if app.skip_splash() then return end
  local id = (n <= 8 and "level_" or "rate_") .. (n - 1) % 8 + 1
  local f = faders[n] or {}
  faders[n] = f
  local at = share(id) * 127
  if f.set and math.abs(at - f.set) > 0.1 then f.on = false end
  if params:get("faders") == 2 then f.on = true end
  if not f.on and (math.abs(v - at) <= 2 or (f.last and (f.last - at) * (v - at) <= 0)) then f.on = true end
  f.last = v
  if f.on then
    set_share(id, v / 127)
    f.set = share(id) * 127
  else
    app.say(app.stage((n - 1) % 8 + 1).name, v < at and "fader too low" or "fader too high")
  end
end

-- the knobs: levels and rates (a press: sings on; kept), then in the second bank
-- what is for all of them; its last four are keys
local BANK = {
  "radiation", "calm", "tone", "warm", "space", "shimmer", "echo", "amp",
  "climate", "clock_tempo", "p_choose", "p_from", "p_long", { "keep" }, { "breed" }, { "back" },
}
local ON, HERE = 64, 25                   -- the colours of what is on, and of the one chosen
local knobs
local sent, colours = {}, {}

local function knob_id(cc)
  if cc < 8 then return "level_" .. cc + 1 elseif cc < 16 then return "rate_" .. cc - 7
  elseif cc < 32 then return BANK[cc - 15] end
end

local function knob_state(cc)
  local id = knob_id(cc)
  if not id then return 0, 0 end
  if cc >= 16 then
    if type(id) == "table" then
      local on = id[1] == "keep" and app.kept(app.chosen()) or id[1] == "breed" and app.breeding()
      return on and 1 or 0, on and ON or 0
    end
    if id == "p_from" then return (app.loop_of(app.chosen()) - 1) / 7, 0 end
    if id == "p_long" then local _, n = app.loop_of(app.chosen()) return (n - 1) / 7, n < 8 and ON or 0 end
    return share(id), 0
  end
  local s = cc % 8 + 1
  local on
  if cc < 8 then on = app.heard(s) else on = app.kept(s) end
  return share(id), on and (s == app.chosen() and cc < 8 and HERE or ON) or 0
end

local function knob_turn(cc, v)
  if app.skip_splash() then return end
  local id = knob_id(cc)
  if not id or type(id) == "table" then sent[cc] = nil return end   -- nothing to turn: its ring is put back
  set_share(id, v / 127)
  if id == "p_choose" then app.say(app.stage(app.chosen()).name) elseif id == "p_from" or id == "p_long" then app.show_loop(app.chosen()) end
  -- the ring is where the hand put it: sent again only if the value moves
  sent[cc] = knob_state(cc)
end

local function knob_press(cc)
  if app.skip_splash() then return end
  local id, s = knob_id(cc), cc % 8 + 1
  if cc < 8 then
    if s == app.chosen() then app.toggle_voice(s) else params:set("sing_" .. s, app.sings(s) and 1 or 2) end
  elseif cc < 16 then
    app.toggle_kept(s)
    app.choose(s)
  elseif type(id) == "table" then
    if id[1] == "keep" then app.toggle_kept(app.chosen()) elseif id[1] == "breed" then app.breed() else app.back() end
  elseif id then app.show(id) end
end

local function knobs_redraw()
  if not knobs then return end
  for cc = 0, 63 do
    local x, c = knob_state(cc)
    if sent[cc] ~= x then
      knobs:cc(cc, floor(x * 127 + 0.5), 1)
      sent[cc] = x
    end
    if colours[cc] ~= c then
      knobs:cc(cc, c, 2)
      colours[cc] = c
    end
  end
end

---------------------------------------------------------------------------

local function attach(dev)
  local name = dev and dev.name or ""
  if name:match("^Midi Fighter Twister") then
    knobs, sent, colours = dev, {}, {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type ~= "cc" or m.cc > 63 then return end
      -- turned on channel 1, pressed on channel 2
      if m.ch == 1 then knob_turn(m.cc, m.val)
      elseif m.ch == 2 and m.val > 0 then knob_press(m.cc) end
    end
  elseif name:match("^16n") then
    faders = {}
    dev.event = function(data)
      local m = midi.to_msg(data)
      if m.type == "cc" and m.cc >= 32 and m.cc <= 47 then fader_move(m.cc - 31, m.val) end
    end
  elseif dev then
    dev.event = app.midi_event
  end
end

function C.add_params()
  params:add_group("devices", "controllers", 2)
  params:add_option("arc_speed", "arc", { "slow", "normal", "fast" }, 2)
  params:add_option("faders", "faders", { "pick up", "jump" }, 1)
end

function C.start(a)
  app, F, View = a, a.F, a.View
  g = grid.connect()
  g.key = grid_key
  grid.add = function() shown_on = nil end
  ring = arc.connect()
  ring.delta = ring_delta
  arc.add = function() rings_shown = {} end
  for _, dev in pairs(midi.devices) do attach(dev) end
  midi.add = attach
  midi.remove = function(dev) if dev == knobs then knobs = nil end end
end

function C.redraw()
  if not app then return end
  grid_redraw()
  rings_redraw()
  if not app.opening() then knobs_redraw() end
end

return C
