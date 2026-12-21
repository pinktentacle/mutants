-- mutants
-- eight creatures that sing
-- softly, bred by ear
--
-- E1 brood / tree / body / sky
-- E2 choose: you hear it
-- E3 radiation
-- K2 keep (two at most)
-- K3 breed those kept, or
--    the one chosen
-- K1+K2 sings on / silent
-- K1+K3 a generation back
-- K1+E1 tempo, +E2 rate,
--    +E3 level
-- tree: E2 E3 walk, K2
--    brings one back
-- body: E2 gene, E3 change
--    K2 held: E2 moment,
--    E3 loop
-- sky: E2 chords, calm,
--    space..., E3 change
--
-- grid, arc, knobs, faders
-- and midi: see README

engine.name = "Mutants"

local F = include("lib/family")
local G = include("lib/genome")
local S = include("lib/song")
local View = include("lib/view")
local Splash = include("lib/splash")
local Controllers = include("lib/controllers")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local DATA = _path.data .. "mutants/"
local STATE_VERSION = 2

local BEAT = 8192               -- t a beat, at rate 1
local STEP = G.LIFE // 32       -- a step of a song
local MOMENT = G.LIFE // 8      -- an eighth of a life: what a key jumps to
local GHOST = 9                 -- the engine's place for an ancestor heard in the tree

local floor = math.floor

local PAGES = { "brood", "tree", "body", "sky" }
local BROOD, TREE, BODY, SKY = 1, 2, 3, 4
local page = BROOD
local k1 = false
local k2 = nil                  -- on the body page: "held", or "used" once E2 or E3 turned under it
local quiet = true              -- nobody is heard before the opening is over

local stage = {}                -- [slot] the creature there
local chosen = 1
local kept = {}                 -- the slots of the parents to be, the oldest choice first
local sings = {}                -- [slot] it sings on when it is not the one chosen
local hushed = false            -- the chosen one was told to be silent
local off, lo, len = {}, {}, {} -- [slot] where its t is against the clock's, and its loop
local playing = {}              -- [slot] what it is singing: its voice and its formula
local at_step = {}              -- [slot] the step of its song it is on
local note = {}                 -- [slot] what it holds: { e, notes, from, to, at, v }
local chord = S.CLIMATES[1][1]  -- the one all the notes are taken from
local chord_at = 0              -- which of the round it is
local egg = {}                  -- [slot] { t0, c, open }: an egg since t0, c in it, hatched at open
local breeding = false
local hand = {}                 -- [slot] { t, sent, last }: a hand on its t
local ghost = nil               -- the ancestor heard
local at_gen, at_slot = 1, 1    -- the tree's walker
local gene = 1                  -- the body's
local edited = nil              -- a creature whose genes were just turned by hand
local sky_at = 1                -- what is chosen on the sky's page
local told = nil                -- { left, right, until }: a value being turned
local learned = false           -- it has been bred: no more hints

local function say(left, right, dur)
  told = { left, right or "", util.time() + (dur or 1.4) }
end

-- ------------------------------------------------------------------------
-- time

local function ratio(s) return F.ratio(stage[s].rate) end

-- where a creature is in its life
local function t_of(s, beats)
  if s == GHOST then return (beats or clock.get_beats()) * BEAT * F.ratio(ghost.rate) % G.LIFE end
  if hand[s] then return hand[s].t % G.LIFE end
  return lo[s] + ((beats or clock.get_beats()) * BEAT * ratio(s) + off[s] - lo[s]) % len[s]
end

local NOTES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }

-- ------------------------------------------------------------------------
-- the songs. Twenty-four times a beat each one that is heard is looked at: when
-- it has come to another step of its life, what is written there is sung.

local function who(i) if i == GHOST then return ghost end return stage[i] end
local function song_of(i) return F.song(who(i), params:get("calm") / 100) end

-- e: an entry of the song of i; steps: how long; quick: its attack no longer
-- than that
local function sing(i, e, steps, quick)
  local c = who(i)
  local v, rate = c.voice, F.ratio(c.rate)
  local now, taken = util.time(), {}
  for o, n in pairs(note) do
    if o ~= i and n.to > now then for _, m in ipairs(n.notes) do taken[#taken + 1] = m end end
  end
  local root, pure = params:get("root") - 1, params:get("tuning") == 1
  local notes = S.notes(e, v, rate, chord, root, taken)
  local hz = {}
  for k = 1, 3 do hz[k] = notes[k] and S.hz(notes[k], root, chord, pure) or 0 end
  local secs = steps * STEP / BEAT / rate * clock.get_beat_sec()
  if i < GHOST and hand[i] then secs = math.min(secs, 0.5) quick = 0.05 end
  local attack, release = S.times(v)
  attack = math.min(attack, quick or secs * 0.6)
  engine.note(i, v[1], hz[1], hz[2], hz[3], e.v, attack, release, v[2] / 9, secs)
  note[i] = { e = e, notes = notes, from = now, to = now + (S.voice(v).struck and math.min(secs, 1.5) or secs), v = e.v, fresh = true }
end

-- what it would be singing now, at once: one hears whom one has chosen
local function greet(i)
  local k = floor(t_of(i) / STEP) + 1
  local e, back = S.at(song_of(i), k)
  at_step[i] = k
  if not e then return end
  sing(i, e, math.max(e.n - back, math.min(e.n, 4)), 0.14)
end

local function hush(i, secs)
  engine.hush(i, secs)
  note[i] = nil
end

-- ------------------------------------------------------------------------
-- who is heard-- ------------------------------------------------------------------------
-- who is heard

local function is_kept(s) return kept[1] == s or kept[2] == s end

local function heard(s)
  if quiet then return false end
  return sings[s] or (s == chosen and not hushed and not ghost)
end

-- the engine made to do what is wanted of one slot
local function refresh(s, fade)
  local c = stage[s]
  if heard(s) then
    local sound = F.sound(c)
    if playing[s] ~= sound then
      if playing[s] then hush(s, fade or 0.5) end
      playing[s] = sound
      greet(s)
    end
  elseif playing[s] then
    hush(s, fade or 1.2)
    playing[s] = nil
  end
end

local function refresh_all(fade) for s = 1, 8 do refresh(s, fade) end end

local function send_fronts()
  for s = 1, 8 do engine.front(s, s == chosen and not ghost and 1 or 0) end
  engine.front(GHOST, 1)
end

-- an ancestor is heard in the place of the chosen one; nil: nobody
local function haunt(c)
  if ghost == c then return end
  if ghost then hush(GHOST, 0.6) end
  ghost = c
  if c then greet(GHOST) end
  send_fronts()
  refresh(chosen)
end

-- the chords go round: every so many beats, another
local LASTS = { 8, 16, 32, 64, 128 }
local function turn_chord(b)
  local round = S.CLIMATES[params:get("climate")]
  local n = floor(b / LASTS[params:get("chord_beats")]) % #round + 1
  if chord == round[n] then return end
  chord, chord_at = round[n], n
  -- what is held moves to the new chord
  local now = util.time()
  for i = 1, GHOST do
    local n = note[i]
    if n and who(i) and not S.voice(who(i).voice).struck and n.to - now > 0.5 then
      local rate = F.ratio(who(i).rate)
      note[i] = nil
      sing(i, n.e, (n.to - now) / clock.get_beat_sec() * BEAT * rate / STEP, 0.9)
    end
  end
end

local function sing_all()
  local b = floor(clock.get_beats() * 24 + 0.5) / 24
  turn_chord(b)
  for i = 1, GHOST do
    if i == GHOST and ghost or i < GHOST and playing[i] then
      local k = floor((t_of(i, b) + 1) / STEP) % 32 + 1
      if k ~= at_step[i] then
        at_step[i] = k
        local e = song_of(i)[k]
        -- a hand finds something everywhere
        if not e and i < GHOST and hand[i] then e = S.at(song_of(i), k) end
        if e then sing(i, e, e.n) end
      end
    end
  end
end

local function choose(s)
  s = (s - 1) % 8 + 1
  if ghost then
    haunt(nil)
    at_gen, at_slot = F.now, s
  end
  if s == chosen then return end
  local before = chosen
  chosen, hushed, gene = s, false, 1
  params:set("p_choose", s, true)
  refresh(before)
  refresh(s)
  send_fronts()
end

local function set_sings(s, on)
  params:set("sing_" .. s, on and 2 or 1)
end

-- K1+K2: what is heard falls silent, what is silent sings on
local function toggle_voice(s)
  if s == chosen and not sings[s] and not hushed then
    set_sings(s, true)
  elseif sings[s] then
    if s == chosen then hushed = true end
    set_sings(s, false)
  else
    set_sings(s, true)
  end
  if s == chosen then say(stage[s].name, sings[s] and "sings on" or "is silent") end
end

local function toggle_kept(s)
  if is_kept(s) then table.remove(kept, kept[1] == s and 1 or 2)
  else
    kept[#kept + 1] = s
    if #kept > 2 then table.remove(kept, 1) end
  end
end

-- ------------------------------------------------------------------------
-- the state, kept from one day to the next

local KEEP = { "radiation", "climate", "chord_beats", "root", "tuning", "calm", "space", "long", "shimmer", "echo", "tone", "warm", "width", "amp", "quantum", "keys_level" }

local function save()
  util.make_dir(DATA)
  local f = io.open(DATA .. "family.txt", "w")
  if f then
    f:write(F.write())
    f:close()
  end
  local t = { version = STATE_VERSION, chosen = chosen, kept1 = kept[1], kept2 = kept[2], learned = learned, params = {}, slots = {}, tempo = clock.get_tempo() }
  for _, id in ipairs(KEEP) do t.params[id] = params:get(id) end
  for s = 1, 8 do
    t.slots[s] = { sings = sings[s], level = params:get("level_" .. s), off = floor(off[s]), lo = lo[s], len = len[s] }
  end
  tab.save(t, DATA .. "state.data")
end

local function read_file(name)
  local f = io.open(name, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function whole(x, a, b, default)
  x = tonumber(x)
  if not x or x ~= x or x < a or x > b then return default end
  return floor(x)
end

-- the creatures of the generation on the stage, taken up one by one
local function take_stage()
  for s = 1, 8 do
    stage[s] = F.at(s)
    off[s], lo[s], len[s], egg[s], hand[s] = 0, 0, G.LIFE, nil, nil
    params:set("rate_" .. s, stage[s].rate, true)
  end
end

-- what sings at the very first: a band, and the one you breed first in front
local FIRST = { true, false, false, false, true, false, false, false }

local function load_all()
  local ok = F.read(read_file(DATA .. "family.txt"))
  if not ok then F.begin() end
  take_stage()
  for s = 1, 8 do sings[s] = FIRST[s] end
  chosen = 2
  local t = nil
  if ok and util.file_exists(DATA .. "state.data") then
    local fine, r = pcall(tab.load, DATA .. "state.data")
    if fine and type(r) == "table" then
      t = r
      -- what was set before there were voices is for another sound
      if r.version ~= STATE_VERSION then t.params, t.tempo = nil, nil end
    end
  end
  if t then
    chosen = whole(t.chosen, 1, 8, 1)
    for _, s in ipairs({ whole(t.kept1, 1, 8, 0), whole(t.kept2, 1, 8, 0) }) do
      if s > 0 and not is_kept(s) then kept[#kept + 1] = s end
    end
    learned = t.learned == true
    if type(t.slots) == "table" then
      for s = 1, 8 do
        local v = t.slots[s]
        if type(v) == "table" then
          sings[s] = v.sings == true
          off[s] = whole(v.off, 0, G.LIFE - 1, 0)
          local a, l = whole(v.lo, 0, G.LIFE - 1, 0), whole(v.len, MOMENT, G.LIFE, G.LIFE)
          if a % MOMENT == 0 and l % MOMENT == 0 and a + l <= G.LIFE then lo[s], len[s] = a, l end
        end
      end
    end
  end
  return t
end

-- ------------------------------------------------------------------------
-- breeding. The children are drawn in a coroutine, a few milliseconds at a
-- time; each hatches on the next sixteenth after it is ready, and only then
-- takes over from the one that was singing in its place.

local SLICE = 0.004

local function hatch(s)
  local e = egg[s]
  if not e or not e.c then return end
  stage[s] = e.c
  e.open = util.time()
  off[s], lo[s], len[s], hand[s] = 0, 0, G.LIFE, nil
  params:set("rate_" .. s, stage[s].rate, true)
  refresh(s)
end

local function breed(parents)
  if breeding then return end
  if not parents then parents = #kept > 0 and { kept[1], kept[2] } or { chosen } end
  if ghost then haunt(nil) end
  breeding, learned = true, true
  local t0 = util.time()
  local order = {}
  for k = 1, 8 do
    local s = (parents[1] + k - 1) % 8 + 1
    if s ~= parents[1] and s ~= parents[2] then
      egg[s] = { t0 = t0 + #order * 0.03 }
      order[#order + 1] = s
    end
  end
  -- one hears something new at once
  if chosen == parents[1] or chosen == parents[2] then choose(order[1]) end
  local failed = false
  clock.run(function()
    local slice = util.time()
    local function rest()
      if util.time() - slice > SLICE then
        clock.sleep(1 / 90)
        slice = util.time()
      end
    end
    local ok, e = pcall(F.breed, parents, params:get("radiation") / 100, rest, function(s, c)
      egg[s].c = c
      -- its body, while there is time
      View.prepare(c)
      rest()
    end)
    if not ok then
      print("mutants: breeding: " .. tostring(e))
      failed = true
    end
  end)
  clock.run(function()
    clock.sleep(0.12)
    for _, s in ipairs(order) do
      while not failed and not egg[s].c do clock.sleep(1 / 60) end
      if failed then break end
      clock.sync(1 / 4)
      hatch(s)
    end
    clock.sleep(0.02)
    while not failed and F.at(order[#order]) ~= stage[order[#order]] do clock.sleep(1 / 60) end
    if failed then take_stage() refresh_all() end
    breeding = false
    at_gen, at_slot = F.now, chosen
    save()
  end)
end

-- the generation before, with the choice that was made in it
local function back()
  if breeding then return end
  if F.now == 1 then say("these are the founders", "", 1.6) return end
  local g = F.gens[F.now]
  F.now = F.now - 1
  take_stage()
  kept = {}
  for s = 1, 8 do
    if stage[s].id == g.pa or stage[s].id == g.pb then kept[#kept + 1] = s end
  end
  at_gen, at_slot = F.now, chosen
  haunt(nil)
  refresh_all(0.08)
  say("back to generation " .. F.number(), "", 1.6)
end

-- an ancestor comes back to live among the eight, kept as a parent
local function bring_back(c)
  if breeding then return end
  for s = 1, 8 do
    if stage[s] == c then
      haunt(nil)
      choose(s)
      toggle_kept(s)
      return
    end
  end
  local s = chosen
  if is_kept(s) then
    s = 1
    while is_kept(s) do s = s + 1 end
  end
  F.slots()[s] = c.id
  stage[s] = c
  off[s], lo[s], len[s], hand[s] = 0, 0, G.LIFE, nil
  params:set("rate_" .. s, c.rate, true)
  haunt(nil)
  choose(s)
  refresh(s)
  toggle_kept(s)
  at_gen, at_slot = F.now, s
  say(c.name, "is back", 1.8)
end

-- ------------------------------------------------------------------------
-- moments, loops, and the hand on the record

-- The first moment and how many are played round: what is asked for, or what is.
-- One that lives its whole life has no first: where it is now.
local pending = {}              -- [slot] { a, n }: a jump that waits for its beat
local function loop_of(s)
  local w = pending[s]
  if w then return w[1], w[2] end
  if len[s] < G.LIFE then return lo[s] // MOMENT + 1, len[s] // MOMENT end
  return floor(t_of(s) / MOMENT) + 1, 8
end

-- Goes to moment a on the beat (the parameter "jumps on") and from there goes
-- round n moments, or its whole life.
local function jump(s, a, n)
  local w = { a, n or 8 }
  pending[s] = w
  clock.run(function()
    local q = ({ 1 / 4, 1 / 2, 1, 2, 4 })[params:get("quantum")]
    local now = clock.get_beats()
    local at = (now // q + 1) * q
    -- a little ahead: the engine makes its dip before the beat, not on it
    clock.sleep(math.max(0, (at - now) * clock.get_beat_sec() - 0.012))
    if pending[s] ~= w then return end
    pending[s] = nil
    if w[2] < 8 then lo[s], len[s] = (a - 1) * MOMENT, w[2] * MOMENT else lo[s], len[s] = 0, G.LIFE end
    off[s] = ((a - 1) * MOMENT - at * BEAT * ratio(s)) % len[s]
    at_step[s] = nil
  end)
end

local function show_loop(s)
  local a, n = loop_of(s)
  if n == 8 then say(stage[s].name, "moment " .. a)
  else say(stage[s].name, "loop " .. a .. (n > 1 and " to " .. a + n - 1 or "")) end
end

-- the first moment and the number of them, moved by the hand
local function move_loop(s, da, dn)
  local a, n = loop_of(s)
  n = util.clamp(n + dn, 1, 8)
  if n == 8 then a = da ~= 0 and (a + da - 1) % 8 + 1 or a
  else a = util.clamp(a + da, 1, 9 - n) end
  jump(s, a, n)
  show_loop(s)
end

local function scrub(s, d)
  local h = hand[s]
  if not h then
    h = { t = t_of(s) }
    hand[s] = h
  end
  h.t = (h.t + d) % G.LIFE
  h.last = util.time()
end

-- the record goes on from where the hand left it, put back on the sixteenth
local function let_go(s)
  local h = hand[s]
  hand[s] = nil
  if h.t < lo[s] or h.t >= lo[s] + len[s] then lo[s], len[s] = 0, G.LIFE end
  off[s] = 0
  local d = (h.t - t_of(s)) % len[s]
  off[s] = floor(d / (BEAT / 4) + 0.5) * (BEAT // 4) % len[s]
end

local function tend_hands()
  for s = 1, 8 do
    local h = hand[s]
    if h then
      if util.time() - h.last > 0.22 then let_go(s) end
    end
  end
end

-- ------------------------------------------------------------------------
-- the keyboard: the voice of the chosen creature, or of the ancestor heard

local down, pedal = {}, false

local function note_on(n, vel)
  local v = (ghost or stage[chosen]).voice
  local attack, release = S.times(v)
  engine.key_on(n, v[1], S.hz(n, params:get("root") - 1, chord, params:get("tuning") == 1), vel / 127, math.min(attack, 0.6), release, v[2] / 9)
  down[n] = true
end

local function note_off(n)
  if pedal then down[n] = "held" return end
  down[n] = nil
  engine.key_off(n)
end

local function set_pedal(on)
  pedal = on
  if on then return end
  for n, v in pairs(down) do
    if v == "held" then down[n] = nil; engine.key_off(n) end
  end
end

local function midi_event(data)
  local m = midi.to_msg(data)
  local ch = params:get("midi_ch")
  if ch > 1 and m.ch and m.ch ~= ch - 1 then return end
  if m.type == "note_on" then
    if m.vel == 0 then note_off(m.note) return end
    if skip_splash() then return end
    note_on(m.note, m.vel)
  elseif m.type == "note_off" then note_off(m.note)
  elseif m.type == "pitchbend" then engine.bend(2 ^ ((m.val - 8192) / 8192 * params:get("bend_range") / 12))
  elseif m.type == "cc" and m.cc == 1 then params:set("vibrato", m.val / 127 * 100)
  elseif m.type == "cc" and m.cc == 64 then set_pedal(m.val >= 64)
  elseif m.type == "cc" and (m.cc == 120 or m.cc == 123) then
    down, pedal = {}, false
    engine.keys_off()
  end
end

-- ------------------------------------------------------------------------
-- what is written for others to read

-- The brood and its ancestors as text. "js" is for the bytebeat players of the
-- web, where a letter of a melody needs .charCodeAt.
local function for_js(text)
  local n
  text = text:gsub('"%[', '".charCodeAt[')
  repeat text, n = text:gsub("charCodeAt(%b[])", function(x) return "charCodeAt(" .. x:sub(2, -2) .. ")" end) until n == 0
  return text
end

local function write_formulas()
  util.make_dir(DATA)
  local name = DATA .. "formulas-" .. os.date("%Y%m%d-%H%M%S") .. ".txt"
  local f = io.open(name, "w")
  if not f then say("could not write", "") return end
  f:write("mutants: a formula of t, whose low byte is a sample. As they are, they are bytebeats: t goes 8000 times a second there\n")
  for n = #F.gens, 1, -1 do
    f:write("\ngeneration ", F.number(n), n == F.now and ", on the stage" or "", "\n")
    for s, id in ipairs(F.gens[n].slots) do
      local c = F.all[id]
      if n == 1 or F.gens[n - 1].slots[s] ~= id then
        local pa, pb = c.pa and F.all[c.pa], c.pb and F.all[c.pb]
        f:write(string.format("  %-5s %-5s x%-4s %s", c.name, S.voice(c.voice).name, F.rate_text(c.rate), c.text))
        if c.text:find('"') then f:write("\n              js: ", for_js(c.text)) end
        if pa then f:write("   (", pa.name, pb and " and " .. pb.name or "", ")") end
        f:write("\n")
      end
    end
  end
  f:close()
  say("written to data/mutants", "", 2.5)
end

-- ------------------------------------------------------------------------
-- parameters

local function percent(id, name, default, f)
  params:add_control(id, name, controlspec.new(0, 100, "lin", 1, default, "%", 0.01))
  params:set_action(id, f)
end

local function trigger(id, name, f)
  params:add_binary(id, name, "trigger")
  params:set_action(id, f)
end

local function set_rate(s, i)
  local c = stage[s]
  if not c or c.rate == i then return end
  -- it stays where it is in its life
  local t = t_of(s)
  c.rate = i
  off[s] = (off[s] + floor((t - t_of(s)) / (BEAT / 4) + 0.5) * (BEAT // 4)) % len[s]
end

local function begin_again()
  if breeding then return end
  haunt(nil)
  F.begin()
  take_stage()
  kept, chosen, hushed, at_gen, at_slot = {}, 2, false, 1, 2
  for s = 1, 8 do params:set("sing_" .. s, FIRST[s] and 2 or 1) end
  send_fronts()
  refresh_all(0.1)
  say("the eight founders", "", 2)
end

local function add_params()
  params:add_separator("mutants_sep", "mutants")
  percent("radiation", "radiation", 35, function() end)
  params:add_option("quantum", "jumps on", { "a sixteenth", "an eighth", "a beat", "two beats", "a bar" }, 3)
  trigger("p_breed", "breed", function() breed() end)
  trigger("p_keep", "keep the chosen one", function() toggle_kept(chosen) end)
  trigger("p_back", "a generation back", function() back() end)
  params:add_number("p_choose", "the chosen one", 1, 8, 2)
  params:set_action("p_choose", function(v) choose(v) end)
  params:set_save("p_choose", false)

  params:add_number("p_from", "its moment", 1, 8, 1)
  params:set_action("p_from", function(a)
    if not quiet then local _, n = loop_of(chosen) jump(chosen, n < 8 and math.min(a, 9 - n) or a, n) end
  end)
  params:set_save("p_from", false)
  params:add_number("p_long", "moments in its loop", 1, 8, 8, function(p) return p:get() == 8 and "all" or tostring(p:get()) end)
  params:set_action("p_long", function(n)
    if not quiet then local a, was = loop_of(chosen) if n ~= was then jump(chosen, math.min(a, 9 - n), n) end end
  end)
  params:set_save("p_long", false)

  params:add_group("eight_levels", "levels", 8)
  for s = 1, 8 do percent("level_" .. s, "level " .. s, 80, function(v) engine.level(s, v / 100) end) end
  params:add_group("eight_rates", "rates", 8)
  local rates = {}
  for i = 1, #F.RATES do rates[i] = F.rate_text(i) end
  for s = 1, 8 do
    params:add_option("rate_" .. s, "rate " .. s, rates, F.ONE)
    params:set_action("rate_" .. s, function(i) set_rate(s, i) end)
  end
  params:add_group("eight_voices", "who sings on", 8)
  for s = 1, 8 do
    params:add_option("sing_" .. s, "voice " .. s, { "silent", "sings" }, 1)
    params:set_action("sing_" .. s, function(v)
      sings[s] = v == 2
      if sings[s] and s == chosen then hushed = false end
      if stage[s] then refresh(s) end
    end)
  end

  params:add_group("chords", "chords", 4)
  local climates = {}
  for i, c in ipairs(S.CLIMATES) do climates[i] = c.name end
  params:add_option("climate", "climate", climates, 1)
  params:add_option("chord_beats", "a chord lasts (beats)", LASTS, 2)
  params:add_option("root", "root", NOTES, 3)
  params:add_option("tuning", "tuning", { "pure", "equal" }, 1)

  params:add_group("sound", "sound", 9)
  percent("calm", "calm", 60, function() end)
  percent("space", "space", 55, function(v) engine.space(v / 100) end)
  params:add_control("long", "long", controlspec.new(1, 40, "exp", 0, 9, "s", 0.01))
  params:set_action("long", function(v) engine.long(v) end)
  percent("shimmer", "shimmer", 20, function(v) engine.shimmer(v / 100) end)
  percent("echo", "echo", 30, function(v) engine.echo(v / 100) end)
  params:add_control("tone", "tone", controlspec.new(400, 16000, "exp", 0, 6000, "Hz", 0.01))
  params:set_action("tone", function(v) engine.tone(v) end)
  percent("warm", "warmth", 35, function(v) engine.warm(v / 100) end)
  percent("width", "width", 60, function(v)
    for s = 1, 8 do engine.pan(s, (((s - 1) % 4) - 1.5) / 1.5 * v / 100) end
  end)
  percent("amp", "volume", 80, function(v) engine.amp((v / 80) ^ 2) end)

  params:add_group("keys", "keyboard", 5)
  params:add_option("midi_ch", "channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
  percent("keys_level", "level of the keys", 80, function(v) engine.keys_level(v / 100) end)
  percent("vibrato", "vibrato", 0, function(v) engine.vibrato(v / 100) end)
  params:set_save("vibrato", false)
  params:add_number("bend_range", "bend range", 1, 24, 2, function(p) return p:get() .. " st" end)
  trigger("panic", "all notes off", function() down, pedal = {}, false; engine.keys_off() end)

  Controllers.add_params()

  params:add_group("papers", "the family's papers", 2)
  trigger("p_write", "write the formulas", write_formulas)
  trigger("p_begin", "begin again", begin_again)

  -- a PSET has its own family beside it
  params.action_write = function(file)
    local f = io.open(file:gsub("%.pset$", "") .. ".family", "w")
    if f then f:write(F.write()) f:close() end
  end
  params.action_read = function(file)
    local s = read_file(file:gsub("%.pset$", "") .. ".family")
    if breeding or not s then return end
    if not F.read(s) then return end
    haunt(nil)
    take_stage()
    kept, hushed = {}, false
    at_gen, at_slot = F.now, chosen
    refresh_all(0.1)
  end
end

-- ------------------------------------------------------------------------
-- what the screen (lib/view.lua) and the controllers (lib/controllers.lua) see
-- and do

-- the sky's page: what is for everybody
local SKY_IDS = { "climate", "chord_beats", "root", "calm", "space", "long", "shimmer", "echo", "tone", "warm" }

local app = { F = F, G = G, S = S, View = View, MOMENT = MOMENT, STEP = STEP, SKY_IDS = SKY_IDS }

function app.page() return page end
function app.stage(s) return stage[s] end
function app.chosen() return chosen end
function app.kept(s) return is_kept(s) end
function app.sings(s) return sings[s] end
function app.heard(s) return heard(s) end
function app.egg(s) return egg[s] end
function app.breeding() return breeding end
function app.t_of(s) return t_of(s) end
function app.loop(s) return lo[s], len[s] end
function app.hand(s) return hand[s] ~= nil end
function app.loop_of(s) return loop_of(s) end
function app.pending(s) return pending[s] end
function app.k2() return k2 ~= nil end
function app.ghost() return ghost end
function app.ghost_t() return t_of(GHOST) end
-- the song of a slot, and what it holds: its notes, how loud, since when, until when
function app.song(s) return song_of(s) end
function app.note(s) return note[s] end
function app.chord() return chord, chord_at, #S.CLIMATES[params:get("climate")] end
function app.sky() return sky_at end
function app.walker() return at_gen, at_slot end
function app.gene() return gene end
function app.told() return told and util.time() < told[3] and told or nil end
function app.learned() return learned end
function app.k1() return k1 end
function app.notes_down() return next(down) ~= nil end
function app.opening() return splashing() and util.time() - splash_t0 or nil end
app.skip_splash = skip_splash
app.say = say

app.choose = choose
app.toggle_voice = toggle_voice
app.toggle_kept = toggle_kept
app.breed = breed
app.back = back
app.bring_back = bring_back
app.jump = jump
app.show_loop = show_loop
app.scrub = scrub
app.midi_event = midi_event
function app.keep_two(a, b) kept = { a, b } end

local function show_rate(s) say(stage[s].name, "rate " .. F.rate_text(stage[s].rate)) end
local function show_level(s) say(stage[s].name, string.format("level %d%%", floor(params:get("level_" .. s) + 0.5))) end
app.show_rate, app.show_level = show_rate, show_level
function app.show(id)
  local p = params:lookup_param(id)
  say(p.name, params:string(id))
end
-- an ancestor pointed at on a device: the tree is shown, for what is heard to be seen
function app.point(n, s)
  if page ~= TREE then page = TREE end
  app.walk(n, s)
end

-- the walker in the tree: what it is on is heard
function app.walk(n, s)
  at_gen = util.clamp(n, 1, #F.gens)
  at_slot = util.clamp(s, 1, 8)
  local c = F.at(at_slot, at_gen)
  local here = nil
  for i = 1, 8 do if stage[i] == c then here = i end end
  if here then
    haunt(nil)
    choose(here)
    -- one walks on from the line one is in
    at_slot = util.clamp(s, 1, 8)
  else haunt(c) end
end

local function set_page(p)
  if p == page then return end
  page = p
  if page == TREE then at_gen, at_slot = F.now, chosen
  else haunt(nil) end
  gene = 1
end
app.set_page = set_page

-- a gene turned by hand: the four of its voice, then those of its formula. The
-- sound follows at the next tick: listening to it again takes a few milliseconds
local function turn_gene(d)
  local c = stage[chosen]
  if breeding then return end
  if gene <= #S.GENES then
    if F.revoice(c, gene, d) then edited = c end
    return
  end
  local _, genes = G.layout(F.tree(c))
  local g = genes[gene - #S.GENES]
  if g and G.turn(F.tree(c), g, d) then
    F.rewrite(c)
    edited = c
  end
end

-- ------------------------------------------------------------------------
-- the norns' own controls

function enc(n, d)
  if skip_splash() then return end
  if k1 then
    if n == 1 then
      params:delta("clock_tempo", d)
      say("tempo", tostring(floor(clock.get_tempo() + 0.5)))
    elseif n == 2 then
      params:delta("rate_" .. chosen, d)
      show_rate(chosen)
    else
      params:delta("level_" .. chosen, d)
      show_level(chosen)
    end
    return
  end
  if n == 1 then set_page(util.clamp(page + d, 1, #PAGES)) return end
  if k2 then
    k2 = "used"
    if n == 2 then move_loop(chosen, d, 0) else move_loop(chosen, 0, d) end
    return
  end
  if page == BROOD then
    if n == 2 then choose(chosen + d)
    else
      params:delta("radiation", d)
      say("radiation", string.format("%d%%", floor(params:get("radiation") + 0.5)))
    end
  elseif page == TREE then
    if n == 2 then app.walk(at_gen, at_slot + d) else app.walk(at_gen + d, at_slot) end
  elseif page == SKY then
    if n == 2 then sky_at = util.clamp(sky_at + d, 1, #SKY_IDS)
    else
      local id = SKY_IDS[sky_at]
      params:delta(id, params:lookup_param(id).t == params.tOPTION and (d > 0 and 1 or -1) or d)
    end
  else
    if n == 2 then
      local _, genes = G.layout(F.tree(stage[chosen]))
      gene = util.clamp(gene + d, 1, #S.GENES + #genes)
    else turn_gene(d) end
  end
end

function key(n, z)
  if n == 1 then
    k1 = z == 1
    if z == 1 then skip_splash() end
    return
  end
  if z == 0 then
    -- on the body page K2 is also held to move the loop: it keeps when let go
    if n == 2 and k2 then
      if k2 == "held" then toggle_kept(chosen) end
      k2 = nil
    end
    return
  end
  if skip_splash() then return end
  if k1 then
    if n == 2 then toggle_voice(chosen) else back() end
  elseif n == 2 then
    if page == TREE then bring_back(F.at(at_slot, at_gen))
    elseif page == BODY then k2 = "held"
    else toggle_kept(chosen) end
  else
    -- what is heard is what is bred: an ancestor comes back for it
    if ghost and #kept == 0 then bring_back(ghost) end
    breed()
  end
end

function redraw()
  screen.clear()
  if splashing() then Splash.draw(util.time() - splash_t0)
  else View.draw() end
  screen.update()
end

-- ------------------------------------------------------------------------

-- the echo follows the tempo
local echo_sent = nil
local function engine_echo()
  local x = clock.get_beat_sec()
  while x > 4 do x = x / 2 end
  if x ~= echo_sent then engine.echo_time(x) echo_sent = x end
end

local complained = {}
local function safely(what, f, ...)
  local ok, e = pcall(f, ...)
  if not ok and not complained[what] then
    complained[what] = true
    print("mutants: " .. what .. ": " .. tostring(e))
  end
end

local function tick()
  tend_hands()
  engine_echo()
  if edited then
    local c = edited
    edited = nil
    if stage[chosen] == c then refresh(chosen, 0.4) end
  end
  -- an egg's shell is gone half a second after it opened
  for s = 1, 8 do
    local e = egg[s]
    if e and e.open and util.time() - e.open > 0.5 then egg[s] = nil end
  end
end

function init()
  splash_t0 = util.time()
  math.randomseed(floor(util.time() * 1000) % 2147483647)
  -- E1 and E2 choose, among few: no faster when turned fast
  norns.enc.accel(1, false)
  norns.enc.sens(1, 6)
  norns.enc.accel(2, false)
  norns.enc.sens(2, 4)
  local first = not util.file_exists(DATA .. "family.txt")
  add_params()
  local t = load_all()
  for s = 1, 8 do
    local v = t and type(t.slots) == "table" and type(t.slots[s]) == "table" and tonumber(t.slots[s].level)
    if v then params:set("level_" .. s, v, true) end
    params:set("sing_" .. s, sings[s] and 2 or 1, true)
  end
  if t and type(t.params) == "table" then
    for _, id in ipairs(KEEP) do
      local v = tonumber(t.params[id])
      if v then params:set(id, v, true) end
    end
  end
  params:set("p_choose", chosen, true)
  if params:get("clock_source") == 1 then
    params:set("clock_tempo", t and whole(t.tempo, 20, 300, 60) or 60)
  end
  View.start(app)
  Controllers.start(app)
  params:bang()
  at_gen, at_slot = F.now, chosen
  clock.run(function()
    while true do
      clock.sync(1 / 24)
      safely("song", sing_all)
    end
  end)
  clock.run(function()
    local n = 0
    while true do
      clock.sleep(1 / 30)
      n = n + 1
      if quiet and not splashing() then
        quiet = false
        send_fronts()
        turn_chord(clock.get_beats())
        refresh_all()
      end
      safely("tick", tick)
      safely("devices", Controllers.redraw)
      -- the screen half as often, once the opening has played
      if n % 2 == 0 or splashing() then safely("screen", redraw) end
    end
  end)
  if first then save() end
end

function cleanup()
  save()
end
