-- the family: every creature since the founders, who its parents are, the
-- generations of eight, and how a child is made.
--
-- A creature is kept as text, so a family of a hundred generations is a small
-- file: its id, its name, its two parents, its rate, its voice, its formula.

local G = include("lib/genome")
local J = include("lib/judge")
local S = include("lib/song")

local F = {}

F.VERSION = 2
F.EIGHT = 8
local MOST = 99            -- generations kept; the founders always are

-- how fast a creature's t runs against the others': its pitch and its speed at
-- once, so an interval is also a polyrhythm
F.RATES = {
  { 1, 4 }, { 1, 3 }, { 1, 2 }, { 2, 3 }, { 3, 4 }, { 1, 1 }, { 4, 3 }, { 3, 2 }, { 2, 1 }, { 3, 1 },
}
F.ONE = 6
function F.ratio(i) local r = F.RATES[i] return r[1] / r[2] end
function F.parts(i) return F.RATES[i][1], F.RATES[i][2] end
function F.rate_text(i) local r = F.RATES[i] return r[2] == 1 and tostring(r[1]) or r[1] .. "/" .. r[2] end

-- The eight founders: name, formula, rate, voice (lib/song.lua). Those with a name
-- after them are known formulas, from V.-M. Heikkila (viznut), "Some deep analysis
-- of one-line music programs" (2011), which says who found each.
F.FOUNDERS = {
  { "bodo", 't*"@P`lpl`P"[t>>13&7]>>6&~t>>5', F.ONE, { 1, 4, 5, 0 } },           -- a tune that climbs and comes back
  { "pilu", 't*"@P`l`Pl`"[(t>>11^t>>14)&7]>>4&~t>>3', F.ONE, { 8, 4, 5, 0 } },    -- an arpeggio whose order turns
  { "dumu", "(~t&8191)*(~t&8191)>>13&~t>>5", F.ONE, { 4, 3, 6, 0 } },              -- a breath in each beat
  { "kiri", "(t>>11&3)*(t*t*t>>9&~t>>3&31)", 3, { 7, 3, 5, 0 } },                 -- one step in two
  { "lomo", '(t&127)+(t*"`l`P"[t>>15&3]>>6&127)', F.ONE, { 2, 4, 5, 0 } },        -- two voices, one that moves once a bar
  { "nonu", "t*(42&t>>10)", 3, { 6, 4, 5, 0 } },                                  -- the forty-two melody (found by several)
  { "sefi", "t*9&t>>4|t*5&t>>7|t*3&t/1024", 5, { 3, 4, 5, 0 } },                  -- stephth
  { "rola", "t*(51864>>(t>>9&14)&15)|t>>8", 3, { 5, 4, 4, 0 } },                  -- Rrrola
}

F.all = {}         -- [id] a creature
F.gens = {}        -- [n] { slots = { eight ids }, pa, pb }
F.now = 1          -- the generation on the stage
local last_id = 0

---------------------------------------------------------------- creatures

local function new(text, name, rate, voice, pa, pb)
  last_id = last_id + 1
  local c = { id = last_id, text = text, name = name, rate = rate, voice = { table.unpack(voice) }, pa = pa, pb = pb }
  F.all[c.id] = c
  return c
end

-- what is worked out from the text when it is needed, and forgotten with it:
-- the tree, the function that gives its bytes, what the judge hears
function F.tree(c)
  if not c.tree then c.tree = G.parse(c.text) or { "t" } end
  return c.tree
end
function F.fill(c)
  if not c.fill then c.fill = G.compile(F.tree(c)) or G.compile({ "t" }) end
  return c.fill
end
function F.ear(c, rest)
  if not c.ear then c.ear = J.listen(F.fill(c), rest) end
  return c.ear
end
-- the notes it sings, when all are as calm as that
function F.song(c, calm)
  if not c.song or c.calm ~= calm then c.song, c.calm = S.song(F.ear(c), c.voice, calm), calm end
  return c.song
end
-- all that makes its sound, in a word
function F.sound(c) return S.write(c.voice) .. c.text end

-- its genes were changed by hand
function F.rewrite(c)
  c.text = G.text(c.tree)
  c.fill, c.ear, c.song, c.body, c.bits = nil, nil, nil, nil, nil
end

function F.revoice(c, i, d)
  local x = util.clamp(c.voice[i] + d, S.RANGE[i][1], S.RANGE[i][2])
  if x == c.voice[i] then return false end
  c.voice[i], c.song = x, nil
  return true
end

function F.slots(n) return F.gens[n or F.now].slots end
function F.at(slot, n) return F.all[F.gens[n or F.now].slots[slot]] end

-- a creature and all it comes from: a set of their numbers
function F.line(gen, slot)
  local line = { [F.gens[gen].slots[slot]] = true }
  for n = gen, 1, -1 do
    for _, id in ipairs(F.gens[n].slots) do
      local c = F.all[id]
      if line[id] then
        if c.pa then line[c.pa] = true end
        if c.pb then line[c.pb] = true end
      end
    end
  end
  return line
end

------------------------------------------------------------------- names

local CON, VOW = "bdfgjklmnprstvz", "aeiou"
-- words that a creature had better not be called
local NOT = {}
for w in ("kaka pipi popo puta pute pede bite nazi homo kulo kula niga nigo zizi kike dike kuku nana tata kona fuka foda fode fodo loli lolo lulu suka suke dodo bubu mimi gogo jizu bobo nene nini toto tete titi"):gmatch("%a+") do NOT[w] = true end

local function letter(s) local i = math.random(#s) return s:sub(i, i) end

-- a child's name: the first syllable of one parent, the last of the other, or
-- a parent's with a letter changed. So a family is heard in its names too
local function child_name(a, b, near)
  local taken = {}
  for _, id in ipairs(F.slots()) do taken[F.all[id].name] = true end
  for _, c in ipairs(near) do taken[c.name] = true end
  local name
  for try = 1, 40 do
    local x, y = a.name, (b or a).name
    if math.random() < 0.5 then x, y = y, x end
    name = x:sub(1, 2) .. (#y >= 4 and y:sub(3, 4) or letter(CON) .. y:sub(2, 2))
    if not b or try > 6 or math.random() < 0.2 then
      local i = math.random(4)
      name = name:sub(1, i - 1) .. letter(i % 2 == 1 and CON or VOW) .. name:sub(i + 1)
    end
    if not taken[name] and not NOT[name] and name:match("^[^aeiou][aeiou][^aeiou][aeiou]$") then return name end
  end
  return name
end

------------------------------------------------------------------ births

F.told = { born = 0, tries = 0, why = {} }       -- for the tests

-- how unlike two creatures are: their songs, and who sings them
local function unlike(r, v, o, rest)
  local d = J.far(r, F.ear(o, rest))
  if v[1] ~= o.voice[1] then d = d + 0.1 end
  return d + (math.abs(v[2] - o.voice[2]) + math.abs(v[3] - o.voice[3])) * 0.008 + math.abs(v[4] - o.voice[4]) * 0.05
end

-- One child of pa (and pb): drawn until it has something to sing and is nobody's
-- twin. near: the creatures it may not sound like. rest() is called often.
local function conceive(pa, pb, radiation, near, rest, left)
  local best, best_far
  local voice = S.child(pa.voice, pb and pb.voice, radiation)
  -- among eight there is always one that is low, one that holds, one that is struck
  local missing = {}
  for _, some in ipairs(S.PARTS) do
    local there = false
    for _, o in ipairs(near) do for _, v in ipairs(some) do if o.voice[1] == v then there = true end end end
    if not there then missing[#missing + 1] = some end
  end
  if #missing >= left then voice[1] = missing[1][math.random(#missing[1])] end
  for try = 1, 60 do
    F.told.tries = F.told.tries + 1
    local a, b = pa, pb
    local tree
    if b then
      tree = G.cross(F.tree(a), F.tree(b))
      if tree and math.random() < radiation then tree = G.mutate(tree, radiation * 0.7) end
      if math.random() < 0.5 then a, b = b, a end
    end
    -- the mutations grow stronger while nothing comes of them
    tree = tree or G.mutate(F.tree(a), math.min(1, radiation + try / 60))
    local rate = a.rate
    if math.random() < radiation * 0.4 then
      rate = util.clamp(rate + (math.random() < 0.5 and 1 or -1), 1, 8)
    end
    rest()
    local fill = G.compile(tree)
    local r = J.listen(fill, rest)
    local ok, why = J.good(r)
    if ok then
      local far = 1
      for _, o in ipairs(near) do far = math.min(far, unlike(r, voice, o, rest)) end
      if far >= J.TWIN then
        F.told.born = F.told.born + 1
        return tree, rate, r, voice
      end
      why = "a twin"
      if not best or far > best_far then best, best_far = { tree, rate, r, voice }, far end
    end
    F.told.why[why] = (F.told.why[why] or 0) + 1
    rest()
  end
  F.told.born = F.told.born + 1
  if best then return table.unpack(best) end
  return G.copy(F.tree(pa)), pa.rate, F.ear(pa), voice
end

-- The next generation: the parents keep their places, every other slot gets a
-- child, hatch(slot, creature) is called for each as it comes. parents: one or
-- two slots. Generations after the one on the stage are given up.
function F.breed(parents, radiation, rest, hatch)
  local pa = F.at(parents[1])
  local pb = parents[2] and F.at(parents[2]) or nil
  local near, slots = { pa, pb }, {}
  for s = 1, F.EIGHT do slots[s] = F.slots()[s] end
  for n = #F.gens, F.now + 1, -1 do F.drop(n) end
  F.gens[F.now + 1] = { slots = slots, pa = pa.id, pb = pb and pb.id or nil }
  local first = parents[1]
  for k = 1, F.EIGHT do
    local s = (first + k - 1) % F.EIGHT + 1
    if s ~= parents[1] and s ~= parents[2] then
      local tree, rate, ear, voice = conceive(pa, pb, radiation, near, rest, F.EIGHT - #near)
      local c = new(G.text(tree), child_name(pa, pb, near), rate, voice, pa.id, pb and pb.id or nil)
      c.tree, c.ear = tree, ear
      near[#near + 1] = c
      slots[s] = c.id
      hatch(s, c)
    end
  end
  F.now = F.now + 1
  F.trim()
end

-- a generation given up, and those who were born in it and live nowhere else
function F.drop(n)
  table.remove(F.gens, n)
  local seen = {}
  for _, g in ipairs(F.gens) do
    for _, id in ipairs(g.slots) do seen[id] = true end
    if g.pa then seen[g.pa] = true end
    if g.pb then seen[g.pb] = true end
  end
  for id in pairs(F.all) do if not seen[id] then F.all[id] = nil end end
end

function F.trim()
  while #F.gens > MOST do
    F.drop(2)
    F.now = F.now - 1
    F.first = (F.first or 0) + 1         -- how many are no longer there
  end
end

-- the number one reads: the founders are 0
function F.number(n) n = n or F.now return n == 1 and 0 or n - 1 + (F.first or 0) end

function F.begin()
  F.all, F.gens, F.now, F.first, last_id = {}, {}, 1, 0, 0
  local slots = {}
  for i, f in ipairs(F.FOUNDERS) do slots[i] = new(f[2], f[1], f[3], f[4]).id end
  F.gens[1] = { slots = slots }
end

-------------------------------------------------------------------- file

function F.write()
  local l = { "mutants " .. F.VERSION, "now " .. F.now .. " " .. (F.first or 0) }
  local ids = {}
  for id in pairs(F.all) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local c = F.all[id]
    l[#l + 1] = table.concat({ "c", c.id, c.name, c.rate, c.pa or 0, c.pb or 0, S.write(c.voice), c.text }, " ")
  end
  for _, g in ipairs(F.gens) do
    l[#l + 1] = "g " .. (g.pa or 0) .. " " .. (g.pb or 0) .. " " .. table.concat(g.slots, " ")
  end
  return table.concat(l, "\n") .. "\n"
end

-- a family of before there were voices: the founders have theirs, the others
-- that of a parent
local function old_voice(id, all, pa, pb)
  if id <= F.EIGHT and pa == 0 then return F.FOUNDERS[id][4] end
  local p = all[pb > 0 and id % 2 == 1 and pb or pa]
  return p and p.voice or F.FOUNDERS[id % F.EIGHT + 1][4]
end

-- false, and nothing changed, if the text is not a whole family
function F.read(s)
  local version = type(s) == "string" and tonumber(s:match("^mutants (%d+)\n") or "")
  if version ~= 1 and version ~= F.VERSION then return false end
  local all, gens, last = {}, {}, 0
  local now, first = s:match("\nnow (%d+) (%d+)\n")
  for line in s:gmatch("[^\n]+") do
    local id, name, rate, pa, pb, text = line:match("^c (%d+) (%a+) (%d+) (%d+) (%d+) (.+)$")
    if id then
      id, rate, pa, pb = tonumber(id), tonumber(rate), tonumber(pa), tonumber(pb)
      local voice
      if version == 1 then voice = old_voice(id, all, pa, pb)
      else
        local v
        v, text = text:match("^(%d%d%d%d) (.+)$")
        voice = v and S.read(v)
        if not voice then return false end
      end
      local tree = G.parse(text)
      if not tree or not G.valid(tree) or not F.RATES[rate] or G.size(tree) > 60 then return false end
      all[id] = { id = id, name = name, rate = rate, text = text, voice = { table.unpack(voice) }, pa = pa > 0 and pa or nil, pb = pb > 0 and pb or nil }
      last = math.max(last, id)
    elseif line:sub(1, 2) == "g " then
      local n = {}
      for w in line:gmatch("%d+") do n[#n + 1] = tonumber(w) end
      if #n ~= F.EIGHT + 2 then return false end
      local slots = {}
      for i = 1, F.EIGHT do
        slots[i] = n[i + 2]
        if not all[slots[i]] then return false end
      end
      local g = { slots = slots, pa = n[1] > 0 and n[1] or nil, pb = n[2] > 0 and n[2] or nil }
      if (g.pa and not all[g.pa]) or (g.pb and not all[g.pb]) then return false end
      gens[#gens + 1] = g
    end
  end
  now = tonumber(now or "")
  if #gens == 0 or not now or not gens[now] then return false end
  F.all, F.gens, F.now, F.first, last_id = all, gens, now, tonumber(first), last
  return true
end

return F
