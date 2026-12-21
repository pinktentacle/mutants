-- the ear: what a creature sings. A formula of time is heard here in numbers,
-- as the byte it makes would sound, at thirty-two steps of its life: how high it
-- is there, how loud, how full of breath. Those are the notes it sings
-- (lib/song.lua); the bytes themselves are never sent to the loudspeakers.

local J = {}

J.STEPS = 32
local N = 512              -- what is weighed: 1024 of t, two by two
local HALF = N // 2
local STEP = 4096          -- of t

-- N/2 complex numbers in bit-reversed order, and the factors: the usual way to
-- have the transform of N real ones for half the work
local rev, wr, wi, hann = {}, {}, {}, {}
do
  for i = 0, HALF - 1 do
    local r, x = 0, i
    for _ = 1, 8 do r = r << 1 | x & 1; x = x >> 1 end
    rev[i] = r
  end
  for k = 0, HALF do
    wr[k], wi[k] = math.cos(2 * math.pi * k / N), -math.sin(2 * math.pi * k / N)
  end
  for i = 1, N do hann[i] = 0.5 - 0.5 * math.cos(2 * math.pi * (i - 1) / N) end
end

local re, im, pow = {}, {}, {}

-- pow[k], k = 1 to HALF - 1: the power at k / 1024 turns a t. t by itself, which
-- comes back every 256, is at 4
local function spectrum(x)
  local mean = 0
  for i = 1, N do mean = mean + x[2 * i - 1] + x[2 * i] end
  mean = mean / N
  for i = 0, HALF - 1 do
    local r, a = rev[i], 4 * i
    re[r] = (x[a + 1] + x[a + 2] - mean) * hann[2 * i + 1] / 255
    im[r] = (x[a + 3] + x[a + 4] - mean) * hann[2 * i + 2] / 255
  end
  local len = 2
  while len <= HALF do
    local half, hop = len >> 1, N // len
    for k = 0, half - 1 do
      local c, s = wr[k * hop], wi[k * hop]
      for p = k, HALF - 1, len do
        local q = p + half
        local a, b = re[q], im[q]
        local r, t = a * c - b * s, a * s + b * c
        a, b = re[p], im[p]
        re[q], im[q] = a - r, b - t
        re[p], im[p] = a + r, b + t
      end
    end
    len = len << 1
  end
  for k = 1, HALF - 1 do
    local m = HALF - k
    local er, ei = (re[k] + re[m]) / 2, (im[k] - im[m]) / 2
    local ur, ui = (im[k] + im[m]) / 2, (re[m] - re[k]) / 2
    local c, s = wr[k], wi[k]
    local a, b = er + ur * c - ui * s, ei + ur * s + ui * c
    pow[k] = (a * a + b * b) * 16 / (3 * N * N)
  end
end

-- the ear makes less of what is very low, and of what is very high
local weight = {}
for k = 1, HALF - 1 do weight[k] = (k * k / (k * k + 9)) / (1 + (k / 90) ^ 2) end

-- The note in pow: of the six highest peaks, the one whose multiples hold the
-- most. Its place in octaves over t's own; nil when there is none
local function note()
  local peaks = {}
  for k = 2, HALF - 2 do
    local p = pow[k]
    if p > pow[k - 1] and p >= pow[k + 1] then
      local at = #peaks + 1
      for i = #peaks, 1, -1 do if p * weight[k] > peaks[i][2] then at = i end end
      if at <= 6 then
        table.insert(peaks, at, { k, p * weight[k] })
        peaks[7] = nil
      end
    end
  end
  local best, most = nil, 0
  for _, p in ipairs(peaks) do
    local a, b, c = pow[p[1] - 1], pow[p[1]], pow[p[1] + 1]
    -- between two places, by the parabola through the logarithms of the three
    a, b, c = math.log(a + 1e-12), math.log(b + 1e-12), math.log(c + 1e-12)
    local f = p[1] + util.clamp(0.5 * (a - c) / (a - 2 * b + c), -0.5, 0.5)
    local sum = 0
    for h = 1, 6 do
      local k = math.floor(f * h + 0.5)
      if k >= HALF - 1 then break end
      sum = sum + math.max(pow[k - 1] or 0, pow[k], pow[k + 1]) * weight[k] * 0.86 ^ (h - 1)
    end
    if sum > most then best, most = f, sum end
  end
  return best and math.log(best / 4, 2)
end

local buf = {}

-- Listens to a formula (Genome.compile). rest(), if given, is called between two
-- steps: a place to breathe.
--   high[k]    how high each of the 32 steps is, in octaves over t
--   loud[k]    how loud, 1 for the loudest
--   breath     0 a pure note ... 1 white noise
--   level      how loud it would be, all along
--   middle, wide   the middle of its notes, and how far they go from it
--   quiet      the share of its life that is silent
--   turns      how many times it goes to another note
--   beat       0 as loud all along ... 1 only here and there
function J.listen(fill, rest)
  local R = { high = {}, loud = {}, breath = 0, level = 0, quiet = 0, turns = 0, beat = 0, middle = 0, wide = 0 }
  local noise, all = 0, 0
  for s = 1, J.STEPS do
    fill(buf, (s - 1) * STEP + 180, 2 * N, 1)
    spectrum(buf)
    local loud, log, flat = 0, 0, 0
    for k = 1, HALF - 1 do
      local p = pow[k]
      loud = loud + p * weight[k]
      if k > 6 then flat, log = flat + p, log + math.log(p + 1e-9) end
    end
    local n = HALF - 7
    if flat / n > 1e-6 then noise = noise + math.exp(log / n) / (flat / n) / 0.56 * loud end
    all = all + loud
    R.loud[s] = math.sqrt(loud)
    R.high[s] = loud > 1e-5 and note() or false
    if rest then rest() end
  end
  local most = 0
  for s = 1, J.STEPS do most = math.max(most, R.loud[s]) end
  R.level = math.sqrt(all / J.STEPS)
  if most < 1e-3 then R.quiet = 1 for s = 1, J.STEPS do R.loud[s] = 0 end return R end
  R.breath = math.min(1, noise / all)
  local heights = {}
  for s = 1, J.STEPS do
    R.loud[s] = R.loud[s] / most
    if R.loud[s] < 0.06 or not R.high[s] then R.quiet = R.quiet + 1 / J.STEPS
    else heights[#heights + 1] = R.high[s] end
  end
  if #heights == 0 then R.quiet = 1 return R end
  table.sort(heights)
  local function part(x) return heights[math.max(1, math.ceil(x * #heights))] end
  R.middle = part(0.5)
  R.wide = math.max(part(0.94) - R.middle, R.middle - part(0.06))
  -- a silent step is as high as the one before
  local last = R.middle
  for s = 1, J.STEPS do if R.high[s] and R.loud[s] >= 0.06 then last = R.high[s] else R.high[s] = last end end
  local lo, hi = 1, 0
  for s = 1, J.STEPS do
    local o = s % J.STEPS + 1
    if math.abs(R.high[s] - R.high[o]) > 0.12 then R.turns = R.turns + 1 end
    lo, hi = math.min(lo, R.loud[s]), math.max(hi, R.loud[s])
  end
  R.beat = (hi - lo) / (hi + lo)
  return R
end

-- worth hearing? If not, why.
function J.good(r)
  if r.level < 0.02 or r.quiet > 0.8 then return false, "silent" end
  if r.turns < 2 and r.beat < 0.25 then return false, "never moves" end
  if r.breath > 0.85 and r.turns > 26 then return false, "noise" end
  return true
end

-- how unlike two songs are: 0 the same, about 1 nothing in common
function J.far(a, b)
  if a.quiet == 1 or b.quiet == 1 then return a.quiet == b.quiet and 0 or 1 end
  local d = 0
  local ka, kb = 1 / math.max(1, a.wide), 1 / math.max(1, b.wide)
  for s = 1, J.STEPS do
    d = d + math.min(1, math.abs((a.high[s] - a.middle) * ka - (b.high[s] - b.middle) * kb)) * 0.7
      + math.abs(a.loud[s] - b.loud[s]) * 0.3
  end
  return d / J.STEPS * 2
end
J.TWIN = 0.05      -- nearer than that, one hears the same creature twice

return J
