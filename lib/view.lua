-- the screen: the brood on its two ledges, the family tree, one creature walking
-- along its own song, and the sky, where every note is a star.

local B = include("lib/body")

local V = {}

local app, F, G
local put = B.put
local floor = math.floor
local clamp = util.clamp

-- small pictures, a string a row
local HEART = { ".#.#.", "#####", "#####", ".###.", "..#.." }
local NOTE = { "..#.", "..##", "..#.", "###.", "###." }
local ZED = { "###", ".#.", "###" }

local function glyph(g, x, y, l)
  for r = 1, #g do
    local row = g[r]
    for k = 1, #row do if row:byte(k) == 35 then put(l, x + k - 1, y + r - 1, 1, 1) end end
  end
end

---------------------------------------------------------------- creatures

-- what is worked out once for a creature: its body, and the picture of its bits
function V.prepare(c)
  if not c.body then c.body = B.make(F.fill(c)) end
  return c.body
end

local GHOST_LOOK = 9        -- the look of the one the tree's walker is on
local looks = {}           -- [slot] { glow, level, hop, blink, gaze }
local function look(s)
  local k = looks[s]
  if not k then
    k = { glow = {}, level = 0, hop = 0, blink = util.time() + math.random() * 3, gaze = 0, gaze_at = 0 }
    looks[s] = k
  end
  return k
end

-- what it is like at this instant, from its formula there and the note it sings
local function live(k, c, t, heard, note)
  local now = util.time()
  if heard then
    B.glow(F.fill(c), t, k)
    -- it hops when it begins a note, and is brighter while it holds it
    local age = note and now - note.from or 100
    k.hop = note and note.v * clamp(1.15 - age * 3.2, 0, 1) or 0
    local lit = note and now < note.to and 1 or 0.55
    for r = 1, 8 do k.glow[r] = 0.5 + (k.glow[r] - 0.5) * lit + (lit == 1 and 0.12 or -0.1) end
  else k.level, k.hop = 0, 0 end
  if now > k.blink + 0.13 then k.blink = now + 1.2 + math.random() * 3.5 end
  if now > k.gaze_at then
    k.gaze, k.gaze_at = math.random(-1, 1), now + 0.8 + math.random() * 2.5
  end
end

local eyes = {}

-- A creature: cx its middle, foot the line it stands on, s pixels a cell.
-- light: 3 in front, 2 awake, 1 asleep, 0 a shadow. step: 0 or 1, which foot.
local function creature(body, k, cx, foot, s, light, step)
  local x0, y0 = floor(cx - 5 * s), foot - body.foot * s
  local up = k and floor(k.hop * s * 0.9 + 0.5) or 0
  y0 = y0 - up
  local base, gain = ({ [0] = 0.4, 1.2, 2.2, 3.4 })[light], ({ [0] = 0.6, 0.9, 1.9, 2.7 })[light]
  local glow = k and light >= 2 and k.glow
  for r = 1, 8 do
    local row = body.tone[r]
    local g = glow and glow[r] and (glow[r] - 0.5) * (light == 3 and 4 or 3) or 0
    local y = y0 + (r - 1) * s
    -- on one foot, then on the other
    local out = (r == body.foot and step == 1 and light >= 2) and math.max(1, s // 2) or 0
    local a = 1
    while a <= 5 do
      local v = row[a]
      if v > 0 then
        local b = a
        while b < 5 and row[b + 1] == v do b = b + 1 end
        local l = math.max(1, base + gain * v + g)
        local w = (b - a + 1) * s
        if a == 1 then put(l, x0 + (5 - b) * s - (out > 0 and b == 5 and 0 or 0), y, 2 * w, s)
        else
          put(l, x0 + (5 - b) * s - out, y, w, s)
          put(l, x0 + (4 + a) * s + out, y, w, s)
        end
        a = b + 1
      else a = a + 1 end
    end
  end
  -- its eyes: white, the pupil where it looks; a line when it sleeps or blinks
  local ey = y0 + (body.eye - 1) * s
  local shut = light <= 1 or (k and util.time() > k.blink)
  local e = #eyes
  eyes[e + 1] = { x0 + 3 * s, x0 + 6 * s, ey, s, shut, k and k.gaze or 0, light }
end

local function paint_eyes()
  for _, e in ipairs(eyes) do
    local s, light = e[4], e[7]
    for i = 1, 2 do
      local x, y = e[i], e[3]
      if e[5] then
        put(0, x, y, s, s)
        put(light == 1 and 4 or 9, x, y + s - 1, s, 1)
      elseif s == 1 then put(light >= 2 and 15 or 7, x, y, 1, 1)
      else
        put(15, x, y, s, s)
        local p = s == 2 and 1 or 2
        -- (painted after the white: level 0 is put on top below)
        e.dark = true
        e[7 + i] = { clamp(x + floor((s - p) / 2 + e[6] * (s - p) / 2 + 0.5), x, x + s - p), y + s - p - (s > 2 and 0 or 0), p }
      end
    end
  end
  B.paint()
  for _, e in ipairs(eyes) do
    if e.dark then for i = 8, 9 do local p = e[i] put(0, p[1], p[2], p[3], p[3]) end end
  end
  B.paint()
  eyes = {}
end

-- an egg, 12 by 15 at 2 pixels a cell: half-widths of its rows
local EGG = { 2, 3, 4, 4, 5, 5, 6, 6, 6, 6, 6, 5, 5, 4, 3 }
local CRACK = { 0, 1, 0, -1, 0, 1, 1, 0, -1, 0, 1, 0 }

-- a: how far it is cracked (0 to 1); open: seconds since it opened, or nil
local function egg(cx, foot, big, a, open, spots)
  local k = big and 1.4 or 1
  local n = #EGG
  local h = floor(n * k + 0.5)
  local fade = open and clamp(1 - open / 0.4, 0, 1) or 1
  if fade <= 0 then return end
  local shake = (not open and a > 0) and floor(math.sin(util.time() * 40) * 1.2 + 0.5) or 0
  local crack = floor(h * 0.45)
  for y = 0, h - 1 do
    local w = floor(EGG[clamp(floor(y / k) + 1, 1, n)] * k + 0.5)
    local dx, dy = shake, 0
    local top = y < crack
    if open and top then dx, dy = dx + floor(open * 30), -floor(open * 46 - open * open * 60) end
    if open and not top then w = floor(w * (0.4 + 0.6 * fade)) end
    local l = (6 + 6 * (1 - math.abs(y / h - 0.35))) * fade
    put(l, cx - w + dx, foot - h + y + dy, 2 * w, 1)
    if y % 3 == 1 and w > 3 then put(l + 2, cx - w + 2 + dx, foot - h + y + dy, 1, 1) end
  end
  if spots and not open then
    for r = 2, 7 do
      for c = 1, 3 do
        if spots.tone[r][c] == 3 then put(13, cx + shake + (c - 2) * 3 + (r % 2), foot - h + 2 + floor(r * 1.6 * k), 2, 1) end
      end
    end
  end
  if a > 0 and not open then
    local w = floor(6 * k)
    for x = -w, w - 1 do
      if (x + w) / (2 * w) < a then
        put(15, cx + x + shake, foot - h + crack + CRACK[(x + w) % #CRACK + 1], 1, 1)
      end
    end
  end
end

------------------------------------------------------------------- words

local function text(x, y, l, s, right)
  screen.level(l)
  screen.move(x, y)
  if right then screen.text_right(s) else screen.text(s) end
end

local function foot_line(left, right, voice)
  local w = app.told()
  if w then
    text(1, 62, 15, w[1])
    text(127, 62, 15, w[2], true)
    return
  end
  text(1, 62, 15, left)
  if voice then text(5 + screen.text_extents(left), 62, 5, voice) end
  text(127, 62, 5, right, true)
end

------------------------------------------------------------------- brood

-- rays: the more radiation, the more of them
local rays = {}
local function draw_rays(amount)
  local n = floor(amount * amount * 34 + amount * 6 + 0.5)
  while #rays < n do rays[#rays + 1] = { x = math.random() * 140, y = math.random() * 54, v = 0.6 + math.random() * 1.6 } end
  while #rays > n do table.remove(rays) end
  for _, r in ipairs(rays) do
    r.y = r.y + r.v
    r.x = r.x - r.v * 0.35
    if r.y > 54 then r.y, r.x = -4, math.random() * 140 end
    local y = floor(r.y)
    if y > 0 then put((r.v > 1.5 and 2 or 1) + amount * amount * 2.5, floor(r.x), y, 1, r.v > 1.5 and 3 or 2) end
  end
end

local GROUND = { 27, 54 }

local function draw_brood()
  local chosen = app.chosen()
  draw_rays(params:get("radiation") / 100)
  -- the two ledges
  for row = 1, 2 do
    for x = 0, 127, 2 do put(1, x + row % 2, GROUND[row], 1, 1) end
  end
  for s = 1, 8 do
    local col, row = (s - 1) % 4, (s - 1) // 4 + 1
    local cx, foot = col * 32 + 16, GROUND[row]
    local front = s == chosen
    local e = app.egg(s)
    local now = util.time()
    local c = app.stage(s)
    if e and not e.open then
      if now > e.t0 then egg(cx, foot, front, e.c and 1 or clamp((now - e.t0) / 0.8, 0, 0.6), nil, e.c and e.c.body) end
    else
      local body, k = V.prepare(c), look(s)
      local heard = app.heard(s)
      local t = app.t_of(s)
      live(k, c, t, heard, app.note(s))
      if e then k.hop = math.max(k.hop, 1 - (now - e.open) * 3) end
      creature(body, k, cx, foot, front and 3 or 2, front and (heard and 3 or 1) or (heard and 2 or 1), floor(t) >> 12 & 1)
      local y = foot - (front and 24 or 19)
      if app.kept(s) then
        local beat = clock.get_beats() % 1 < 0.25
        glyph(HEART, cx - 15, y + (beat and 0 or 1), beat and 15 or 11)
      end
      if app.sings(s) then
        if not front or math.floor(now * 3) % 4 > 0 then glyph(NOTE, cx + 10, y - 2 + (floor(t) >> 13 & 1), front and 13 or 6) end
      elseif not heard then
        local z = floor(now * 1.5 + s) % 3
        if z > 0 then glyph(ZED, cx + 9 + z, y + 5 - z * 2, 3) end
      end
      if e then egg(cx, foot, front, 1, now - e.open) end
    end
  end
  paint_eyes()
  local c = app.stage(chosen)
  local right, voice = "gen " .. F.number(), app.S.voice(c.voice).name
  if not app.learned() and math.floor(util.time() / 2.5) % 2 == 0 then right, voice = "K2 keep   K3 breed", nil end
  if app.egg(chosen) and not app.egg(chosen).open then foot_line("...", right)
  else foot_line(c.name, right, voice) end
end

-------------------------------------------------------------------- tree

local scroll = nil
local PITCH = 19

local function draw_tree()
  local gen, slot = app.walker()
  scroll = scroll and scroll + (gen - scroll) * 0.35 or gen
  if math.abs(scroll - gen) < 0.02 then scroll = gen end
  local me = F.at(slot, gen)
  -- those it comes from are lit
  local line = F.line(gen, slot)
  local function y_of(n) return floor(30 + (n - scroll) * PITCH + 0.5) end
  local function x_of(s) return (s - 1) * 16 + 8 end
  for n = math.max(1, gen - 3), math.min(#F.gens, gen + 2) do
    local y = y_of(n)
    local slots = F.slots(n)
    -- up to the generation before: a line straight up for one that lived on, a
    -- rail under the parents for their children
    if n > 1 then
      local up = F.slots(n - 1)
      local pa, pb
      for s = 1, 8 do
        if up[s] == F.gens[n].pa then pa = s end
        if up[s] == F.gens[n].pb then pb = s end
      end
      local rail = y - 8
      local lit_from, lit_to
      for s = 1, 8 do
        local c = F.all[slots[s]]
        local x = x_of(s)
        if up[s] == slots[s] then
          put(line[c.id] and n <= gen and 9 or 2, x, y - PITCH + 5, 1, PITCH - 9)
        elseif pa and c.pa == F.gens[n].pa then
          local l = line[c.id] and n <= gen
          put(l and 9 or 2, x, rail, 1, 4)
          for _, p in ipairs({ pa, pb or pa }) do
            local a, b = math.min(x, x_of(p)), math.max(x, x_of(p))
            put(l and 9 or 2, a, rail, b - a + 1, 1)
            if l then put(9, x_of(p), y - PITCH + 5, 1, PITCH - 12) end
          end
        else
          -- it was brought back from further up
          put(line[c.id] and n <= gen and 9 or 2, x, y - 7, 1, 1)
          put(line[c.id] and n <= gen and 9 or 2, x, y - 5, 1, 1)
        end
      end
      if pa then put(2, x_of(pa), y - PITCH + 5, 1, PITCH - 12) end
      if pb then put(2, x_of(pb), y - PITCH + 5, 1, PITCH - 12) end
    end
    if y > -6 and y < 62 then
      for s = 1, 8 do
        local c = F.all[slots[s]]
        local x = x_of(s)
        local here = n == gen and s == slot
        if here then
          put(0, x - 7, y - 6, 15, 12)
          local k = look(GHOST_LOOK)
          local t = app.ghost() and app.ghost_t() or app.t_of(app.chosen())
          live(k, c, t, true, app.note(app.ghost() and 9 or app.chosen()))
          local h = k.hop
          k.hop = h * 2
          creature(V.prepare(c), k, x, y + 4, 1, 3, floor(t) >> 12 & 1)
          k.hop = h
          -- the corners of a frame
          local l = 12
          for _, p in ipairs({ { -8, -7, 1, 1 }, { 7, -7, -1, 1 }, { -8, 6, 1, -1 }, { 7, 6, -1, -1 } }) do
            put(l, p[3] > 0 and x + p[1] or x + p[1] - 2, y + p[2], 3, 1)
            put(l, x + p[1], p[4] > 0 and y + p[2] or y + p[2] - 2, 1, 3)
          end
        else
          creature(V.prepare(c), nil, x, y + 4, 1, line[c.id] and n <= gen and 2 or (n == F.now and 1 or 0), 0)
        end
      end
    end
  end
  paint_eyes()
  -- the words stand on black
  screen.level(0)
  screen.rect(0, 54, 128, 10)
  screen.fill()
  local on = false
  for s = 1, 8 do if app.stage(s) == me then on = true end end
  foot_line(me.name, (on and "" or "K2 revive  ") .. "gen " .. F.number(gen), app.S.voice(me.voice).name)
end

-------------------------------------------------------------------- body

-- the picture of its bits: a column a 1024 of t, so its life is the width of
-- the screen; down a column, 32 bytes of what is heard then, close together for
-- a high voice and further apart for a low one: about two turns of its wave
local PW, PH = 128, 32
local band = {}
local function picture(c)
  if c.bits then return c.bits end
  local fill, px = F.fill(c), {}
  local turn = 256 / 2 ^ math.max(-2, F.ear(c).middle)
  local step = turn > 180 and 8 or turn > 80 and 4 or turn > 40 and 2 or 1
  for x = 0, PW - 1 do
    fill(band, x * 1024, PH, step)
    for y = 0, PH - 1 do px[(PH - 1 - y) * PW + x + 1] = floor(band[y + 1]) >> 4 end
  end
  c.bits = px
  return px
end
V.picture = picture

local shown = {}           -- the picture as it was last made up, and for what
local function band_string(c, from, to)
  if shown.c == c.bits and c.bits and shown.from == from and shown.to == to then return shown.s end
  local px, o = picture(c), {}
  for i = 1, PW * PH do
    local x = (i - 1) % PW
    local v = px[i]
    v = (x >= from and x < to) and v * 6 // 15 or v // 6
    o[i] = v
  end
  local parts = {}
  for y = 0, PH - 1 do parts[y + 1] = string.char(table.unpack(o, y * PW + 1, (y + 1) * PW)) end
  shown = { c = c.bits, from = from, to = to, s = table.concat(parts) }
  return shown.s
end

-- the formula on one line or two, cut before an operator
local function lines_of(s)
  if screen.text_extents(s) <= 126 then return { { 1, #s } } end
  local best, gap = #s // 2, 1000
  for i = 2, #s do
    if s:sub(i, i):match("[&|^+*%-%%/><?]") and not s:sub(i - 1, i - 1):match("[<>]") then
      local d = math.abs(screen.text_extents(s:sub(1, i - 1)) - screen.text_extents(s:sub(i)))
      -- rather before what binds the least
      if s:sub(i, i):match("[%*/%%>]") then d = d + 30 end
      if d < gap then best, gap = i, d end
    end
  end
  return { { 1, best - 1 }, { best, #s } }
end

-- its song over it: a bar a note, as long as it is held and as high as it is
local function draw_song(s, top, now)
  local song, held = app.song(s), app.note(s)
  for k = 1, 32 do
    local e = song[k]
    if e then
      local y = top + PH - 5 - floor((clamp(e.x, -1.2, 1.2) + 1.2) / 2.4 * (PH - 8) + 0.5)
      local on = held and held.e == e and now < held.to
      for x = (k - 1) * 4, (k - 1 + e.n) * 4 - 2, 128 do
        local w = math.min(128 - x, e.n * 4 - 1)
        put(0, x - 1, y - 1, w + 2, 4)
        put(on and 15 or 8 + floor(e.v * 4), x, y, w, 2)
      end
    end
  end
  B.paint()
end

local FAMILY_NAME = { number = "number", letter = "note", operator = "operator" }
local NOTE_OF = { [40] = "Ab", [48] = "G", [54] = "A", [60] = "B", [64] = "C", [72] = "D", [80] = "E", [85] = "F", [96] = "G", [108] = "A", [112] = "Bb", [120] = "B" }

local function draw_body()
  local s = app.chosen()
  local c = app.stage(s)
  local heard = app.heard(s)
  local t = app.t_of(s)
  local a, l = app.loop(s)
  local top = 64 - PH
  screen.poke(0, top, PW, PH, band_string(c, a // 1024, (a + l) // 1024))
  draw_song(s, top, util.time())
  local x = floor(t) // 1024
  -- the moment played, and the eight one can go to; with K2 held, or while a
  -- jump waits for its beat, what goes round is underlined
  put(15, x, top, 1, PH)
  put(6, x - 1, top, 1, PH)
  for m = 0, 8 do put(5, math.min(127, m * 16), top - 1, 1, 1) end
  local w = app.pending(s)
  if app.k2() or w then
    local first, n = app.loop_of(s)
    if n == 8 then
      if w then put(12, (first - 1) * 16, top - 1, 16, 1) else put(12, 0, top - 1, 128, 1) end
    else put(15, (first - 1) * 16, top - 2, n * 16, 2) end
  end
  local str, genes = G.layout(F.tree(c))
  local rows = lines_of(str)
  local body, k = V.prepare(c), look(s)
  live(k, c, t, heard, app.note(s))
  local size = #rows == 1 and 3 or 2
  creature(body, k, clamp(x, 5 * size, 127 - 5 * size), top - 1, size, heard and 3 or 1, floor(t) >> 12 & 1)
  paint_eyes()
  local at = app.gene()
  local g = genes[at - #app.S.GENES]
  for i, r in ipairs(rows) do
    local y = 6 + (i - 1) * 8
    local line = str:sub(r[1], r[2])
    local w = screen.text_extents(line)
    local x0 = floor(64 - w / 2)
    if not g or g.b < r[1] or g.a > r[2] then text(x0, y, 6, line)
    else
      local p, q = line:sub(1, g.a - r[1]), line:sub(g.a - r[1] + 1, g.b - r[1] + 1)
      local x1 = x0 + screen.text_extents(p)
      local w1 = screen.text_extents(q)
      text(x0, y, 6, p)
      text(x1 + w1, y, 6, line:sub(g.b - r[1] + 2))
      screen.level(15)
      screen.rect(x1 - 1, y - 6, w1 + 1, 8)
      screen.fill()
      text(x1, y, 0, q)
    end
  end
  -- beside it, on the side where it is not: the value turned, or the gene
  local w = app.told()
  local one, two, l = c.name, g and FAMILY_NAME[g.kind] or "", 5
  if at <= #app.S.GENES then one, two, l = app.S.GENES[at], app.S.gene_text(c.voice, at), 15 end
  if g and g.kind == "letter" then two = "note " .. (NOTE_OF[g.node[2]:byte(g.i)] or "") end
  if w then one, two, l = w[1], w[2], 15 end
  local right = x < 64
  if w then
    -- it may be long enough to reach the creature
    for i, word in ipairs({ one, two }) do
      local n = screen.text_extents(word)
      if n > 0 then
        screen.level(0)
        screen.rect(right and 127 - n - 1 or 0, 6 + i * 8, n + 3, 8)
        screen.fill()
      end
    end
  end
  text(right and 127 or 1, 20, w and 15 or 10, one, right)
  text(right and 127 or 1, 28, l, two, right)
end

-------------------------------------------------------------------- sky

local SKY = { climate = "climate", chord_beats = "a chord lasts", root = "root", calm = "calm", space = "space", long = "long", shimmer = "shimmer", echo = "echo", tone = "tone", warm = "warmth" }
local stars, last_of = {}, {}
local faint = {}
for i = 1, 26 do faint[i] = { (i * 47 + i * i * 13) % 128, (i * 23 + i * i * 7) % 34, i % 3 == 0 and 2 or 1 } end

-- a full moon for the first chord of the round, and less and less of it after
local MOON = { 2, 3, 4, 4, 5, 5, 5, 4, 4, 3, 2 }
local function moon(n, of)
  local cx, cy = 117, 8
  local shade = of > 1 and (n - 1) / of * 11 or 0
  for y = 1, #MOON do
    local w = MOON[y]
    local a, b = cx - w + floor(shade * w / 5), cx + w
    put(1, cx - w, cy - 6 + y, 2 * w, 1)
    if b > a then put(11, a, cy - 6 + y, b - a, 1) end
  end
  if shade < 4 then put(8, cx - 2, cy - 2, 2, 2) put(8, cx + 1, cy + 2, 2, 1) end
end

local function draw_sky()
  local now = util.time()
  for i, f in ipairs(faint) do
    if (now * 0.7 + i * 1.7) % 9 > 0.4 then put(f[3], f[1], f[2], 1, 1) end
  end
  -- each new note is a star over who sings it, as high as it is
  for s = 1, 9 do
    local n = app.note(s)
    if n and n ~= last_of[s] then
      local slot = s == 9 and app.chosen() or s
      for i, m in ipairs(n.notes) do
        stars[#stars + 1] = { x = (slot - 1) * 16 + 2 + math.random(0, 10) + (i - 1) * 2, y = clamp(floor(37 - (m - 33) * 0.6), 1, 37), from = now, to = math.max(n.to, now + 1.2), v = n.v, with = i > 1 and stars[#stars] or nil }
      end
    end
    last_of[s] = n
  end
  for i = #stars, 1, -1 do
    local a = stars[i]
    local out = now - a.to
    if out > 2.5 then table.remove(stars, i)
    else
      local l = math.min(1, (now - a.from) * 4) * (out > 0 and 1 - out / 2.5 or 1) * (0.55 + 0.45 * a.v)
      local L = 1 + floor(l * 14)
      put(L, a.x, a.y, 1, 1)
      if l > 0.5 then for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do put(L // 2, a.x + d[1], a.y + d[2], 1, 1) end end
    end
  end
  local _, n, of = app.chord()
  moon(n, of)
  -- the eight, small, on their hill
  for x = 0, 127 do put(2, x, 48 - floor(3 * math.sin(math.pi * x / 127) + 0.5), 1, 1) end
  for s = 1, 8 do
    local c, k, heard = app.stage(s), look(s), app.heard(s)
    local x = (s - 1) * 16 + 8
    live(k, c, app.t_of(s), heard, app.note(s))
    local h = k.hop
    k.hop = h * 2
    creature(V.prepare(c), k, x, 47 - floor(3 * math.sin(math.pi * x / 127) + 0.5), 1, heard and (s == app.chosen() and 3 or 2) or 0, 0)
    k.hop = h
  end
  paint_eyes()
  -- ten small glasses, as full as they are, and the one chosen in words
  local at = app.sky()
  for i, id in ipairs(app.SKY_IDS) do
    local p = params:lookup_param(id)
    local x = p.t == params.tCONTROL and params:get_raw(id) or (params:get(id) - 1) / (p.count - 1)
    put(i == at and 15 or 3, (i - 1) * 13 + 1, 53, 9, 1)
    if x > 0.02 then put(i == at and 15 or 6, (i - 1) * 13 + 1, 51, math.max(1, floor(9 * x + 0.5)), 2) end
  end
  B.paint()
  local id = app.SKY_IDS[at]
  local w = params:string(id)
  if params:lookup_param(id).t == params.tCONTROL then
    local x = params:get(id)
    w = id == "tone" and floor(x + 0.5) .. " Hz" or id == "long" and string.format("%.1f s", x) or floor(x + 0.5) .. "%"
  elseif id == "chord_beats" then w = w .. " beats" end
  foot_line(SKY[id], "")
  if not app.told() then text(127, 62, 15, w, true) end
end

--------------------------------------------------------------------------

function V.start(a)
  app, F, G = a, a.F, a.G
end

function V.draw()
  screen.aa(0)
  screen.line_width(1)
  screen.font_face(1)
  screen.font_size(8)
  local p = app.page()
  if p == 1 then draw_brood() elseif p == 2 then draw_tree() elseif p == 3 then draw_body() else draw_sky() end
end

-- for the devices and the opening
V.body, V.creature, V.egg, V.paint, V.live, V.look = V.prepare, creature, egg, paint_eyes, live, look

return V
