-- the song: from what the ear hears in a formula (lib/judge.lua) to the notes
-- that are sung. A creature has a voice, which it inherits as it does its
-- formula, and the voice decides how much of the formula it keeps: a pad takes a
-- chord from eight steps, a harp picks the steps that stand out. All the notes
-- are taken from one slow chord, so whatever is born goes with the others.

local S = {}

local floor, abs, clamp = math.floor, math.abs, util.clamp

-- in an order where each is a little like the next: a mutation goes to a
-- neighbour.
--   grain    how many steps of its life make one note
--   middle, reach, lo, hi   where it sings, MIDI notes
--   attack, release         seconds
--   rest     the share of its life it is silent, when it is neither calm nor not
--   notes    how many at once
S.VOICES = {
  { name = "deep", grain = 8, middle = 40, reach = 5, lo = 33, hi = 50, attack = 0.7, release = 2.2, rest = 0, notes = 1 },
  { name = "pad", grain = 8, middle = 56, reach = 6, lo = 48, hi = 66, attack = 1.8, release = 3.6, rest = 0.1, notes = 3 },
  { name = "choir", grain = 4, middle = 62, reach = 7, lo = 53, hi = 76, attack = 0.9, release = 2.4, rest = 0.25, notes = 2 },
  { name = "wind", grain = 4, middle = 69, reach = 9, lo = 57, hi = 86, attack = 1.6, release = 3, rest = 0.2, notes = 1 },
  { name = "flute", grain = 2, middle = 70, reach = 9, lo = 60, hi = 84, attack = 0.2, release = 0.9, rest = 0.4, notes = 1 },
  { name = "glass", grain = 4, middle = 75, reach = 9, lo = 64, hi = 88, attack = 0.6, release = 2.8, rest = 0.3, notes = 1 },
  { name = "bell", struck = true, grain = 1, middle = 74, reach = 10, lo = 60, hi = 91, attack = 0.004, release = 4, notes = 1 },
  { name = "harp", struck = true, grain = 1, middle = 63, reach = 12, lo = 48, hi = 84, attack = 0.002, release = 3.2, notes = 1 },
}
-- a voice's genes: { which, light, swell, octave }. light: 0 dark to 9 bright;
-- swell: 0 quick to 9 slow; octave: -1, 0, 1
S.GENES = { "voice", "light", "swell", "octave" }
S.RANGE = { { 1, #S.VOICES }, { 0, 9 }, { 0, 9 }, { -1, 1 } }

-- what a brood does not go without: the low, the long, the struck
S.PARTS = { { 1 }, { 2, 2, 3, 4, 6 }, { 7, 8 } }

function S.voice(v) return S.VOICES[v[1]] end
function S.gene_text(v, i)
  if i == 1 then return S.VOICES[v[1]].name end
  if i == 4 then return v[4] == 0 and "as it is" or (v[4] > 0 and "+1" or "-1") end
  return tostring(v[i])
end
function S.write(v) return string.format("%d%d%d%d", v[1], v[2], v[3], v[4] + 1) end
function S.read(s)
  local v = {}
  for i = 1, 4 do v[i] = tonumber(s:sub(i, i)) end
  if not v[4] or #s ~= 4 then return nil end
  v[4] = v[4] - 1
  for i = 1, 4 do if v[i] < S.RANGE[i][1] or v[i] > S.RANGE[i][2] then return nil end end
  return v
end

-- a child's voice: each gene from one parent or the other, and some changed
function S.child(a, b, radiation)
  local v = {}
  for i = 1, 4 do v[i] = (b and math.random() < 0.5 and b or a)[i] end
  if math.random() < 0.35 + 0.35 * radiation then
    if math.random() < radiation then v[1] = math.random(#S.VOICES)
    else v[1] = (v[1] - 1 + (math.random() < 0.5 and 1 or -1)) % #S.VOICES + 1 end
  end
  for i = 2, 3 do
    if math.random() < 0.2 + 0.6 * radiation then
      local d = math.random(1, 1 + floor(radiation * 4))
      v[i] = clamp(v[i] + (math.random() < 0.5 and d or -d), 0, 9)
    end
  end
  if math.random() < 0.05 + 0.25 * radiation then v[4] = clamp(v[4] + (math.random() < 0.5 and 1 or -1), -1, 1) end
  return v
end

--------------------------------------------------------------- its notes

local STEPS = 32

-- where a step falls: what is on the beat stands out a little
local function weight(k)
  return k % 16 == 0 and 0.4 or k % 8 == 0 and 0.32 or k % 4 == 0 and 0.22 or k % 2 == 0 and 0.08 or 0
end

-- The notes of a life: [step, 1 to 32] false, or { n steps long, x how high
-- (about -1 to 1), v how loud (0 to 1) }. calm: 0 all it has, 1 the least
function S.song(ear, v, calm)
  local V = S.voice(v)
  local song = {}
  for k = 1, STEPS do song[k] = false end
  if ear.quiet >= 1 then return song end
  local scale = math.min(1.5, 1 / math.max(0.01, ear.wide))
  local function x_of(k) return clamp((ear.high[k] - ear.middle) * scale, -1.2, 1.2) end
  local all = {}
  if V.struck then
    for k = 1, STEPS do
      local o = (k - 2) % STEPS + 1
      local leap = abs(ear.high[k] - ear.high[o])
      local l = ear.loud[k]
      all[k] = { k = k, n = 1, x = x_of(k), v = l,
        s = l < 0.06 and -1 or l * 0.5 + math.max(0, l - ear.loud[o]) * 0.8 + (leap > 0.1 and 0.2 or 0) + math.min(0.3, leap * 0.2) + weight(k - 1) }
    end
  else
    local grain = V.grain
    if v[3] >= 8 then grain = math.min(16, grain * 2) elseif v[3] <= 1 and grain > 2 then grain = grain // 2 end
    for b = 0, STEPS // grain - 1 do
      local best, sum = b * grain + 1, 0
      for k = b * grain + 1, (b + 1) * grain do
        sum = sum + ear.loud[k]
        if ear.loud[k] > ear.loud[best] + 0.02 then best = k end
      end
      local l = sum / grain
      all[b + 1] = { k = b * grain + 1, n = grain, x = x_of(best), v = l, s = l < 0.05 and -1 or l + weight(b * grain) }
    end
  end
  -- the least of them are left out
  local order = {}
  for i, e in ipairs(all) do order[i] = e end
  table.sort(order, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.k < b.k end)
  local most = V.struck and floor(26 - 22 * calm ^ 0.8 + 0.5) or math.ceil(#all * (1 - math.min(0.75, V.rest * calm * 2)))
  for i, e in ipairs(order) do if i <= most and e.s >= 0 then song[e.k] = { n = e.n, x = e.x, v = 0.45 + 0.55 * e.v } end end
  if V.struck then
    -- each lasts until the next
    local last = nil
    for k = STEPS, 1, -1 do
      local e = song[k]
      if e then e.n = (last or STEPS + 1) - k last = k end
    end
  else
    -- the same again is the same note, held
    local held = nil
    for k = 1, STEPS do
      local e = song[k]
      if e then
        if held and held.k + held.n == k and abs(held.x - e.x) < 0.08 and e.v < held.v + 0.15 and held.n + e.n <= 16 then
          held.n = held.n + e.n
          song[k] = false
        else held = e e.k = k end
      end
    end
  end
  return song
end

-- what it sings at a step, or sang last; and how many steps ago that began
function S.at(song, k)
  for back = 0, STEPS - 1 do
    local e = song[(k - 1 - back) % STEPS + 1]
    if e then return e, back end
  end
end

-------------------------------------------------------------- the chords

-- A climate is a slow round of chords. Each: how many semitones its notes are
-- over the root, its own root first, then its fifth.
S.CLIMATES = {
  { name = "dawn", { 0, 7, 4, 11, 2 }, { 9, 4, 0, 7, 11 }, { 5, 0, 9, 4, 7 }, { 7, 2, 11, 4, 9 } },
  { name = "dusk", { 0, 7, 3, 10, 2 }, { 8, 3, 0, 7, 10 }, { 3, 10, 7, 2, 5 }, { 10, 5, 2, 7, 0 } },
  { name = "moss", { 0, 7, 3, 10, 2 }, { 5, 0, 9, 3, 7 }, { 0, 7, 3, 10, 5 }, { 7, 2, 10, 5, 0 } },
  { name = "snow", { 0, 7, 4, 11, 2 }, { 2, 9, 6, 11, 4 }, { 4, 11, 7, 2, 9 }, { 2, 9, 6, 11, 4 } },
  { name = "tide", { 0, 7, 5, 2, 10 }, { 8, 3, 10, 0, 7 }, { 5, 0, 10, 7, 3 }, { 10, 5, 3, 0, 8 } },
  { name = "still", { 0, 7, 2, 4, 9 } },
  { name = "night", { 0, 7, 3, 5, 10 } },
}

-- pure intervals over a chord's root, so that what is held does not beat
local PURE = { [0] = 1, 16 / 15, 9 / 8, 6 / 5, 5 / 4, 4 / 3, 45 / 32, 3 / 2, 8 / 5, 5 / 3, 9 / 5, 15 / 8 }

-- a MIDI note in Hz: tuned on the chord if it is one of its notes
function S.hz(m, root, chord, pure)
  if pure then
    local over = (m - root - chord[1]) % 12
    for _, c in ipairs(chord) do
      if (c - chord[1]) % 12 == over then return 440 * 2 ^ ((m - over - 69) / 12) * PURE[over] end
    end
  end
  return 440 * 2 ^ ((m - 69) / 12)
end

-- The note of the chord nearest to x, from lo to hi, and not a semitone from one
-- that is sounding. few: the root and the fifth only
local function near(x, chord, root, lo, hi, few, taken)
  local best, gap
  for m = math.ceil(lo), hi do
    local over = (m - root) % 12
    for i = 1, few and 2 or #chord do
      if chord[i] % 12 == over then
        -- the bass would rather have the root than the fifth
        local d = abs(m - x) + (few and i == 2 and 4 or 0)
        for _, o in ipairs(taken) do
          local q = abs(m - o)
          if q == 1 or q == 13 then d = d + 20 end
        end
        if not gap or d < gap then best, gap = m, d end
      end
    end
  end
  return best
end

-- The notes of one entry of a song, MIDI. ratio: its creature's rate; taken: the
-- notes the others are holding
function S.notes(e, v, ratio, chord, root, taken)
  local V = S.voice(v)
  local lo, hi = V.lo, V.hi
  local x = V.middle + e.x * V.reach + 12 * v[4] + 12 * math.log(ratio, 2)
  while x < lo do x = x + 12 end
  while x > hi do x = x - 12 end
  local out = {}
  for i = 1, V.notes do
    -- wide apart, and nothing but roots and fifths in the low
    local at = x + (i - 1) * 7
    local m = near(at, chord, root, i == 1 and lo or out[i - 1] + 3, i == 1 and hi or hi + 14, at < 53, taken)
    if m then out[#out + 1] = m end
  end
  return out
end

-- seconds of its attack and of its end
function S.times(v)
  local V = S.voice(v)
  local k = 2 ^ ((v[3] - 4.5) / 2.6)
  if V.struck then return V.attack * (1 + v[3] * v[3] * 0.15), V.release * k ^ 0.6 end
  return V.attack * k, V.release * k ^ 0.6
end

return S
