-- vector.lua: Vector Storm, a twin-stick
-- shooter made of light.
--
-- Shapes pour into the field. Shoot them
-- and they break into shards. Fly through
-- the shards to climb the spectrum: red,
-- orange, yellow, green, cyan, blue,
-- violet and white. Each band multiplies
-- your points and colours your shots, and
-- the higher bands shoot two and three
-- streams. Losing a ship drops you two
-- bands. A nova clears the field.
--
-- USB pad: left stick moves, right stick
-- fires, L or R is a nova, + pauses.
-- Keyboard: W A S D move, the arrows
-- fire, space is a nova, P pauses.
-- Controller: the stick moves and keys
-- 1 to 9 fire eight ways (5 aims at the
-- nearest shape). Left fire shoots ahead,
-- right fire or 0 is a nova, # pauses.
--
-- The best five scores are kept in
-- VECTOR.SAV, next to the script.

local M = {}  -- the game's parts, for the test script

local floor, abs, sqrt = math.floor, math.abs, math.sqrt
local sin, cos, atan = math.sin, math.cos, math.atan
local random, min, max = math.random, math.min, math.max
local cls, pset, line, rect, rectfill = cls, pset, line, rect, rectfill
local print, sprite, tone, noise = print, sprite, tone, noise

-- Lua 0.1.10 draws a shape in one call and fades a sound. On an
-- older Lua the same is done here, more slowly.
local lines = rawget(_G, "lines") or function(t, x, y, c, a, s)
  a, s = a or 0, s or 1
  local ca, sa = cos(a) * s, sin(a) * s
  local px, py, run = 0, 0, 0
  local i, n = 1, #t
  while i <= n + 1 do
    local v = t[i]
    if type(v) ~= "number" then
      if run == 1 then pset(px, py, c) end
      run, i = 0, i + 1
    else
      local u = t[i + 1]
      local qx = floor(x + v * ca - u * sa + 0.5)
      local qy = floor(y + v * sa + u * ca + 0.5)
      if run > 0 then line(px, py, qx, qy, c) end
      px, py, run, i = qx, qy, run + 1, i + 2
    end
  end
end
local volume = rawget(_G, "volume") or function(ch, v)
  if v <= 0 then
    if ch == 4 then noise(1, 0) else tone(ch, 440, 0) end
  end
end

-- ---- the field --------------------------------------------------
-- The play area is x 8 to 247 and y 12 to 187. The borders are in
-- 8-pixel runs of their own, so they never take a shape's colour.
local FX0, FX1, FY0, FY1 = 8, 247, 12, 187
local CX, CY = 128, 100
M.FIELD = {FX0, FX1, FY0, FY1}

local BAND_COL = {RED, DARK_YELLOW, YELLOW, LIGHT_GREEN, CYAN, BLUE,
  MAGENTA, WHITE}
local BAND_NAME = {"RED", "ORANGE", "YELLOW", "GREEN", "CYAN", "BLUE",
  "VIOLET", "WHITE"}
local SHARDS_PER_BAND = 10
local LIVES_AT = {20000, 60000, 120000, 200000}
M.BAND_COL, M.SHARDS_PER_BAND = BAND_COL, SHARDS_PER_BAND

-- ---- the shapes: points around 0, 0, pointing right ---------------
-- (small, so the field has room: about half what they first were)
local SQUARE = {-3, -3, 3, -3, 3, 3, -3, 3, -3, -3}
local DART = {3, 0, -3, -2, -1, 0, -3, 2, 3, 0}
local NEEDLE = {5, 0, 0, -2, -5, 0, 0, 2, 5, 0}
local STAR = {-3, -3, 3, 3, false, -3, 3, 3, -3, false,
  0, -1, 1, 0, 0, 1, -1, 0, 0, -1}
local SPARK = {-2, -2, 2, 2, false, -2, 2, 2, -2}
local HEX = {}
for i = 0, 6 do
  HEX[#HEX + 1] = floor(cos(i * math.pi / 3) * 4 + 0.5)
  HEX[#HEX + 1] = floor(sin(i * math.pi / 3) * 4 + 0.5)
end
local SHARD = {0, -1, 1, 0, 0, 1, -1, 0, 0, -1}
local LIFE_ICON = {3, 0, -2, -3, -2, 3, 3, 0}

-- The enemy kinds. r is the size for hits, pts the points (times the
-- band), sh the shards dropped.
local DRIFT, HUNT, DASH, SPLIT, MINI, BRUTE = 1, 2, 3, 4, 5, 6
local KIND = {
  [DRIFT] = {name = "DRIFTER", shape = SQUARE, col = LIGHT_GREEN, r = 3,
             pts = 25, sh = 1, hp = 1},
  [HUNT] = {name = "HUNTER", shape = DART, col = YELLOW, r = 3,
            pts = 50, sh = 1, hp = 1},
  [DASH] = {name = "LANCER", shape = NEEDLE, col = CYAN, r = 3,
            pts = 100, sh = 2, hp = 1},
  [SPLIT] = {name = "SPLITTER", shape = STAR, col = MAGENTA, r = 3.5,
             pts = 75, sh = 1, hp = 1},
  [MINI] = {name = "SPARK", shape = SPARK, col = MAGENTA, r = 2,
            pts = 25, sh = 1, hp = 1},
  [BRUTE] = {name = "BRUTE", shape = HEX, col = LIGHT_RED, r = 4.5,
             pts = 250, sh = 5, hp = 4},
}
M.KIND = KIND
M.DRIFT, M.HUNT, M.DASH, M.SPLIT, M.MINI, M.BRUTE =
  DRIFT, HUNT, DASH, SPLIT, MINI, BRUTE

-- ---- state --------------------------------------------------------
local P = {x = CX, y = CY, vx = 0, vy = 0, fx = 1, fy = 0, inv = 0,
           cool = 0, alive = true, dead_t = 0, lock = false, lx = 1, ly = 0}
local R = {}          -- the run: score, band, shards, ships, novas ...
local EN, BU, SH, PA, GH, POP = {}, {}, {}, {}, {}, {}
local scene = "title" -- title, play, pause, over
local scene_t = 0
local demo = true     -- the title's game plays itself
local shake = 0
local flash = 0       -- frames the top border shows white
local best = {}       -- the best five: {score, band}
local last_rank = 0   -- the new score's place on the table, or 0
local SAVE = "VECTOR.SAV"
-- VECTOR_BENCH = {level = 120, frames = 1200}, set before this script
-- runs, plays a game by itself at that level, with a ship that can't be
-- hit, and leaves its speed in the menu's note (for the speed tests)
local BENCH = rawget(_G, "VECTOR_BENCH")
M.P, M.EN, M.BU, M.SH, M.PA = P, EN, BU, SH, PA
M.state = function() return R end
M.best = best

-- ---- sound ------------------------------------------------------
-- Each voice plays one sound at a time, and a sound that matters
-- more takes a voice from one that matters less. Voice 4 is the
-- noise, which only fades (restarting it each frame would buzz).
local VOICE = {}
for v = 1, 4 do VOICE[v] = {p = 0, t = 0, f = 0, df = 0, v = 0, dv = 0} end
local function sfx(ch, prio, f, df, v, dv, frames)
  if demo then return end -- the title's own game plays silently
  local s = VOICE[ch]
  if s.t > 0 and s.p > prio then return end
  s.p, s.t, s.f, s.df, s.v, s.dv = prio, frames, f, df, v, dv
  if ch == 4 then noise(f, v) else tone(ch, f, v) end
end
local function sound_tick()
  for ch = 1, 4 do
    local s = VOICE[ch]
    if s.t > 0 then
      s.t = s.t - 1
      s.v = s.v + s.dv
      local v = floor(s.v + 0.5)
      if v < 0 then v = 0 elseif v > 15 then v = 15 end
      if s.t == 0 or v == 0 then
        s.t = 0
        if ch == 4 then noise(1, 0) else tone(ch, 440, 0) end
      elseif ch == 4 then
        volume(4, v)
      elseif s.df ~= 0 then
        s.f = s.f + s.df
        if s.f < 110 then s.f = 110 end
        tone(ch, s.f, v)
      else
        volume(ch, v)
      end
    end
  end
end
local heartbeat = 0
local function sound_off()
  for ch = 1, 4 do VOICE[ch].t = 0 end
  mute()
end

-- ---- the dotted field: dots that ripple ---------------------------
-- A dot sits on the last pixel of an 8-pixel run (x = 15, 31 ...), so
-- a shape in the same run always keeps its own colour. Dots only move
-- up and down, to stay on that pixel.
local GX, GY0, GD, GV = {}, {}, {}, {}
local DOTS = {}
local gcols, grows = 15, 11
local gactive = {}
for j = 0, grows - 1 do
  for i = 0, gcols - 1 do
    local k = #GX + 1
    GX[k], GY0[k], GD[k], GV[k] = 15 + 16 * i, 20 + 16 * j, 0, 0
    DOTS[#DOTS + 1] = GX[k]
    DOTS[#DOTS + 1] = GY0[k]
    DOTS[#DOTS + 1] = false
  end
end
local function ripple(ex, ey, power, reach)
  local i0, i1 = max(0, (ex - reach - 15) // 16), min(gcols - 1, (ex + reach - 15) // 16 + 1)
  local j0, j1 = max(0, (ey - reach - 20) // 16), min(grows - 1, (ey + reach - 20) // 16 + 1)
  for j = floor(j0), floor(j1) do
    for i = floor(i0), floor(i1) do
      local k = j * gcols + i + 1
      local dx, dy = GX[k] - ex, GY0[k] - ey
      local d = sqrt(dx * dx + dy * dy)
      if d < reach then
        local f = power * (1 - d / reach)
        GV[k] = GV[k] + (dy >= 0 and f or -f)
        gactive[k] = true
      end
    end
  end
end
local function ripple_tick()
  for k in pairs(gactive) do
    local v = GV[k] * 0.84 - GD[k] * 0.2
    local d = GD[k] + v
    if d > 7 then d = 7 elseif d < -7 then d = -7 end
    if abs(d) < 0.3 and abs(v) < 0.3 then
      d, v = 0, 0
      gactive[k] = nil
    end
    GD[k], GV[k] = d, v
    DOTS[3 * k - 1] = GY0[k] + floor(d + 0.5)
  end
end

-- ---- particles, ghosts and words ---------------------------------
local pcap = 28
local function burst(x, y, col, n, speed)
  for _ = 1, n do
    if #PA >= pcap then return end
    local a = random() * 6.2832
    local s = speed * (0.4 + random() * 0.8)
    PA[#PA + 1] = {x = x, y = y, vx = cos(a) * s, vy = sin(a) * s,
                   t = 12 + random(12), col = col}
  end
end
local function ghost(x, y, shape, a, col)
  if #GH >= 6 then table.remove(GH, 1) end
  GH[#GH + 1] = {x = x, y = y, shape = shape, a = a, col = col, t = 0}
end
local function popup(x, y, text, col)
  if #POP >= 4 then table.remove(POP, 1) end
  POP[#POP + 1] = {x = x, y = y, text = text, col = col, t = 0}
end

-- ---- the ship ------------------------------------------------------
-- The ship is two sprites, a white body and an outline in the band's
-- colour, turned to 16 directions when the script starts.
local SHIP = {4, 0, -3, -3, -1, 0, -3, 3, 4, 0}
local function make_ship_shapes()
  for d = 0, 15 do
    local a = d * math.pi / 8
    local ca, sa = cos(a), sin(a)
    local px = {}
    for i = 1, #SHIP, 2 do
      px[#px + 1] = SHIP[i] * ca - SHIP[i + 1] * sa + 7.5
      px[#px + 1] = SHIP[i] * sa + SHIP[i + 1] * ca + 7.5
    end
    local edge, body = {}, {}
    for y = 0, 15 do edge[y] = {}; body[y] = {} end
    -- the outline
    for i = 1, #px - 2, 2 do
      local x0, y0, x1, y1 = px[i], px[i + 1], px[i + 2], px[i + 3]
      local n = floor(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
      for s = 0, n do
        local x = floor(x0 + (x1 - x0) * s / n + 0.5)
        local y = floor(y0 + (y1 - y0) * s / n + 0.5)
        if x >= 0 and x < 16 and y >= 0 and y < 16 then edge[y][x] = true end
      end
    end
    -- the inside: pixel centres inside the polygon, less the outline
    for y = 0, 15 do
      for x = 0, 15 do
        local inside = false
        local j = #px - 1
        for i = 1, #px - 1, 2 do
          local xi, yi, xj, yj = px[i], px[i + 1], px[j], px[j + 1]
          if (yi > y) ~= (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi then
            inside = not inside
          end
          j = i
        end
        if inside and not edge[y][x] then body[y][x] = true end
      end
    end
    local re, rb = {}, {}
    for y = 0, 15 do
      local se, sb = {}, {}
      for x = 0, 15 do
        se[x + 1] = edge[y][x] and "#" or "."
        sb[x + 1] = body[y][x] and "#" or "."
      end
      re[y + 1], rb[y + 1] = table.concat(se), table.concat(sb)
    end
    shape(1 + d, re)
    shape(17 + d, rb)
  end
end

-- ---- the controls -----------------------------------------------
-- All the ways to play at once: a USB pad, a keyboard and the
-- console's controller. C is what they add up to this update.
local C = {mx = 0, my = 0, fire = false, fx = 0, fy = 0, auto = false,
           nova = false, pause = false, start = false}
M.C = C
local has_pad = pcall(pad, 1)
local has_keys = pcall(key, "w")
local prev = {}       -- buttons held last update, for presses
local function pressed(name, down)
  local was = prev[name]
  prev[name] = down
  return down and not was
end
local KEYPAD_AIM = {["1"] = {-1, -1}, ["2"] = {0, -1}, ["3"] = {1, -1},
  ["4"] = {-1, 0}, ["6"] = {1, 0}, ["7"] = {-1, 1}, ["8"] = {0, 1},
  ["9"] = {1, 1}}
local DEAD_MOVE, DEAD_AIM = 0.25, 0.35

local function read_controls()
  local mx, my, fx, fy = 0, 0, 0, 0
  local fire, auto = false, false
  local nova, pause, start = false, false, false
  local p = has_pad and pad(1) or nil
  -- the console's stick (and a pad's d-pad)
  if btn("left") then mx = mx - 1 end
  if btn("right") then mx = mx + 1 end
  if btn("up") then my = my - 1 end
  if btn("down") then my = my + 1 end
  -- the keyboard
  if has_keys then
    if key("a") then mx = mx - 1 end
    if key("d") then mx = mx + 1 end
    if key("w") then my = my - 1 end
    if key("s") then my = my + 1 end
    local kx = (key("right") and 1 or 0) - (key("left") and 1 or 0)
    local ky = (key("down") and 1 or 0) - (key("up") and 1 or 0)
    if kx ~= 0 or ky ~= 0 then fx, fy, fire = kx, ky, true end
    local space, enter = pressed("space", key("space")), pressed("return", key("return"))
    nova = nova or space
    pause = pause or enter or pressed("p", key("p"))
    start = start or space or enter
  end
  if mx > 1 then mx = 1 elseif mx < -1 then mx = -1 end
  if my > 1 then my = 1 elseif my < -1 then my = -1 end
  if mx ~= 0 and my ~= 0 then mx, my = mx * 0.7071, my * 0.7071 end
  -- the console's keypad: eight ways to fire, 5 aims by itself
  local k = keypad()
  -- a pad's Y is the keypad's # (and its + is in the simulator): one press, one pause
  local pad_hash = p and (p.west or p.plus)
  if pad_hash and k == "#" then k = nil end
  local aim = k and KEYPAD_AIM[k]
  if aim and not fire then fx, fy, fire = aim[1], aim[2], true end
  if k == "5" and not fire then auto, fire = true, true end
  local kp = keypadp()
  if kp == "0" then nova = true end
  if kp == "#" and not pad_hash then pause = true end
  -- the pad's sticks
  if p then
    local lx, ly = p.lx / 2048, -p.ly / 2048
    local m = sqrt(lx * lx + ly * ly)
    if m > DEAD_MOVE then
      local s = min(1, (m - DEAD_MOVE) / 0.55) / m
      mx, my = lx * s, ly * s
    end
    local rx, ry = p.rx / 2048, -p.ry / 2048
    local r = sqrt(rx * rx + ry * ry)
    if r > DEAD_AIM then fx, fy, fire, auto = rx / r, ry / r, true, false end
    local l, rr = pressed("pl", p.l), pressed("pr", p.r)
    local zl, zr = pressed("pzl", p.zl), pressed("pzr", p.zr)
    local plus = pressed("plus", p.plus)
    nova = nova or l or rr or zl or zr
    pause = pause or plus
    start = start or plus
  end
  -- the fire buttons: left shoots ahead and holds that way, right is a nova
  if btn("fire") and not fire then
    if not C.lock then C.lock = true; C.lfx, C.lfy = P.fx, P.fy end
    fx, fy, fire = C.lfx, C.lfy, true
  elseif not btn("fire") then
    C.lock = false
  end
  if btnp("fire2") then nova = true end
  start = start or btnp("fire") or btnp("fire2") or (kp ~= nil and kp ~= "#" and kp ~= "*")
  C.mx, C.my, C.fire, C.fx, C.fy, C.auto = mx, my, fire, fx, fy, auto
  C.nova, C.pause, C.start = nova, pause, start
  return C
end
M.read_controls = read_controls

-- ---- the run -------------------------------------------------------
local function clear_field()
  for i = #EN, 1, -1 do EN[i] = nil end
  for i = #BU, 1, -1 do BU[i] = nil end
  for i = #SH, 1, -1 do SH[i] = nil end
  for i = #PA, 1, -1 do PA[i] = nil end
  for i = #GH, 1, -1 do GH[i] = nil end
  for i = #POP, 1, -1 do POP[i] = nil end
end

local function new_run(is_demo)
  demo = is_demo
  R = {score = 0, band = 1, shards = 0, ships = 3, novas = 3, t = 0,
       spawn_t = 60, event_t = 30 * 60, kills = 0, life_i = 1, calm = 0,
       top_band = 1, most = 0}
  clear_field()
  P.x, P.y, P.fx, P.fy, P.inv, P.cool = CX, CY, 1, 0, 90, 0
  P.vx, P.vy = 0, 0
  P.alive, P.dead_t = true, 0
  shake, flash = 0, 0
end
M.new_run = new_run

-- how hard: seconds into the run
local function level() return R.t / 60 end
local function speed_factor() return 1 + min(0.8, level() / 250) end
-- (30 at most: each shape costs the console about half a millisecond a picture)
local function enemy_cap() return floor(min(30, 14 + level() / 6)) end
M.level, M.enemy_cap = level, enemy_cap

local function spawn(kind, x, y, wait)
  local k = KIND[kind]
  local e = {k = kind, x = x, y = y, vx = 0, vy = 0, a = random() * 6.28,
             hp = k.hp, t = 0, st = 0, sp = wait or 40, hit = 0, safe = 0}
  if kind == DRIFT then
    local a = random() * 6.2832
    e.vx, e.vy = cos(a) * 0.7, sin(a) * 0.7
  elseif kind == DASH then
    e.st, e.t = 0, 40 + random(40)
  end
  EN[#EN + 1] = e
  return e
end
M.spawn = spawn

-- a place at least `far` from the ship
local function spot(far, margin)
  margin = margin or 14
  for _ = 1, 12 do
    local x = random(FX0 + margin, FX1 - margin)
    local y = random(FY0 + margin, FY1 - margin)
    local dx, dy = x - P.x, y - P.y
    if dx * dx + dy * dy >= far * far then return x, y end
  end
  return P.x < CX and FX1 - margin or FX0 + margin, P.y < CY and FY1 - margin or FY0 + margin
end
M.spot = spot

local function pick_kind()
  local lv = level()
  local w = {5, lv >= 8 and 4 or 0, lv >= 25 and 2 or 0,
             lv >= 45 and 2 or 0, 0, lv >= 70 and 1 or 0}
  local total = 0
  for i = 1, 6 do total = total + w[i] end
  local r = random() * total
  for i = 1, 6 do
    r = r - w[i]
    if r < 0 then return i end
  end
  return DRIFT
end

local function spawn_tick()
  if not P.alive then return end
  if R.calm > 0 then R.calm = R.calm - 1 end
  R.spawn_t = R.spawn_t - 1
  local cap = enemy_cap()
  if R.spawn_t <= 0 then
    local lv = level()
    R.spawn_t = floor(max(16, 80 - lv * 0.6))
    local n = 1 + floor(min(2, lv / 60))
    if R.calm > 0 then n, R.spawn_t = 1, R.spawn_t * 2 end
    for _ = 1, n do
      if #EN >= cap then break end
      local x, y = spot(70)
      spawn(pick_kind(), x, y)
    end
    sfx(3, 1, 220, 8, 6, -0.3, 10)
  end
  R.event_t = R.event_t - 1
  if R.event_t <= 0 then
    local lv = level()
    R.event_t = floor(max(12, 22 - lv / 20) * 60)
    if lv > 60 and random(2) == 1 then
      -- a ring of drifters around the ship
      local n = min(10, cap + 6 - #EN)
      for i = 1, n do
        local a = i / n * 6.2832
        local x = min(FX1 - 8, max(FX0 + 8, P.x + cos(a) * 80))
        local y = min(FY1 - 8, max(FY0 + 8, P.y + sin(a) * 70))
        spawn(DRIFT, x, y, 70)
      end
    else
      -- a pack of hunters from the corner furthest from the ship
      local x = P.x < CX and FX1 - 12 or FX0 + 12
      local y = P.y < CY and FY1 - 12 or FY0 + 12
      local n = min(4 + floor(lv / 20), cap + 6 - #EN, 10)
      for i = 1, n do
        spawn(HUNT, x + random(-10, 10), y + random(-10, 10), 40 + i * 3)
      end
    end
    sfx(3, 3, 330, -6, 10, -0.2, 40)
  end
end

-- ---- scoring -------------------------------------------------------
local function add_score(n)
  R.score = R.score + n
  local at = LIVES_AT[R.life_i] or (200000 + (R.life_i - #LIVES_AT) * 100000)
  if R.score >= at then
    R.life_i = R.life_i + 1
    R.ships = R.ships + 1
    popup(P.x - 9, P.y - 16, "1UP", WHITE)
    sfx(2, 6, 660, 40, 12, -0.3, 30)
  end
end

local function band_up()
  if R.band >= 8 then return end
  R.band = R.band + 1
  if R.band > R.top_band then R.top_band = R.band end
  if R.band == 8 then R.novas = min(6, R.novas + 1) end
  flash = 10
  popup(P.x - 6, P.y - 18, "X" .. R.band, BAND_COL[R.band])
  sfx(2, 5, 440 + R.band * 60, 30, 13, -0.4, 24)
  ripple(P.x, P.y, 3, 60)
end
M.band_up = band_up

local function take_shard()
  R.shards = R.shards + 1
  if R.shards >= SHARDS_PER_BAND then
    R.shards = 0
    if R.band < 8 then band_up() else add_score(500) end
  end
  sfx(2, 2, 900 + R.shards * 70, 0, 7, -1, 4)
end
M.take_shard = take_shard

local function drop_shards(x, y, n, col)
  for _ = 1, n do
    if #SH >= 40 then table.remove(SH, 1) end
    local a = random() * 6.2832
    local s = 0.4 + random() * 1.1
    SH[#SH + 1] = {x = x, y = y, vx = cos(a) * s, vy = sin(a) * s,
                   t = 300, col = col}
  end
end

-- an enemy destroyed: points and shards when `scored`
local function kill(i, scored)
  local e = EN[i]
  local k = KIND[e.k]
  e.hp = 0
  EN[i] = EN[#EN]
  EN[#EN] = nil
  ghost(e.x, e.y, k.shape, e.a, k.col)
  burst(e.x, e.y, k.col, e.k == BRUTE and 12 or 6, 2.4)
  ripple(e.x, e.y, e.k == BRUTE and 4 or 2, e.k == BRUTE and 56 or 36)
  if scored then
    R.kills = R.kills + 1
    add_score(k.pts * R.band)
    drop_shards(e.x, e.y, k.sh, k.col)
    if e.k == SPLIT then
      for j = 0, 2 do
        local a = e.a + j * 2.094
        local m = spawn(MINI, e.x, e.y, 0)
        m.vx, m.vy, m.safe = cos(a) * 2, sin(a) * 2, 14
      end
    end
  end
  sfx(4, e.k == BRUTE and 4 or 2, e.k == BRUTE and 3 or 2, 0, 12, -1, 12)
  sfx(2, 1, 700, -50, 9, -0.8, 10)
  if e.k == BRUTE then shake = max(shake, 8) end
end
M.kill = kill

-- ---- the ship's guns ------------------------------------------------
local function shoot(fx, fy)
  local b = R.band
  local streams = b >= 6 and 3 or b >= 3 and 2 or 1
  local cap = 30
  local function one(dx, dy, ox, oy)
    if #BU >= cap then return end
    BU[#BU + 1] = {x = P.x + dx * 6 + ox, y = P.y + dy * 6 + oy,
                   dx = dx, dy = dy}
  end
  if streams == 1 then
    one(fx, fy, 0, 0)
  elseif streams == 2 then
    one(fx, fy, -fy * 3, fx * 3)
    one(fx, fy, fy * 3, -fx * 3)
  else
    local a = atan(fy, fx)
    one(fx, fy, 0, 0)
    one(cos(a - 0.16), sin(a - 0.16), 0, 0)
    one(cos(a + 0.16), sin(a + 0.16), 0, 0)
  end
  sfx(1, 1, 700 + b * 90 + random(40), -60, 6, -1, 3)
end

local function nearest_enemy(x, y)
  local best_e, best_d = nil, 1e9
  for i = 1, #EN do
    local e = EN[i]
    if e.sp <= 0 then
      local dx, dy = e.x - x, e.y - y
      local d = dx * dx + dy * dy
      if d < best_d then best_e, best_d = e, d end
    end
  end
  return best_e
end
M.nearest_enemy = nearest_enemy

-- ---- the ship lost, the nova -------------------------------------------
local function lose_ship()
  P.alive, P.dead_t = false, 0
  R.ships = R.ships - 1
  burst(P.x, P.y, WHITE, 16, 3.2)
  burst(P.x, P.y, BAND_COL[R.band], 12, 2)
  ripple(P.x, P.y, 6, 90)
  shake = 30
  for i = #EN, 1, -1 do kill(i, false) end
  for i = #BU, 1, -1 do BU[i] = nil end
  for i = #SH, 1, -1 do SH[i] = nil end
  R.band = max(1, R.band - 2)
  R.shards = 0
  sound_off()
  sfx(4, 9, 3, 0, 15, -0.25, 60)
  sfx(3, 9, 400, -6, 14, -0.22, 60)
end
M.lose_ship = lose_ship

local function nova()
  if R.novas <= 0 or not P.alive then return end
  R.novas = R.novas - 1
  for i = #EN, 1, -1 do
    local e = EN[i]
    if e.sp <= 0 then add_score(KIND[e.k].pts) end
    kill(i, false)
  end
  ripple(P.x, P.y, 7, 140)
  shake, flash = 18, 12
  P.inv = max(P.inv, 30)
  sfx(4, 8, 1, 0, 15, -0.35, 44)
  sfx(3, 8, 180, 12, 14, -0.3, 44)
end
M.nova = nova

-- ---- moving everything ---------------------------------------------------
-- The enemies sit in 32-pixel cells, so each shot is only checked
-- against the few near it.
local CELL = {}
local CELL_N = {}
for i = 1, 48 do CELL[i] = {}; CELL_N[i] = 0 end

local function move_enemies()
  local sf = speed_factor()
  local px, py = P.x, P.y
  for i = 1, 48 do CELL_N[i] = 0 end
  for i = #EN, 1, -1 do
    local e = EN[i]
    local k = e.k
    local r = KIND[k].r
    e.ox, e.oy = e.x, e.y           -- (where it was, for ship_hits)
    e.t = e.t + 1
    if e.hit > 0 then e.hit = e.hit - 1 end
    if e.safe > 0 then e.safe = e.safe - 1 end
    if e.sp > 0 then
      e.sp = e.sp - 1
      e.a = e.a + 0.15
    else
      if k == DRIFT then
        e.x, e.y = e.x + e.vx * sf, e.y + e.vy * sf
        e.a = e.a + 0.05
      elseif k == HUNT then
        local want = atan(py - e.y, px - e.x)
        local d = (want - e.a + 3.1416) % 6.2832 - 3.1416
        local turn = 0.055 + level() / 2000
        if d > turn then d = turn elseif d < -turn then d = -turn end
        e.a = e.a + d
        local s = 1.1 * sf
        e.x, e.y = e.x + cos(e.a) * s, e.y + sin(e.a) * s
      elseif k == DASH then
        if e.st == 0 then              -- drifting, slowly
          e.x, e.y = e.x + e.vx, e.y + e.vy
          e.vx, e.vy = e.vx * 0.95, e.vy * 0.95
          e.a = atan(py - e.y, px - e.x)
          e.t = e.t - 2
          if e.t <= 0 then e.st, e.t = 1, max(24, 50 - floor(level() / 6)) end
        elseif e.st == 1 then          -- aiming: it shivers
          e.a = atan(py - e.y, px - e.x)
          e.t = e.t - 2
          if e.t <= 0 then
            e.st = 2
            local s = 4.6 * sf
            e.vx, e.vy = cos(e.a) * s, sin(e.a) * s
            sfx(3, 2, 1200, -70, 8, -0.4, 14)
          end
        else                           -- the lunge
          e.x, e.y = e.x + e.vx, e.y + e.vy
          e.vx, e.vy = e.vx * 0.955, e.vy * 0.955
          if e.vx * e.vx + e.vy * e.vy < 0.25 then e.st, e.t = 0, 70 + random(50) end
        end
      elseif k == SPLIT then
        local dx, dy = px - e.x, py - e.y
        local d = sqrt(dx * dx + dy * dy) + 1
        local w = sin(e.t * 0.06) * 0.6
        e.x = e.x + (dx / d * 0.55 - dy / d * w) * sf
        e.y = e.y + (dy / d * 0.55 + dx / d * w) * sf
        e.a = e.a + 0.12
      elseif k == MINI then
        local dx, dy = px - e.x, py - e.y
        local d = sqrt(dx * dx + dy * dy) + 1
        e.vx = e.vx * 0.96 + (dx / d * 0.12 - dy / d * 0.07)
        e.vy = e.vy * 0.96 + (dy / d * 0.12 + dx / d * 0.07)
        local s = e.vx * e.vx + e.vy * e.vy
        if s > 3.6 then
          s = 1.9 / sqrt(s)
          e.vx, e.vy = e.vx * s, e.vy * s
        end
        e.x, e.y = e.x + e.vx * sf, e.y + e.vy * sf
        e.a = e.a + 0.25
      else                             -- BRUTE
        local dx, dy = px - e.x, py - e.y
        local d = sqrt(dx * dx + dy * dy) + 1
        e.x = e.x + dx / d * 0.42 * sf + e.vx
        e.y = e.y + dy / d * 0.42 * sf + e.vy
        e.vx, e.vy = e.vx * 0.85, e.vy * 0.85
        e.a = e.a + 0.02
      end
      -- the walls
      if e.x < FX0 + r then e.x = FX0 + r; e.vx = abs(e.vx)
      elseif e.x > FX1 - r then e.x = FX1 - r; e.vx = -abs(e.vx) end
      if e.y < FY0 + r then e.y = FY0 + r; e.vy = abs(e.vy)
      elseif e.y > FY1 - r then e.y = FY1 - r; e.vy = -abs(e.vy) end
      -- into its cell, for the shots
      local c = (floor(e.y) >> 5) * 8 + (floor(e.x) >> 5) + 1
      local n = CELL_N[c] + 1
      CELL_N[c] = n
      CELL[c][n] = e
    end
  end
end

-- a shot against the enemies in the cells it could touch
local function shot_hits(b)
  local x, y = b.x, b.y
  -- (and halfway back: a shot moves 5 pixels, more than a spark is wide)
  local hx, hy = x - b.dx * 2.5, y - b.dy * 2.5
  local cx0, cx1 = floor((x - 9) / 32), floor((x + 9) / 32)
  local cy0, cy1 = floor((y - 9) / 32), floor((y + 9) / 32)
  for cy = max(0, cy0), min(5, cy1) do
    for cx = max(0, cx0), min(7, cx1) do
      local c = cy * 8 + cx + 1
      local list = CELL[c]
      for n = 1, CELL_N[c] do
        local e = list[n]
        if e.hp > 0 then
          -- (half a pixel to spare: with the small shapes, runs last
          -- as long as they did with big ones)
          local r = KIND[e.k].r + 0.5
          if abs(e.x - x) < r and abs(e.y - y) < r
            or abs(e.x - hx) < r and abs(e.y - hy) < r then return e end
        end
      end
    end
  end
  return nil
end

local function move_shots()
  for i = #BU, 1, -1 do
    local b = BU[i]
    b.x, b.y = b.x + b.dx * 5, b.y + b.dy * 5
    local gone = b.x < FX0 or b.x > FX1 or b.y < FY0 or b.y > FY1
    if not gone then
      local e = shot_hits(b)
      if e then
        gone = true
        e.hp = e.hp - 1
        if e.hp <= 0 then
          for j = 1, #EN do
            if EN[j] == e then kill(j, true) break end
          end
        else
          e.hit = 4
          e.vx, e.vy = e.vx + b.dx * 1.6, e.vy + b.dy * 1.6
          sfx(3, 2, 160, 0, 10, -1.5, 6)
          burst(b.x, b.y, KIND[e.k].col, 2, 1.5)
        end
      end
    end
    if gone then
      BU[i] = BU[#BU]
      BU[#BU] = nil
    end
  end
end

-- The ship drifts. The stick is thrust: the ship gains speed towards
-- where it's pushed (a part push is less thrust), keeps going when it's
-- let go and slows to a stop. Pushing against the drift brakes hard, so
-- a dodge is still quick. In frames of 1/60 s:
--   top speed 1.9 pixels a frame, 90% of it after 21 frames
--   let go at top speed: half speed after 13, still after 59, 32 pixels
--   push the other way at top speed: stopped after 5, 90% back after 26
local TOP, GRIP, DRIFT_KEEP, BRAKE = 1.9, 0.895, 0.947, 0.85
local THRUST = TOP * (1 - GRIP)
M.SHIP_FEEL = {top = TOP, grip = GRIP, drift = DRIFT_KEEP, brake = BRAKE}

local function wall(p, v, lo, hi)
  -- hitting a wall stops the ship on that axis, with a small bounce
  if p < lo then p = lo elseif p > hi then p = hi else return p, v end
  if (p == lo) == (v < 0) then v = abs(v) > 0.5 and -v * 0.3 or 0 end
  return p, v
end

local function thrust(c)
  local ux, uy = c.mx, c.my
  local vx, vy = P.vx, P.vy
  if ux ~= 0 or uy ~= 0 then
    local m = sqrt(ux * ux + uy * uy)
    local along = (vx * ux + vy * uy) / m
    if along < 0 then
      -- (the part of the drift against the push goes quicker)
      local k = along * (1 - BRAKE) / m
      vx, vy = vx - ux * k, vy - uy * k
    end
    vx, vy = vx * GRIP + ux * THRUST, vy * GRIP + uy * THRUST
    -- exhaust: a few specks behind, in the ship's colour
    if m > 0.3 and R.t % 2 == 0 and #PA < pcap - 6 then
      local bx, by = -ux / m, -uy / m
      PA[#PA + 1] = {x = P.x + bx * 4, y = P.y + by * 4,
        vx = vx * 0.3 + bx * 0.6 + (random() - 0.5) * 0.4,
        vy = vy * 0.3 + by * 0.6 + (random() - 0.5) * 0.4,
        t = 6 + random(4), col = BAND_COL[R.band]}
    end
  else
    vx, vy = vx * DRIFT_KEEP, vy * DRIFT_KEEP
    if vx * vx + vy * vy < 0.0064 then vx, vy = 0, 0 end
  end
  P.x, P.vx = wall(P.x + vx, vx, FX0 + 4, FX1 - 4)
  P.y, P.vy = wall(P.y + vy, vy, FY0 + 4, FY1 - 4)
end

local function move_ship(c)
  if not P.alive then return end
  thrust(c)
  local fx, fy = c.fx, c.fy
  if c.auto then
    local e = nearest_enemy(P.x, P.y)
    if e then
      -- the nearest of the eight ways the keypad fires
      local a = floor(atan(e.y - P.y, e.x - P.x) / (math.pi / 4) + 0.5) * (math.pi / 4)
      fx, fy = cos(a), sin(a)
    else
      fx, fy = P.fx, P.fy
    end
  end
  if c.fire then
    local d = sqrt(fx * fx + fy * fy)
    if d > 0 then
      P.fx, P.fy = fx / d, fy / d
      if P.cool <= 0 then
        shoot(P.fx, P.fy)
        P.cool = 5
      end
    end
  elseif c.mx ~= 0 or c.my ~= 0 then
    local d = sqrt(c.mx * c.mx + c.my * c.my)
    P.fx, P.fy = c.mx / d, c.my / d
  end
  if P.cool > 0 then P.cool = P.cool - 1 end
  if P.inv > 0 then P.inv = P.inv - 1 end
end

local function ship_hits()
  if not P.alive or P.inv > 0 then return false end
  local px, py = P.x, P.y
  for i = 1, #EN do
    local e = EN[i]
    if e.sp <= 0 and e.safe <= 0 then
      local r = KIND[e.k].r - 1 + 1.5   -- (a pixel in, plus half the ship)
      local dx, dy = e.x - px, e.y - py
      if dx * dx + dy * dy < r * r then return true end
      -- a lancer's lunge moves further in a frame than the two are wide:
      -- the nearest point of the way it came
      local sx, sy = e.x - (e.ox or e.x), e.y - (e.oy or e.y)
      local l2 = sx * sx + sy * sy
      if l2 > 4 then
        local t = min(1, max(0, -(dx * sx + dy * sy) / l2 + 1))
        local qx, qy = dx - sx * (1 - t), dy - sy * (1 - t)
        if qx * qx + qy * qy < r * r then return true end
      end
    end
  end
  return false
end

M.ship_hits = ship_hits

local function move_shards()
  local px, py = P.x, P.y
  for i = #SH, 1, -1 do
    local s = SH[i]
    s.t = s.t - 1
    local dx, dy = px - s.x, py - s.y
    local d2 = dx * dx + dy * dy
    if P.alive and d2 < 49 then
      take_shard()
      s.t = 0
    elseif P.alive and d2 < 1600 then
      local d = sqrt(d2)
      s.vx, s.vy = s.vx * 0.9 + dx / d * 0.45, s.vy * 0.9 + dy / d * 0.45
    else
      s.vx, s.vy = s.vx * 0.95, s.vy * 0.95
    end
    s.x, s.y = s.x + s.vx, s.y + s.vy
    if s.x < FX0 + 2 or s.x > FX1 - 2 then s.vx = -s.vx; s.x = min(FX1 - 2, max(FX0 + 2, s.x)) end
    if s.y < FY0 + 2 or s.y > FY1 - 2 then s.vy = -s.vy; s.y = min(FY1 - 2, max(FY0 + 2, s.y)) end
    if s.t <= 0 then
      SH[i] = SH[#SH]
      SH[#SH] = nil
    end
  end
end

local function move_bits()
  for i = #PA, 1, -1 do
    local p = PA[i]
    p.x, p.y = p.x + p.vx, p.y + p.vy
    p.vx, p.vy = p.vx * 0.93, p.vy * 0.93
    p.t = p.t - 1
    if p.t <= 0 or p.x < FX0 or p.x > FX1 or p.y < FY0 or p.y > FY1 then
      PA[i] = PA[#PA]
      PA[#PA] = nil
    end
  end
  for i = #GH, 1, -1 do
    local g = GH[i]
    g.t = g.t + 1
    if g.t > 6 then table.remove(GH, i) end
  end
  for i = #POP, 1, -1 do
    local p = POP[i]
    p.t = p.t + 1
    if p.t > 45 then table.remove(POP, i) end
  end
end

-- the title's ship: away from what's near, towards shards, firing
-- at the nearest shape
local function demo_controls()
  local c = C
  local e = nearest_enemy(P.x, P.y)
  local mx, my = (CX - P.x) / 200, (CY - P.y) / 200
  for i = 1, #EN do
    local o = EN[i]
    local dx, dy = P.x - o.x, P.y - o.y
    local d2 = dx * dx + dy * dy + 1
    if d2 < 3600 then mx, my = mx + dx / d2 * 12, my + dy / d2 * 12 end
  end
  local s = SH[1]
  if s then
    local dx, dy = s.x - P.x, s.y - P.y
    local d = sqrt(dx * dx + dy * dy) + 1
    mx, my = mx + dx / d * 0.4, my + dy / d * 0.4
  end
  local m = sqrt(mx * mx + my * my)
  if m > 1 then mx, my = mx / m, my / m end
  -- (it steers against the drift: push = where to go, less how it moves)
  mx, my = mx * 2 - P.vx / TOP, my * 2 - P.vy / TOP
  m = sqrt(mx * mx + my * my)
  if m > 1 then mx, my = mx / m, my / m end
  c.mx, c.my = mx, my
  c.fire, c.auto, c.fx, c.fy = e ~= nil, true, 0, 0
  -- (the full-swarm speed test holds its fire until the field is full)
  if BENCH and BENCH.full and #EN < enemy_cap() - 2 then c.fire = false end
  c.nova = false
end

-- ---- saves --------------------------------------------------------------
local function load_best()
  for i = #best, 1, -1 do best[i] = nil end
  local ok, s = pcall(file.load, SAVE)
  if ok and type(s) == "string" then
    -- (the game was Prism Storm once: its saves load as they are)
    local v = s:match("^VECTOR 1\n") or s:match("^PRISM 1\n")
    if v then
      for sc, b in s:gmatch("(%d+) (%d+)\n") do
        if #best < 5 then best[#best + 1] = {tonumber(sc), tonumber(b)} end
      end
    end
  end
end
local function save_best()
  local t = {"VECTOR 1\n"}
  for i = 1, #best do t[#t + 1] = best[i][1] .. " " .. best[i][2] .. "\n" end
  pcall(file.save, SAVE, table.concat(t))
end
-- the run's score onto the table: its place, or 0
local function record(score, band)
  if score <= 0 then return 0 end
  local at = #best + 1
  for i = 1, #best do
    if score > best[i][1] then at = i break end
  end
  if at > 5 then return 0 end
  table.insert(best, at, {score, band})
  if #best > 5 then best[6] = nil end
  save_best()
  return at
end
M.load_best, M.save_best, M.record, M.SAVE = load_best, save_best, record, SAVE

-- ---- the scenes ------------------------------------------------------------
local function to_title()
  scene, scene_t = "title", 0
  new_run(true)
  sound_off()
end
local function to_play()
  scene, scene_t = "play", 0
  new_run(false)
  sound_off()
  sfx(2, 5, 330, 25, 12, -0.3, 30)
end
local function to_over()
  scene, scene_t = "over", 0
  last_rank = record(R.score, R.top_band)
  local b = best[1] and best[1][1] or R.score
  pcall(menu_note, "Vector Storm " .. R.score .. ", best " .. b)
end
M.to_title, M.to_play = to_title, to_play
M.scene = function() return scene end

-- the speed, for the pause screen: the last second's update and draw times
local perf = {u = 0, umax = 0, d = 0, dmax = 0, un = 0, dn = 0,
              shown = {0, 0, 0, 0}}
local function perf_roll()
  if perf.un >= 60 then
    perf.fps = rawget(_G, "fps") and fps() or 0
    perf.shown = {perf.u / perf.un * 1000, perf.umax * 1000,
                  perf.dn > 0 and perf.d / perf.dn * 1000 or 0, perf.dmax * 1000}
    perf.u, perf.umax, perf.d, perf.dmax, perf.un, perf.dn = 0, 0, 0, 0, 0, 0
  end
end
M.perf = perf

local function play_step(c)
  R.t = R.t + 1
  if P.alive then
    move_ship(c)
    if c.nova then nova() end
  else
    P.dead_t = P.dead_t + 1
    if P.dead_t >= 100 then
      if R.ships <= 0 then
        if demo then new_run(true) else to_over() end
        return
      end
      P.alive, P.x, P.y, P.inv = true, CX, CY, 120
      P.fx, P.fy, P.vx, P.vy = 1, 0, 0, 0
      -- a breather: fewer shapes for a few seconds, and a little easier
      R.calm, R.spawn_t = 360, 90
      R.t = max(0, R.t - 15 * 60)
      R.event_t = max(R.event_t, 12 * 60)
      ripple(CX, CY, 4, 60)
    end
  end
  spawn_tick()
  move_enemies()
  move_shots()
  if ship_hits() then lose_ship() end
  move_shards()
  move_bits()
  ripple_tick()
  if #EN > R.most then R.most = #EN end
  -- the heartbeat: quicker as it gets harder
  heartbeat = heartbeat - 1
  if heartbeat <= 0 and P.alive then
    heartbeat = floor(max(16, 44 - level() / 5))
    if not demo then sfx(3, 0, (R.t // 60) % 2 == 0 and 110 or 123, 0, 7, -1.2, 6) end
  end
end
M.play_step = play_step

-- ---- update ----------------------------------------------------------------
function update()
  local t0 = time()
  local timed = scene == "play"
  scene_t = scene_t + 1
  local c = read_controls()
  if scene == "title" then
    demo_controls()
    play_step(C)
    if scene_t > 20 and (c.start or c.pause) then to_play() end
  elseif scene == "play" and demo then
    demo_controls()
    play_step(C)
  elseif scene == "play" then
    if c.pause then
      scene, scene_t = "pause", 0
      sound_off()
    else
      play_step(c)
    end
  elseif scene == "pause" then
    if c.pause or (c.start and scene_t > 10) then scene = "play" end
  elseif scene == "over" then
    move_bits()
    ripple_tick()
    if scene_t > 60 and c.start then to_play()
    elseif scene_t > 600 then to_title() end
  end
  if shake > 0 then shake = shake - 1 end
  if flash > 0 then flash = flash - 1 end
  sound_tick()
  pcap = (rawget(_G, "fps") and fps() < 25 and frame() > 120) and 16 or 28
  if timed then
    local dt = time() - t0
    perf.u, perf.un = perf.u + dt, perf.un + 1
    if dt > perf.umax then perf.umax = dt end
    if BENCH and perf.un == 59 then
      local s = perf.shown
      menu_note(string.format("b%d e%d u%.1f/%.1f d%.1f/%.1f f%d",
        scene_t // 60, #EN, s[1], s[2], s[3], s[4], perf.fps or 0))
    end
    perf_roll()
    if BENCH and scene_t >= (BENCH.frames or 1200) then
      menu_note("end")
      BENCH = nil
    end
  end
end

-- ---- draw ------------------------------------------------------------------
local function draw_hud(oy)
  local col = BAND_COL[R.band]
  -- the border; the top takes the band's colour, white in a flash
  line(0, 10 + oy, 255, 10 + oy, flash > 0 and WHITE or col)
  line(7, 11 + oy, 7, 189 + oy, DARK_BLUE)
  line(248, 11 + oy, 248, 189 + oy, DARK_BLUE)
  line(7, 189 + oy, 248, 189 + oy, DARK_BLUE)
  if scene == "title" then return end
  print(string.format("%07d", R.score), 2, 1, WHITE)
  print("X" .. R.band, 52, 1, col)
  -- the spectrum: a bar for each band, in runs of 8 pixels
  for b = 1, 8 do
    local x = 72 + (b - 1) * 8
    if b < R.band then
      rectfill(x, 2, 6, 6, BAND_COL[b])
    elseif b == R.band then
      local h = 1 + floor(R.shards * 5 / SHARDS_PER_BAND)
      rectfill(x, 8 - h, 6, h, BAND_COL[b])
    else
      rect(x, 2, 6, 6, DARK_BLUE)
    end
  end
  for i = 1, min(6, R.ships) do lines(LIFE_ICON, 156 + i * 8, 4, WHITE) end
  for i = 1, min(6, R.novas) do rect(202 + i * 8, 2, 5, 5, MAGENTA) end
end

local function draw_field(oy)
  lines(DOTS, 0, oy, DARK_BLUE)
  -- shards: they blink in their last second
  for i = 1, #SH do
    local s = SH[i]
    if s.t > 60 or s.t % 8 < 5 then lines(SHARD, s.x, s.y + oy, s.col) end
  end
  -- the enemies
  for i = 1, #EN do
    local e = EN[i]
    local k = KIND[e.k]
    if e.sp > 0 then
      if e.sp % 6 < 4 then
        lines(k.shape, e.x, e.y + oy, k.col, e.a, 1.2 - e.sp / 50)
      end
    elseif e.k == BRUTE then
      local c = e.hit > 0 and WHITE or k.col
      lines(HEX, e.x, e.y + oy, c, e.a)
      lines(HEX, e.x, e.y + oy, c, -e.a, e.hp * 0.11)
    elseif e.k == DASH and e.st == 1 then
      lines(NEEDLE, e.x + (e.t % 4 < 2 and 1 or -1), e.y + oy,
            e.t % 8 < 4 and WHITE or k.col, e.a)
    else
      lines(k.shape, e.x, e.y + oy, e.hit > 0 and WHITE or k.col, e.a)
    end
  end
  for i = 1, #GH do
    local g = GH[i]
    lines(g.shape, g.x, g.y + oy, g.t < 3 and WHITE or g.col, g.a, 1 + g.t * 0.15)
  end
  for i = 1, #PA do
    local p = PA[i]
    line(p.x, p.y + oy, p.x - p.vx * 1.5, p.y - p.vy * 1.5 + oy, p.col)
  end
  local bc = BAND_COL[R.band]
  for i = 1, #BU do
    local b = BU[i]
    line(b.x, b.y + oy, b.x - b.dx * 2, b.y - b.dy * 2 + oy, bc)
  end
  for i = 1, #POP do
    local p = POP[i]
    print(p.text, p.x, p.y - p.t // 3 + oy, p.col)
  end
end

local function draw_ship(oy)
  -- (sprites cover the bitmap: the ship hides behind the title's and the pause's panels)
  local behind = (scene == "title" and P.x > 8 and P.x < 248 and P.y > 22 and P.y < 184)
    or (scene == "pause" and P.x > 32 and P.x < 224 and P.y > 44 and P.y < 146)
  if behind or not P.alive or (P.inv > 0 and P.inv % 8 < 3) then
    sprite(1); sprite(2)
    return
  end
  local d = floor(atan(P.fy, P.fx) / (math.pi / 8) + 0.5) % 16
  local x, y = floor(P.x) - 8, floor(P.y) - 8 + oy
  sprite(1, x, y, 17 + d, WHITE)
  sprite(2, x, y, 1 + d, BAND_COL[R.band])
end

-- centred text
local function say(text, y, col, scale)
  scale = scale or 1
  print(text, 128 - #text * 3 * scale, y, col, scale)
end

local CONTROLS = {
  {"USB PAD", YELLOW},
  {"LEFT STICK MOVES, RIGHT STICK FIRES", WHITE},
  {"L OR R NOVA, + PAUSES", WHITE},
  {"KEYBOARD", YELLOW},
  {"W A S D MOVE, ARROWS FIRE", WHITE},
  {"SPACE NOVA, P PAUSES", WHITE},
  {"CONTROLLER", YELLOW},
  {"STICK MOVES, KEYS 1 TO 9 FIRE", WHITE},
  {"5 AIMS AT THE NEAREST SHAPE", WHITE},
  {"LEFT FIRE SHOOTS AHEAD", WHITE},
  {"RIGHT FIRE OR 0 NOVA, # PAUSES", WHITE},
  {"A NOVA CLEARS EVERY SHAPE", GRAY},
}

local function draw_title()
  rectfill(16, 30, 224, 146, BLACK)
  local page = (scene_t // 360) % 3
  local col = BAND_COL[(scene_t // 12) % 8 + 1]
  if page == 0 then
    print("VECTOR", 25, 42, WHITE, 3)
    print("STORM", 143, 42, col, 3)
    for b = 1, 8 do
      rectfill(64 + (b - 1) * 16, 76, 14, 6, BAND_COL[b])
    end
    say("DESTROY THE ENEMY SHIPS. COLLECT", 92, GRAY)
    say("THEIR SHARDS TO POWER UP YOUR SHIP.", 102, GRAY)
    say("EACH COLOR LEVEL ADVANCES THE", 112, GRAY)
    say("POINT MULTIPLIER.", 122, GRAY)
    if best[1] then say(string.format("BEST %07d", best[1][1]), 136, WHITE) end
  elseif page == 1 then
    for i, l in ipairs(CONTROLS) do
      print(l[1], 24, 28 + i * 9, l[2])
    end
  else
    say("BEST SCORES", 36, WHITE)
    for i = 1, 5 do
      local b = best[i]
      local s = b and string.format("%d  %07d  X%d", i, b[1], b[2]) or (i .. "  -------")
      print(s, 76, 40 + i * 10, b and BAND_COL[b[2]] or DARK_BLUE)
    end
    local x = 30
    for k = 1, 6 do
      if k ~= MINI then
        local kd = KIND[k]
        lines(kd.shape, x + 8, 125, kd.col, scene_t * 0.03)
        print(tostring(kd.pts), x, 132, GRAY)
        x = x + 40
      end
    end
  end
  if scene_t % 60 < 40 then say("PRESS FIRE", 152, YELLOW) end
end

local function draw_pause()
  rectfill(40, 52, 176, 86, BLACK)
  rect(40, 52, 176, 86, BAND_COL[R.band])
  say("PAUSED", 60, WHITE, 2)
  local s = perf.shown
  say(string.format("%d PICTURES A SECOND", perf.fps or 0), 82, GRAY)
  say(string.format("UPDATE %.1f MS, MOST %.1f", s[1], s[2]), 92, GRAY)
  say(string.format("DRAW %.1f MS, MOST %.1f", s[3], s[4]), 102, GRAY)
  say(string.format("%d SHAPES, MOST %d", #EN, R.most), 112, GRAY)
  say("PAUSE AGAIN TO PLAY", 126, YELLOW)
end

local function draw_over()
  rectfill(40, 56, 176, 76, BLACK)
  rect(40, 56, 176, 76, BAND_COL[R.band])
  say("GAME OVER", 64, WHITE, 2)
  say(string.format("%07d", R.score), 86, BAND_COL[R.top_band], 1)
  if last_rank == 1 then say("HIGH SCORE", 98, YELLOW)
  elseif last_rank > 1 then say("YOUR RANK: " .. last_rank, 98, YELLOW) end
  if scene_t > 60 and scene_t % 60 < 40 then say("PRESS FIRE TO START", 114, WHITE) end
end

function draw()
  local t0 = time()
  cls()
  local oy = 0
  if shake > 0 then oy = (shake % 4 < 2) and min(2, shake) or -min(2, shake) end
  draw_field(oy)
  draw_hud(oy)
  if scene == "title" then
    draw_title()
  elseif scene == "pause" then
    draw_pause()
  elseif scene == "over" then
    draw_over()
  end
  draw_ship(oy)
  if scene == "play" then
    local dt = time() - t0
    perf.d, perf.dn = perf.d + dt, perf.dn + 1
    if dt > perf.dmax then perf.dmax = dt end
  end
end

function init()
  make_ship_shapes()
  load_best()
  to_title()
  if BENCH then
    scene = "play"
    R.t = (BENCH.level or 120) * 60
    R.ships, R.novas, R.band = 99, 0, BENCH.band or 5
    P.inv = 1e9
    for _ = 1, BENCH.fill or 0 do
      local x, y = spot(60)
      spawn(pick_kind(), x, y, 1)
    end
  end
end

return M
