-- the opening: seven eggs on a ledge, over a slow sheet of bytes. They crack one
-- after another and the letters of the title jump out, look around and blink.
-- Silent; any key, encoder or grid key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.4
local WORD = { "m", "u", "t", "a", "n", "t", "s" }
local CRACKS = { 0.95, 0.5, 1.15, 0.7, 1.45, 0.85, 1.3 }   -- when each egg opens
local HOP = 0.34
local CELL = 3
local GROUND = 50
local clamp, floor = util.clamp, math.floor

-- half the width of an egg's rows
local EGG = { 2, 4, 5, 5, 6, 6, 7, 7, 7, 7, 7, 6, 6, 5, 3 }
local JAG = { 0, 1, 2, 1, 0, -1, 0, 1 }

local function level(l) screen.level(clamp(floor(l + 0.5), 0, 15)) end

-- the bytes of t & t>>5, thirty-two a row, moving up: where they are 0 is the
-- triangle that so many bytebeats are made of
local dots = {}
local function sheet(t, fade)
  for l = 1, 2 do dots[l] = {} end
  local from = floor(t * 14)
  for y = 0, 15 do
    for x = 0, 31 do
      local row = (y + from) & 31
      if x & row == 0 then local d = dots[(x ~ row) & 4 == 0 and 2 or 1] d[#d + 1] = x * 4 d[#d + 1] = y * 4 end
    end
  end
  for l = 1, 2 do
    if l * fade >= 0.6 then
      level(l * fade)
      for i = 1, #dots[l], 2 do screen.rect(dots[l][i], dots[l][i + 1], 3, 3) end
      screen.fill()
    end
  end
end

-- an egg standing at cx: shaken the more as a goes to 1; open: how long since
-- it broke (nil: whole)
local function egg(cx, t, a, open, fade)
  local n = #EGG
  local dx = (not open and a > 0.4) and floor(math.sin(t * 55 + cx) * 1.4 * a + 0.5) or 0
  local f = open and clamp(1 - open / 0.5, 0, 1) or 1
  if f <= 0 then return end
  for y = 1, n do
    local w, x, top = EGG[y], cx + dx, GROUND - n + y - 1
    if open then
      if y <= 6 then
        x, top = x + floor(open * 34), top - floor(open * 60 - open * open * 90)
      else w = floor(w * (0.5 + 0.5 * f)) end
    end
    level((6 + 6 * (1 - math.abs(y / n - 0.35))) * f * fade)
    screen.rect(x - w, top, 2 * w, 1)
    screen.fill()
  end
  if not open and a > 0.55 then
    level(0)
    for x = -7, 7 do
      if (x + 7) / 14 < (a - 0.55) / 0.4 then screen.rect(cx + dx + x, GROUND - n + 6 + JAG[(x + 7) % 8 + 1], 1, 1) end
    end
    screen.fill()
  end
end

function S.draw(t)
  local fade = t > S.DUR - 0.35 and clamp((S.DUR - t) / 0.35, 0, 1) or clamp(t / 0.25, 0, 1)
  sheet(t, fade)
  -- the ledge
  level(4 * fade)
  screen.rect(0, GROUND, 128, 1)
  screen.fill()
  local x0 = floor(64 - Title.cells("mutants") * CELL / 2)
  local offs = Title.offsets("mutants", CELL)
  for i, ch in ipairs(WORD) do
    local w = Title.cells(ch) * CELL
    local cx = x0 + offs[i] + w // 2
    local a = t - CRACKS[i]
    if a < 0 then egg(cx, t, clamp(t / CRACKS[i], 0, 1), nil, fade)
    else
      -- it jumps out, lands, and bends its knees
      local e = clamp(a / HOP, 0, 1)
      local up = math.sin(e * math.pi) * 22
      local land = a > HOP and math.exp(-(a - HOP) / 0.07) or 0
      -- then they dance a little, one after the other
      local dance = a > HOP + 0.3 and math.max(0, math.sin((t * 2.2 - i * 0.12) * math.pi * 2)) ^ 3 * 2 or 0
      local y = GROUND - 7 * CELL - up - dance + land * 2
      egg(cx, t, 1, a, fade)
      Title.draw(ch, x0 + offs[i], y, CELL, function() return 0, 0, (11 + 3 * land) * fade end, true)
      -- eyes: one letter is a creature too
      local ey = floor(y + 3 * CELL + 0.5)
      local blink = (t * 0.9 + i * 0.37) % 1.6 < 0.09 or a < 0.12
      local gaze = floor(math.sin(t * 2.1 + i) + 0.5)
      for side = -1, 1, 2 do
        local ex = cx + side * 3 - 1 + (side < 0 and -1 or 0)
        level((blink and 4 or 15) * fade)
        screen.rect(ex, ey, 4, blink and 4 or 4)
        screen.fill()
        level(0)
        if blink then screen.rect(ex, ey + 2, 4, 1) else screen.rect(ex + 1 + gaze, ey + 1, 2, 2) end
        screen.fill()
      end
    end
  end
  if t > 1.9 then
    local a = clamp((t - 1.9) / 0.4, 0, 1)
    screen.level(0)
    screen.rect(38, 54, 52, 9)
    screen.fill()
    screen.font_face(1)
    screen.font_size(8)
    level(9 * a * fade)
    screen.move(64, 61)
    screen.text_center("bred by ear")
  end
end

-- the same on a grid: the light of a key, t seconds in. Eight eggs (four on the
-- small one), each in its own part of the grid, open one after another.
function S.light(x, y, cols, rows, t)
  local nx, ny = cols >= 16 and 4 or 2, 2
  local w, h = cols / nx, rows / ny
  local i, j = (x - 1) // w, (y - 1) // h
  local k = i * 3 % nx + j * nx                        -- not in a row
  local open = t - 0.4 - k * (1.3 / (nx * ny))
  local dx, dy = (x - 0.5 - (i + 0.5) * w), (y - 0.5 - (j + 0.5) * h) * (rows >= 16 and 0.62 or 1)
  local d = math.sqrt(dx * dx + dy * dy)
  local fade = t > S.DUR - 0.35 and clamp((S.DUR - t) / 0.35, 0, 1) or 1
  local v
  if open < 0 then
    v = d < 1.6 and 5 + (open > -0.2 and (floor(t * 24) % 2) * 4 or 0) or 0
  else
    v = math.max(0, 15 - math.abs(d - open * 9) * 8) * clamp(1 - open / 0.5, 0, 1)
    if d < 1.6 then v = math.max(v, 8 + 4 * math.sin(t * 7 + k)) end
  end
  return floor(v * fade)
end

return S
