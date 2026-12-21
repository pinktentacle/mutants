-- a creature's genes: a formula of time, kept as a tree.
--
-- A node is an array whose first entry says what it is:
--   { "t" }             time
--   { "n", 42 }         a whole number, 0 or more
--   { "s", "@P`l", x }  a letter of a melody: its code (64, 80, 96, 108...),
--                       so t times it is a note. @ is the key note, 64 / 64;
--                       P is 80 / 64, a major third; ` is 96 / 64, a fifth
--   { "~", x } { "-", x }
--   { op, x, y }        * / % + - << >> < > & ^ |
--   { "?", x, y, z }    x ? y : z
--
-- The text made of it is C's, with C's precedences, and is what bytebeat
-- players read. Here it is compiled to Lua instead, with the same arithmetic to
-- the bit: 32 bits, signed, >> keeps the sign, / rounds towards zero, / and %
-- by zero give "no value" to the whole formula, the low byte is the sample.
--
-- Two things are left out because what they give is not the same everywhere:
-- a shift by 32 or more or by less than 0, and a division by less than 0
-- (-2^31 / -1 stops the server on some machines). valid() is sure of that for
-- every t by following how small and how large each node can be.

local G = {}

-- one life: t goes from 0 to LIFE - 1, and begins again
G.LIFE = 131072
G.MASK = G.LIFE - 1
-- how large a formula may grow: nodes, and letters on the screen
G.MAX_NODES = 24
G.MAX_TEXT = 46

local TOP, LOW = 2147483647, -2147483648

local PREC = {
  ["*"] = 10, ["/"] = 10, ["%"] = 10, ["+"] = 9, ["-"] = 9, ["<<"] = 8, [">>"] = 8,
  ["<"] = 7, [">"] = 7, ["&"] = 5, ["^"] = 4, ["|"] = 3, ["?"] = 0,
}
-- x op (y op z) is (x op y) op z, also when it wraps; but not x * (y / z * w)
local function joins(op, c)
  if op == "*" then
    while PREC[c[1]] == 10 and #c == 3 do
      if c[1] ~= "*" then return false end
      c = c[2]
    end
    return true
  end
  return op == "+" or op == "&" or op == "^" or op == "|"
end

-- the melodies' letters, from low to high: just intervals over @
G.LETTERS = { 48, 54, 64, 72, 80, 96, 108 }                   -- 0 6 @ H P ` l : five notes an octave
G.MORE_LETTERS = { 40, 48, 54, 60, 64, 72, 80, 85, 96, 108, 112, 120 }

local function copy(x)
  if type(x) ~= "table" then return x end
  local c = {}
  for i = 1, #x do c[i] = copy(x[i]) end
  return c
end
G.copy = copy

local function leaf(x) return x[1] == "t" or x[1] == "n" end
-- the first entry of a node that is a node itself
local function first(x) return x[1] == "s" and 3 or 2 end

-- every node with its parent and its place in it, the root first
local function walk(x, f, parent, slot)
  f(x, parent, slot)
  if leaf(x) then return end
  for i = first(x), #x do walk(x[i], f, x, i) end
end
G.walk = walk

function G.size(x)
  local n = 0
  walk(x, function() n = n + 1 end)
  return n
end

------------------------------------------------------------------- text

-- What each part of the text is, for choosing a gene by hand: a number, an
-- operator or a letter of a melody, and its first and last characters.
function G.layout(root)
  local out, len, genes = {}, 0, {}
  local function put(s) out[#out + 1] = s; len = len + #s end
  local function gene(kind, node, s, i)
    genes[#genes + 1] = { kind = kind, node = node, a = len + 1, b = len + #s, i = i }
  end
  local function emit(x)
    local op = x[1]
    if op == "t" then put("t")
    elseif op == "n" then
      local s = tostring(x[2])
      gene("number", x, s)
      put(s)
    elseif op == "s" then
      put('"')
      for i = 1, #x[2] do gene("letter", x, "x", i) put(x[2]:sub(i, i)) end
      put('"[')
      emit(x[3])
      put("]")
    elseif #x == 2 then
      put(op)
      -- ("ab"[x] too: the UGen would take ~"ab"[x] as (~"ab")[x])
      local inner = #x[2] > 2
      if inner then put("(") end
      emit(x[2])
      if inner then put(")") end
    elseif op == "?" then
      for i = 2, 4 do
        local inner = x[i][1] == "?"
        if inner then put("(") end
        emit(x[i])
        if inner then put(")") end
        if i < 4 then put(i == 2 and "?" or ":") end
      end
    else
      local p = PREC[op]
      for i = 2, 3 do
        local c = x[i]
        local q = #c > 2 and PREC[c[1]] or 11
        local inner = q < p or (q == p and i == 3 and not (c[1] == op and joins(op, c)))
        if inner then put("(") end
        emit(c)
        if inner then put(")") end
        if i == 2 then gene("operator", x, op) put(op) end
      end
    end
  end
  emit(root)
  return table.concat(out), genes
end

function G.text(x) return (G.layout(x)) end

-- text to a tree; nil and why if it is not one
function G.parse(s)
  local at = 1
  local function peek()
    at = s:find("%S", at) or #s + 1
    local two = s:sub(at, at + 1)
    if two == "<<" or two == ">>" then return two end
    return s:sub(at, at)
  end
  local expression
  local function primary()
    local c = peek()
    if c == "t" then at = at + 1 return { "t" } end
    local n = s:match("^%d+", at)
    if n then
      at = at + #n
      n = math.tointeger(tonumber(n))
      if not n or n > TOP then error("a number too large", 0) end
      return { "n", n }
    end
    if c == '"' then
      local w = s:match('^"([^"]+)"%[', at)
      if not w then error("a melody is not closed", 0) end
      at = at + #w + 3
      local x = expression(0)
      if peek() ~= "]" then error("] is missing", 0) end
      at = at + 1
      return { "s", w, x }
    end
    if c == "(" then
      at = at + 1
      local x = expression(0)
      if peek() ~= ")" then error(") is missing", 0) end
      at = at + 1
      return x
    end
    if c == "~" or c == "-" then at = at + 1 return { c, primary() } end
    error("at " .. at, 0)
  end
  function expression(least)
    local x = primary()
    while true do
      local op = peek()
      local p = PREC[op]
      if not p or p < least then return x end
      at = at + #op
      if op == "?" then
        local y = expression(0)
        if peek() ~= ":" then error(": is missing", 0) end
        at = at + 1
        return { "?", x, y, expression(0) }
      end
      x = { op, x, expression(p + 1) }
    end
  end
  local ok, x = pcall(function()
    local x = expression(0)
    if peek() ~= "" then error("at " .. at, 0) end
    return x
  end)
  if ok then return x end
  return nil, x
end

------------------------------------------------------------------- Lua

-- the smallest 2^k - 1 that is n or more
local function ones(n)
  local m = 0
  while m < n do m = m * 2 + 1 end
  return m
end

-- A formula as Lua. code(x) gives the expression, the bounds of its value, and
-- whether the Lua number may differ from the value above its 32nd bit ("wide":
-- nothing to do until something looks at those bits). emit(line) adds a
-- statement before it. An error means the formula is not valid.
local function coder(emit)
  local strings, count = {}, 0
  local function name() count = count + 1 return "v" .. count end
  local function narrow(e, lo, hi, wide)
    if not wide then return e, lo, hi end
    return "((" .. e .. "+2147483648&4294967295)-2147483648)", LOW, TOP
  end
  local function bounded(e, lo, hi)
    if lo < LOW or hi > TOP then return e, LOW, TOP, true end
    return e, lo, hi, false
  end
  local code
  local function exact(x) return narrow(code(x)) end
  function code(x)
    local op = x[1]
    if op == "t" then return "t", 0, G.MASK, false end
    if op == "n" then return tostring(x[2]), x[2], x[2], false end
    if op == "s" then
      local i, lo, hi = exact(x[3])
      local w = x[2]
      if lo < 0 or hi >= #w then error("outside the melody", 0) end
      local s = "s" .. #strings + 1
      strings[#strings + 1] = w
      local a, b = 255, 0
      for k = 1, #w do a, b = math.min(a, w:byte(k)), math.max(b, w:byte(k)) end
      return s .. "[" .. i .. "]", a, b, false
    end
    if #x == 2 then
      local a, lo, hi, wide = code(x[2])
      if op == "~" then
        if wide then return "(~" .. a .. ")", LOW, TOP, true end
        return "(~" .. a .. ")", -hi - 1, -lo - 1, false
      end
      local e = "(-" .. a .. ")"
      if wide then return e, LOW, TOP, true end
      return bounded(e, -hi, -lo)
    end
    if op == "?" then
      local c = exact(x[2])
      local v = name()
      emit("local " .. v .. " if " .. c .. "~=0 then")
      local a, lo, hi, w1 = code(x[3])
      emit(v .. "=" .. a .. " else")
      local b, lo2, hi2, w2 = code(x[4])
      emit(v .. "=" .. b .. " end")
      return v, math.min(lo, lo2), math.max(hi, hi2), w1 or w2
    end
    if op == "/" or op == "%" then
      local a, lo, hi = exact(x[2])
      local b, blo, bhi = exact(x[3])
      if blo < 0 then error("a divisor below 0", 0) end
      if blo == 0 then
        local v = name()
        emit("local " .. v .. "=" .. b .. " if " .. v .. "==0 then goto none end")
        b = v
      end
      local d = math.max(1, blo)
      if op == "/" then
        if lo >= 0 then return "(" .. a .. "//" .. b .. ")", lo // math.max(1, bhi), hi // d, false end
        return "cdiv(" .. a .. "," .. b .. ")", -(-lo // d), math.max(0, hi) // d, false
      end
      local m = math.max(0, bhi - 1)
      if lo >= 0 then return "(" .. a .. "%" .. b .. ")", 0, math.min(hi, m), false end
      return "fmod(" .. a .. "," .. b .. ")", -m, m, false
    end
    if op == ">>" or op == "<<" then
      local b, blo, bhi = exact(x[3])
      if blo < 0 or bhi > 31 then error("a shift outside 0 to 31", 0) end
      if op == ">>" then
        local a, lo, hi = exact(x[2])
        if lo >= 0 then return "(" .. a .. ">>" .. b .. ")", lo >> bhi, hi >> blo, false end
        return "(" .. a .. "//(1<<" .. b .. "))", lo // (1 << blo), hi >= 0 and hi >> blo or hi // (1 << bhi), false
      end
      local a, lo, hi, wide = code(x[2])
      local e = "(" .. a .. "<<" .. b .. ")"
      if wide then return e, LOW, TOP, true end
      return bounded(e, lo < 0 and lo * (1 << bhi) or lo << blo, hi < 0 and hi * (1 << blo) or hi << bhi)
    end
    if op == "<" or op == ">" then
      local a = exact(x[2])
      local b = exact(x[3])
      return "(" .. a .. op .. b .. " and 1 or 0)", 0, 1, false
    end
    local a, lo, hi, w1 = code(x[2])
    local b, blo, bhi, w2 = code(x[3])
    local wide = w1 or w2
    if op == "&" then
      local e = "(" .. a .. "&" .. b .. ")"
      -- what a number of 0 or more keeps is below its own top bit
      local pa, pb = not w1 and lo >= 0, not w2 and blo >= 0
      if pa and pb then return e, 0, math.min(hi, bhi), false end
      if pa then return e, 0, hi, false end
      if pb then return e, 0, bhi, false end
      return e, LOW, TOP, wide
    end
    if op == "|" or op == "^" then
      local e = "(" .. a .. (op == "^" and "~" or "|") .. b .. ")"
      if wide or lo < 0 or blo < 0 then return e, LOW, TOP, wide end
      return e, op == "|" and math.max(lo, blo) or 0, ones(math.max(hi, bhi)), false
    end
    local e = "(" .. a .. op .. b .. ")"
    if wide then return e, LOW, TOP, true end
    if op == "+" then return bounded(e, lo + blo, hi + bhi) end
    if op == "-" then return bounded(e, lo - bhi, hi - blo) end
    if op == "*" then
      local p, q, r, s = lo * blo, lo * bhi, hi * blo, hi * bhi
      return bounded(e, math.min(p, q, r, s), math.max(p, q, r, s))
    end
    error("unknown " .. tostring(op), 0)
  end
  return code, strings
end

-- true when the formula is one the UGen and Lua agree on, for every t
function G.valid(x)
  return (pcall(coder(function() end), x))
end

local function cdiv(a, b) return a < 0 and -(-a // b) or a // b end

-- The formula as a function: fill(out, t, n, step) writes the bytes (0 to 255)
-- at t, t + step... into out[1] to out[n], t turning round the life. Where the
-- formula has no value the UGen is silent, half way: 127.5.
function G.compile(x)
  local lines = {}
  local code, strings = coder(function(l) lines[#lines + 1] = l end)
  local ok, e = pcall(code, x)
  if not ok then return nil, e end
  local head = { "local cdiv,fmod,words=... " }
  for i in ipairs(strings) do head[#head + 1] = "local s" .. i .. "=words[" .. i .. "] " end
  local src = table.concat(head) .. "return function(out,t,n,step) step=step or 1 t=t&" .. G.MASK
    .. " for i=1,n do local v do " .. table.concat(lines, " ") .. " v=" .. e
    .. "&255 end ::none:: out[i]=v or 127.5 t=t+step&" .. G.MASK .. " end return out end"
  local words = {}
  for i, w in ipairs(strings) do
    words[i] = {}
    for k = 1, #w do words[i][k - 1] = w:byte(k) end
  end
  local f, err = load(src, "=formula")
  if not f then return nil, err end
  return f(cdiv, math.fmod, words)
end

-- The same formula, shorter: numbers worked out, x >> 5 >> 3 made x >> 8,
-- x & x made x. It gives the same bytes.
local function tidy(x)
  if leaf(x) then return x end
  for i = first(x), #x do x[i] = tidy(x[i]) end
  local op, a, b = x[1], x[2], x[3]
  if #x == 2 and a[1] == op and #a == 2 then return a[2] end
  if #x ~= 3 or op == "s" then return x end
  if op == "*" and b[1] == "n" and b[2] == 1 then return a end
  if b[1] == "n" and a[1] == "n" then
    local p, q, v = a[2], b[2], nil
    if op == "+" then v = p + q elseif op == "-" then v = p - q elseif op == "*" then v = p * q
    elseif op == "&" then v = p & q elseif op == "|" then v = p | q elseif op == "^" then v = p ~ q
    elseif op == ">>" and q < 32 then v = p >> q elseif op == "<<" and q < 8 then v = p << q
    elseif op == "/" and q > 0 then v = p // q elseif op == "%" and q > 0 then v = p % q end
    if v and v >= 0 and v <= TOP then return { "n", v } end
    return x
  end
  if b[1] == "n" and a[1] == op and #a == 3 and a[3][1] == "n" then
    local p, q, v = a[3][2], b[2], nil
    if op == ">>" and p + q < 32 then v = p + q
    elseif op == "*" and p * q < 65536 then v = p * q
    elseif op == "&" then v = p & q elseif op == "|" then v = p | q elseif op == "^" then v = p ~ q end
    if v then return { op, a[2], { "n", v } } end
  end
  if (op == "&" or op == "|") and G.text(a) == G.text(b) then return a end
  return x
end
G.tidy = tidy

------------------------------------------------------------- mutations

local function pick(l) return l[math.random(#l)] end
local function chance(p) return math.random() < p end

-- what a number is there for: the shift of a >>, the mask of an &, the steps of
-- a melody, a divisor, or a plain number
local function role(parent, slot)
  if not parent then return "value" end
  local op = parent[1]
  if (op == ">>" or op == "<<") and slot == 3 then return "shift" end
  if (op == "/" or op == "%") and slot == 3 then return "divisor" end
  if op == "&" then return "mask" end
  return "value"
end

local function places(root, want)
  local l = {}
  walk(root, function(x, parent, slot)
    if want(x, parent, slot) then l[#l + 1] = { x, parent, slot } end
  end)
  return l
end

local function replace(root, place, with)
  if not place[2] then return with end
  place[2][place[3]] = with
  return root
end

-- time, slowed
local function slow(lo, hi) return { ">>", { "t" }, { "n", math.random(lo, hi) } } end
-- a place that takes a new part: not inside a melody's index or a shift, which
-- must stay small
local function open_place(x, parent, slot)
  if x[1] == "n" and role(parent, slot) ~= "value" then return false end
  return not (parent and ((parent[1] == "s" and slot == 3) or ((parent[1] == ">>" or parent[1] == "<<") and slot == 3)))
end

local COUSINS = {
  ["&"] = { "|", "^", "*" }, ["|"] = { "^", "+", "&" }, ["^"] = { "|", "&", "+" },
  ["+"] = { "|", "^", "-" }, ["-"] = { "+", "^" }, ["*"] = { "+", "&", "|" },
  ["/"] = { ">>", "%" }, ["%"] = { "&", "/" }, [">>"] = { ">>" }, ["<<"] = { "*" },
  ["<"] = { ">" }, [">"] = { "<" },
}
-- multipliers whose harmonics agree with the key note
local TIMES = { 2, 3, 4, 5, 6, 8, 9, 10, 12, 15, 16, 18, 20, 24 }

local M = {}

-- a rhythm or an octave twice as fast or as slow
function M.shift(root, r)
  local l = places(root, function(x, p, s) return x[1] == "n" and role(p, s) == "shift" end)
  if #l == 0 then return nil end
  local n = pick(l)[1]
  local d = chance(0.5 * r) and 2 or 1
  n[2] = math.max(1, math.min(15, n[2] + (chance(0.5) and d or -d)))
  return root
end

-- a number to its neighbour, its double, its half, another harmonic
function M.number(root)
  local l = places(root, function(x, p, s) return x[1] == "n" and role(p, s) ~= "shift" end)
  if #l == 0 then return nil end
  local place = pick(l)
  local n, v = place[1], place[1][2]
  if role(place[2], place[3]) == "mask" then
    local k = math.random(4)
    if k == 1 then v = v * 2 + 1
    elseif k == 2 then v = v >> 1
    elseif k == 3 then v = v ~ (1 << math.random(0, 5))
    else v = v << 1 end
  elseif v > 300 then
    v = math.floor(v * pick({ 0.5, 0.75, 1.5, 2 }))
  else
    local k = math.random(4)
    if k == 1 then v = v + 1 elseif k == 2 then v = v - 1 elseif k == 3 then v = v * 2 else v = pick(TIMES) end
  end
  n[2] = math.max(1, math.min(1 << 24, v))
  return root
end

-- a melody: a letter to its neighbour, two letters exchanged, the whole turned
-- by one, or twice as long with a variation
function M.melody(root, r)
  local l = places(root, function(x) return x[1] == "s" end)
  if #l == 0 then return nil end
  local x = pick(l)[1]
  local w = { x[2]:byte(1, -1) }
  local scale = chance(r * 0.4) and G.MORE_LETTERS or G.LETTERS
  local function near(c)
    local at = 1
    for i, v in ipairs(scale) do if v <= c then at = i end end
    return scale[math.max(1, math.min(#scale, at + pick({ -2, -1, 1, 2 })))]
  end
  local k = math.random(5)
  if k <= 2 then
    local i = math.random(#w)
    w[i] = near(w[i])
  elseif k == 3 then
    local i, j = math.random(#w), math.random(#w)
    w[i], w[j] = w[j], w[i]
  elseif k == 4 then
    table.insert(w, 1, table.remove(w))
  else
    local i = x[3]
    if #w > 8 or not (i[1] == "&" and i[3][1] == "n" and i[3][2] == #w - 1) then return nil end
    for j = 1, #w do w[#w + 1] = w[j] end
    i[3][2] = #w - 1
    w[#w] = near(w[#w])
    w[math.random(#w // 2 + 1, #w)] = pick(scale)
  end
  x[2] = string.char(table.unpack(w))
  return root
end

-- an operator for its cousin
function M.operator(root)
  local l = places(root, function(x) return #x == 3 and COUSINS[x[1]] ~= nil end)
  if #l == 0 then return nil end
  local x = pick(l)[1]
  local to = pick(COUSINS[x[1]])
  if to == ">>" and x[1] == "/" then x[3] = { "n", math.random(1, 8) } end
  x[1] = to
  return root
end

-- a part wrapped in something of time
function M.wrap(root)
  local l = places(root, open_place)
  if #l == 0 then return nil end
  local place = pick(l)
  local x = place[1]
  local k = math.random(8)
  local y
  if k == 1 then y = { "&", x, slow(3, 12) }
  elseif k == 2 then y = { "*", x, { "&", slow(10, 14), { "n", pick({ 1, 3, 3, 5, 6, 7 }) } } }
  elseif k == 3 then y = { "^", x, slow(4, 13) }
  elseif k == 4 then y = { "|", x, slow(4, 13) }
  elseif k == 5 then y = { ">>", x, { "&", slow(10, 15), { "n", pick({ 1, 3 }) } } }
  elseif k == 6 then y = { "&", x, { ">>", { "~", { "t" } }, { "n", math.random(3, 6) } } }      -- it dies away, each beat or faster
  elseif k == 7 then
    local w = {}
    for i = 1, 4 do w[i] = string.char(pick(G.LETTERS)) end
    y = { ">>", { "*", x, { "s", table.concat(w), { "&", slow(11, 15), { "n", 3 } } } }, { "n", 6 } }
  else y = { "+", x, { "*", { "t" }, { "n", pick(TIMES) } } } end
  return replace(root, place, y)
end

-- a part gone: what held it keeps only its other side
function M.remove(root)
  local l = places(root, function(x, p, s) return #x >= 3 and x[1] ~= "s" and open_place(x, p, s) end)
  if #l == 0 then return nil end
  local place = pick(l)
  return replace(root, place, place[1][math.random(2, #place[1])])
end

-- a part copied over another
function M.copy(root)
  local from = places(root, function(x, p, s) return not leaf(x) end)
  local to = places(root, open_place)
  if #from == 0 or #to == 0 then return nil end
  return replace(root, pick(to), copy(pick(from)[1]))
end

-- t itself: faster, slower, or against a slower one
function M.time(root)
  local l = places(root, function(x, p, s)
    return x[1] == "t" and not (p and (p[1] == ">>" and s == 2))
  end)
  if #l == 0 then return nil end
  local k = math.random(3)
  local y
  if k == 1 then y = { "*", { "t" }, { "n", pick(TIMES) } }
  elseif k == 2 then y = { "^", { "t" }, slow(5, 12) }
  else y = { "+", { "t" }, slow(5, 10) } end
  return replace(root, pick(l), y)
end

-- A tune for one that has none: t is multiplied by the notes of a word. Melodies
-- are the first thing lost when parts are cut and copied; this gives them back.
function M.song(root)
  if #places(root, function(x) return x[1] == "s" end) > 0 then return nil end
  local l = places(root, function(x, p, s)
    return x[1] == "t" and not (p and ((p[1] == ">>" and s == 2) or p[1] == "~"))
  end)
  if #l == 0 then return nil end
  local w = {}
  local n = chance(0.4) and 8 or 4
  for i = 1, n do w[i] = string.char(pick(G.LETTERS)) end
  w[1] = pick({ "@", "@", "P", "`" })
  local song = { "s", table.concat(w), { "&", slow(n == 8 and 10 or 11, n == 8 and 13 or 15), { "n", n - 1 } } }
  return replace(root, pick(l), { ">>", { "*", { "t" }, song }, { "n", pick({ 5, 6, 6, 6, 7 }) } })
end

-- how often each comes, without and with much radiation
local OFTEN = {
  { "shift", 3, 1.5 }, { "number", 2.5, 1.5 }, { "melody", 3, 1 }, { "operator", 0.6, 1.6 },
  { "wrap", 0.3, 1.8 }, { "remove", 0.1, 1 }, { "copy", 0.05, 1 }, { "time", 0.2, 1 }, { "song", 0.6, 1.8 },
}
G.KINDS = M

local function fits(x)
  return G.size(x) <= G.MAX_NODES and G.valid(x) and #G.text(x) <= G.MAX_TEXT
end
G.fits = fits

-- a mutant of x. radiation (0 to 1): how many of its genes change, and how
-- deeply. Always a valid formula; x itself is left as it is.
function G.mutate(x, radiation)
  local n = 1
  while n < 5 and chance(radiation * 0.72) do n = n + 1 end
  local y, done = x, 0
  for _ = 1, 24 do
    local total, weights = 0, {}
    for i, o in ipairs(OFTEN) do
      weights[i] = o[2] + (o[3] - o[2]) * radiation
      total = total + weights[i]
    end
    local u, kind = math.random() * total, nil
    for i, o in ipairs(OFTEN) do
      u = u - weights[i]
      if u <= 0 then kind = o[1] break end
    end
    local z = M[kind or "shift"](copy(y), radiation)
    if z then z = tidy(z) end
    if z and fits(z) then
      y, done = z, done + 1
      if done == n then break end
    end
  end
  return y
end

-- A child of two: a part of b in the place of a part of a, or, where the two
-- are built alike, each gene from one or the other. nil when they do not mix.
function G.cross(a, b)
  if chance(0.5) then a, b = b, a end
  local y = copy(a)
  if chance(0.4) then
    -- down both at once, as far as they are the same
    local mixed = false
    local function down(x, z)
      if x[1] ~= z[1] then return end
      if x[1] == "n" or x[1] == "s" then
        if x[2] ~= z[2] and chance(0.5) then x[2], mixed = z[2], true end
      end
      if leaf(x) then return end
      for i = first(x), math.min(#x, #z) do
        if x[i][1] ~= z[i][1] then
          if chance(0.4) then x[i], mixed = copy(z[i]), true end
        else down(x[i], z[i]) end
      end
    end
    down(y, b)
    y = tidy(y)
    if mixed and fits(y) then return y end
    y = copy(a)
  end
  for _ = 1, 12 do
    -- the larger parts first: it is them one recognises
    local from = places(b, function(x) return not leaf(x) end)
    local to = places(y, open_place)
    if #from == 0 or #to == 0 then return nil end
    local p, q = pick(from), pick(to)
    local q2 = pick(to)
    if G.size(q2[1]) > G.size(q[1]) then q = q2 end
    local z
    if chance(0.25) and not leaf(b) then
      -- both whole, one under the other's hand
      z = { pick({ "&", "|", "^", "+" }), copy(a), copy(p[1]) }
    else
      local c = copy(y)
      local n, found = 0, nil
      walk(c, function(x, parent, slot)
        if open_place(x, parent, slot) then
          n = n + 1
          if to[n] == q then found = { x, parent, slot } end
        end
      end)
      z = replace(c, found, copy(p[1]))
    end
    z = tidy(z)
    if fits(z) then return z end
  end
  return nil
end

---------------------------------------------------------- a gene by hand

local FAMILY = { "&", "|", "^", "+", "-", "*", "/", "%", ">>", "<<", "<", ">" }

-- Turns one gene of layout()'s by d steps; a value that would not be valid is
-- passed over. True if something changed.
function G.turn(root, gene, d)
  local x = gene.node
  local dir = d > 0 and 1 or -1
  local old = { table.unpack(x) }
  local function ok() return fits(root) end
  for _ = 1, math.abs(d) do
    local before, moved = { table.unpack(x) }, false
    for _ = 1, 16 do
      if gene.kind == "number" then
        local shift = false
        walk(root, function(y, p, s) if y == x then shift = role(p, s) == "shift" end end)
        local v = x[2] + dir * math.max(1, x[2] // 32)
        if v < 1 or v > (shift and 15 or 1 << 24) then break end
        x[2] = math.tointeger(v)
      elseif gene.kind == "letter" then
        local c = x[2]:byte(gene.i)
        local at = 1
        for i, v in ipairs(G.MORE_LETTERS) do if v <= c then at = i end end
        at = at + dir
        if at < 1 or at > #G.MORE_LETTERS then break end
        x[2] = x[2]:sub(1, gene.i - 1) .. string.char(G.MORE_LETTERS[at]) .. x[2]:sub(gene.i + 1)
      else
        local at = 1
        for i, v in ipairs(FAMILY) do if v == x[1] then at = i end end
        x[1] = FAMILY[(at - 1 + dir) % #FAMILY + 1]
      end
      if ok() then moved = true break end
    end
    if not moved then for i = 1, #before do x[i] = before[i] end break end
  end
  for i = 1, #old do if old[i] ~= x[i] then return true end end
  return false
end

return G
