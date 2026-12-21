-- a creature's body is its own bits. Its sound is a byte: eight bits, eight
-- rows, the highest on top. Five moments of its life are the five columns of
-- half a body, from the middle outwards, and the other half is its mirror. Where
-- a bit is set most of the time there is a body, where it is not there is none.
-- So two formulas that are alike look alike. While it sings, each row glows as
-- its bit does in the sound of that instant.

local B = {}

B.W, B.H = 10, 8
local HALF, ROWS = 5, 8
local buf = {}

-- how often each bit is set over n bytes, in into[1] (bit 7) to into[8] (bit 0)
local function bits(fill, t, n, step, into)
  fill(buf, t, n, step)
  for r = 1, ROWS do into[r] = 0 end
  for i = 1, n do
    local b = buf[i] // 1 | 0
    for r = 1, ROWS do into[r] = into[r] + (b >> (ROWS - r) & 1) end
  end
end

local here = {}

-- The body: tone[row][column from the middle] is 0 (nothing), 1 to 3; eye: the
-- row of its eyes, in the second column from the middle.
function B.make(fill)
  local m, all = {}, {}
  for r = 1, ROWS do m[r] = {} end
  for k = 1, HALF do
    local sum = { 0, 0, 0, 0, 0, 0, 0, 0 }
    for j = 0, 15 do
      bits(fill, (k - 1) * 24576 + j * 1373 + 300, 16, 1, here)
      for r = 1, ROWS do sum[r] = sum[r] + here[r] / 256 end
    end
    -- the middle is favoured, or it would fall apart
    for r = 1, ROWS do
      m[r][k] = sum[r] - 0.06 * (k - 1) - 0.02 * math.abs(r - 4.5)
      all[#all + 1] = m[r][k]
    end
  end
  table.sort(all, function(a, b) return a > b end)
  local cut, mid, high = all[21], all[13], all[6]
  local tone = {}
  for r = 1, ROWS do
    tone[r] = {}
    for k = 1, HALF do
      local v = m[r][k]
      tone[r][k] = v >= high and 3 or v >= mid and 2 or v >= cut and 1 or 0
    end
  end
  -- its eyes: of the rows 2 to 4, where the head is widest; the head is closed
  -- round them
  local eye, most = 3, -1
  for r = 2, 4 do
    local n = 0
    for k = 1, HALF do n = n + (tone[r][k] > 0 and 1 or 0) + (tone[r - 1][k] > 0 and 0.4 or 0) end
    if n > most then eye, most = r, n end
  end
  for k = 1, 3 do if tone[eye][k] == 0 then tone[eye][k] = 1 end end
  for k = 1, 2 do if tone[eye + 1][k] == 0 then tone[eye + 1][k] = 1 end end
  -- no crumbs: a part that touches nothing is dropped, the legs reach the body
  local seen = {}
  local function join(r, k)
    if r < 1 or r > ROWS or k < 1 or k > HALF or tone[r][k] == 0 or seen[r * 8 + k] then return end
    seen[r * 8 + k] = true
    for dr = -1, 1 do for dk = -1, 1 do join(r + dr, k + dk) end end
  end
  join(eye, 1)
  for r = 1, ROWS do for k = 1, HALF do if not seen[r * 8 + k] then tone[r][k] = 0 end end end
  local foot, top = 1, ROWS
  for r = 1, ROWS do for k = 1, HALF do
    if tone[r][k] > 0 then foot, top = math.max(foot, r), math.min(top, r) end
  end end
  return { tone = tone, eye = eye, foot = foot, top = top }
end

-- how much each bit is set now (0 to 1), and how loud that is: into.glow[1..8],
-- into.level, from 48 samples at t
function B.glow(fill, t, into)
  into.glow = into.glow or {}
  local g = into.glow
  bits(fill, t // 1 | 0, 48, 1, here)
  for r = 1, ROWS do g[r] = here[r] / 48 end
  local lo, hi = 255, 0
  for i = 1, 48 do lo, hi = math.min(lo, buf[i]), math.max(hi, buf[i]) end
  into.level = (hi - lo) / 255
end

------------------------------------------------------------------ drawing
-- Squares are gathered by level, over all that is drawn, and painted at the end:
-- one path a level.

local bag = {}
for l = 0, 15 do bag[l] = {} end

function B.put(l, x, y, w, h)
  l = l // 1 | 0
  if l < 0 then l = 0 elseif l > 15 then l = 15 end
  local b = bag[l]
  local n = #b
  b[n + 1], b[n + 2], b[n + 3], b[n + 4] = x, y, w, h
end
local put = B.put

-- from the darkest up: what is brighter is in front
function B.paint()
  for l = 0, 15 do
    local b = bag[l]
    if #b > 0 then
      screen.level(l)
      for i = 1, #b, 4 do screen.rect(b[i], b[i + 1], b[i + 2], b[i + 3]) end
      screen.fill()
      bag[l] = {}
    end
  end
end

return B
