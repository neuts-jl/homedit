-- ============================================================
-- HOMEDIT_FILE - un plan de maison simplifié, en Lua (mots-clés anglais).
--   H.load(chemin)          -> plan (ou nil, message)
--   H.save(plan, chemin)    -> true (ou nil, message)
--   H.text(plan)            -> le texte Lua du plan
--   H.fromSh3d(chemin)      -> plan lu dans un fichier Sweet Home 3D
--   H.new()                 -> un plan vide
--   H.zones(plan)           -> les pièces calculées d'après les murs
--   H.zoneAt(Z, x, y)       -> numéro de la zone du point (nil : mur / dehors)
-- Format (unités : cm, angles : degrés) :
--   return {
--     name = "...", current = 1,
--     owner = "...", address = "...", cadastre = "AB 123",   -- (facultatifs)
--     north = 345,              -- (facultatif) le nord, en degrés depuis le haut du plan
--     roof = { shape = "multi", height = 250 },        -- (facultatif) le toit de la vue 3D
--     levels = {                                       -- du plus bas au plus haut
--       { name = "Rez-de-chaussée", elevation = 0, height = 250,   -- altitude du sol, hauteur des murs
--         walls = { { x1 =, y1 =, x2 =, y2 =, thickness = [] }, ... },   -- murs porteurs
--         partitions = { ... },                     -- les cloisons (comme walls ; facultatif)
--         openings = { { type = "window", x =, y =, width =, angle =, flip = false }, ... },
--         background = { file =, x =, y =, width =, height =, opacity =, angle =, hidden = },   -- (facultatif) l'image de fond
--         rooms = { { name = "Salon", x =, y = }, ... } },   -- un nom posé dans une zone fermée
--     },
--   }
-- (un ancien plan, sans levels : walls / openings / rooms / wallHeight
-- au premier niveau, lu comme le rez-de-chaussée)
-- Les pièces ne sont pas dessinées à la main : ce sont les zones que les
-- murs ferment ; une "room" ne fait que donner un nom à la zone où elle
-- est posée. La surface est calculée.
-- ============================================================
local H = {}

-- Types d'ouvertures : nom affiché, valeurs par défaut (cm) : largeur,
-- hauteur totale, hauteur de pose (allège), nombre de vantaux.
H.TYPES = {
  { id = "door",       name = "Porte",           width = 83,  height = 204, elevation = 0,  leaves = 1 },
  { id = "window",     name = "Fenêtre",         width = 120, height = 125, elevation = 95, leaves = 2 },
  { id = "entrance",   name = "Porte d'entrée",  width = 100, height = 215, elevation = 0,  leaves = 1 },
  { id = "garage",     name = "Porte de garage", width = 240, height = 200, elevation = 0,  leaves = 1 },
  { id = "frenchdoor", name = "Porte-fenêtre",   width = 180, height = 215, elevation = 0,  leaves = 2 },
  { id = "passage",    name = "Ouverture",       width = 90,  height = 204, elevation = 0,  leaves = 1 },   -- sans porte
}
-- Les types qui peuvent être coulissants
H.SLIDABLE = { door = true, window = true, frenchdoor = true }
-- Les types qui peuvent être à bâti fixe (vitrage fixe : ni vantail ni débattement)
H.FIXABLE = { window = true }
H.TYPE = {}
for i, t in ipairs(H.TYPES) do t.index = i; H.TYPE[t.id] = t end
-- Tierce (partie fixe à côté du vantail d'une porte d'entrée)
H.SIDELIGHTS = { "none", "left", "right" }
H.SIDELIGHT_NAMES = { "Aucune", "À gauche", "À droite" }

-- Une nouvelle ouverture d'un type (valeurs par défaut).
function H.newOpening(ty, x, y, angle)
  local t = H.TYPE[ty] or H.TYPE.door
  return { type = t.id, x = x or 0, y = y or 0, width = t.width, height = t.height, elevation = t.elevation,
           angle = angle or 0, leaves = t.leaves, flipH = false, flipV = false, sliding = false, fixed = false,
           sidelight = "none", sidelightWidth = 35 }
end

-- Change le type d'une ouverture : hauteur, pose et vantaux du nouveau type.
function H.setType(o, ty)
  local t = H.TYPE[ty]
  if not t or o.type == ty then
    return
  end
  o.type, o.height, o.elevation, o.leaves = ty, t.height, t.elevation, t.leaves
  if not H.SLIDABLE[ty] then
    o.sliding = false
  end
  if not H.FIXABLE[ty] then
    o.fixed = false
  end
end

local function round(v) return math.floor((tonumber(v) or 0) + 0.5) end

-- Le toit (vue 3D). shape : "multi" (multipente, jusqu'au rez-de-chaussée),
-- "2" ou "4" pans ; height : la hauteur de la faîtière au-dessus des murs
-- du rez-de-chaussée (cm) ; tiles : la couleur des tuiles, "#RRGGBB" (les anciens plans :
-- "red" ou "black").
H.ROOFS = { "multi", "2", "4" }
H.TILES = { red = "#C4673F", black = "#4A4D55" }
H.ROOF = { shape = "multi", height = 250, tiles = H.TILES.red, thickness = 30, overhang = 30 }
-- Le nord : en degrés, dans le sens des aiguilles depuis le haut du plan
-- (nil : en haut).
function H.north(v)
  v = tonumber(v)
  if v and v == v and math.abs(v) < 1e6 then
    v = math.floor(v % 360 + 0.5) % 360
    if v ~= 0 then
      return v
    end
  end
end

function H.roof(shape, height, tiles, thickness, overhang)
  local r = { shape = H.ROOF.shape, height = math.max(50, math.min(1000, round(tonumber(height) or H.ROOF.height))), tiles = H.ROOF.tiles,
              thickness = math.max(0, math.min(100, round(tonumber(thickness) or H.ROOF.thickness))),
              overhang = math.max(0, math.min(200, round(tonumber(overhang) or H.ROOF.overhang))) }
  tiles = H.TILES[tiles] or tiles
  if H.hexColor(tiles) then
    r.tiles = tiles:upper()
  end
  for _, s in ipairs(H.ROOFS) do
    if s == shape then
      r.shape = s
    end
  end
  return r
end

-- ------------------------------------------------------------
-- Niveaux : cave, sous-sol, rez-de-chaussée, étages. Chaque niveau a
-- ses murs, ouvertures et pièces, l'altitude de son sol (cm, 0 : le
-- rez-de-chaussée) et la hauteur de ses murs. Le plan montre un niveau
-- à la fois : home.walls / openings / rooms / wallHeight sont ceux du
-- niveau courant (home.levels[home.current]).
-- ------------------------------------------------------------
H.FLOOR = 20                     -- l'épaisseur d'un plancher (cm), entre deux niveaux
-- Les noms et la hauteur de murs d'un nouveau plan (la langue de homedit
-- les change : langs/*.lua).
H.NAMES = { plan = "Nouveau plan", ground = "Rez-de-chaussée" }
H.HEIGHT = 250

function H.newLevel(name, elevation, height)
  return { name = name or H.NAMES.ground, elevation = round(elevation or 0), height = round(height or H.HEIGHT),
           walls = {}, openings = {}, rooms = {}, furniture = {} }
end

-- Range dans le niveau courant ce que montre le plan (sa hauteur de murs).
function H.syncLevel(home)
  local L = home.levels and home.levels[home.current]
  if not L or not home.walls then
    return
  end
  L.walls, L.openings, L.rooms, L.furniture = home.walls, home.openings, home.rooms, home.furniture or L.furniture
  L.height = round(home.wallHeight or L.height)
end

-- Rend le niveau i courant.
function H.useLevel(home, i)
  H.syncLevel(home)
  i = math.max(1, math.min(#home.levels, i or 1))
  local L = home.levels[i]
  home.current = i
  L.furniture = L.furniture or {}
  home.walls, home.openings, home.rooms, home.wallHeight = L.walls, L.openings, L.rooms, L.height
  home.furniture = L.furniture
end

-- Les niveaux du plus bas au plus haut (le courant reste le même).
function H.sortLevels(home)
  H.syncLevel(home)
  local cur = home.levels[home.current]
  table.sort(home.levels, function(a, b) return a.elevation < b.elevation end)
  for i, L in ipairs(home.levels) do
    if L == cur then
      home.current = i
    end
  end
  H.useLevel(home, home.current)
end

function H.new()
  local home = { name = H.NAMES.plan, levels = { H.newLevel(H.NAMES.ground, 0, H.HEIGHT) }, current = 1 }
  H.useLevel(home, 1)
  return home
end

-- Surface au format français : 12,35 m²
function H.m2(cm2) return (string.format("%.2f", cm2 / 10000):gsub("%.", ",")) .. " m²" end

-- ------------------------------------------------------------
-- Les zones fermées par les murs
-- Grille "compressée" : ses lignes passent par les faces des murs (exact
-- pour les murs droits ; tous les 5 cm autour d'un mur en biais). Une
-- case est un mur si son centre est dans un mur ; les autres cases sont
-- regroupées par voisinage ; celles qui touchent le bord sont dehors.
-- ------------------------------------------------------------
local function uniq(t)
  table.sort(t)
  local r = {}
  for _, v in ipairs(t) do
    if #r == 0 or v - r[#r] > 0.01 then
      r[#r + 1] = v
    end
  end
  return r
end

-- Indice de la case qui contient v (xs triés), ou nil.
local function find(xs, v)
  local lo, hi = 1, #xs - 1
  if v < xs[1] or v > xs[#xs] then
    return nil
  end
  while lo < hi do
    local mid = (lo + hi + 1) // 2
    if xs[mid] <= v then
      lo = mid
    else
      hi = mid - 1
    end
  end
  return lo
end

-- Les murs ne se touchent pas toujours exactement (quelques mm d'écart) :
-- les zones sont cherchées avec des murs plus épais de TOL de chaque côté
-- (et plus longs de TOL à chaque bout), puis chaque zone reprend ce
-- surplus jusqu'aux vraies faces des murs : la surface reste exacte.
H.TOL = 3
H.MIN_AREA = 10000               -- (cm²) une zone plus petite : un interstice entre des murs, pas une pièce

function H.zones(home)
  local walls = home.walls
  local Z = { count = 0, area = {}, center = {}, nx = 0, ny = 0, cell = {} }
  if #walls == 0 then
    return Z
  end
  local TOL = H.TOL
  local xs, ys = {}, {}
  local a, b, c, d = math.huge, math.huge, -math.huge, -math.huge
  for _, w in ipairs(walls) do
    local h = w.thickness / 2
    local bx1, bx2 = math.min(w.x1, w.x2) - h - TOL, math.max(w.x1, w.x2) + h + TOL
    local by1, by2 = math.min(w.y1, w.y2) - h - TOL, math.max(w.y1, w.y2) + h + TOL
    a, b, c, d = math.min(a, bx1), math.min(b, by1), math.max(c, bx2), math.max(d, by2)
    if w.y1 == w.y2 or w.x1 == w.x2 then
      local lo, hi = math.min(w.x1, w.x2), math.max(w.x1, w.x2)
      local lo2, hi2 = math.min(w.y1, w.y2), math.max(w.y1, w.y2)
      if w.y1 == w.y2 then
        lo2, hi2 = w.y1 - h, w.y1 + h
      else
        lo, hi = w.x1 - h, w.x1 + h
      end
      for _, v in ipairs({ lo, hi, lo - TOL, hi + TOL }) do xs[#xs + 1] = v end
      for _, v in ipairs({ lo2, hi2, lo2 - TOL, hi2 + TOL }) do ys[#ys + 1] = v end
    else
      for v = bx1, bx2, 5 do xs[#xs + 1] = v end
      for v = by1, by2, 5 do ys[#ys + 1] = v end
      xs[#xs + 1], ys[#ys + 1] = bx2, by2
    end
  end
  xs[#xs + 1], xs[#xs + 2], ys[#ys + 1], ys[#ys + 2] = a - 50, c + 50, b - 50, d + 50
  xs, ys = uniq(xs), uniq(ys)
  local nx, ny = #xs - 1, #ys - 1
  local cx, cy = {}, {}
  for i = 1, nx do cx[i] = (xs[i] + xs[i + 1]) / 2 end
  for j = 1, ny do cy[j] = (ys[j] + ys[j + 1]) / 2 end
  local function size(k)
    local i, j = (k - 1) % nx + 1, (k - 1) // nx + 1
    return (xs[i + 1] - xs[i]) * (ys[j + 1] - ys[j]), cx[i], cy[j]
  end

  -- les murs : cell = 0 (mur élargi) ; real = vraiment dans un mur
  local cell, real = {}, {}                         -- cell : 0 mur, -1 dehors, k zone k
  for _, w in ipairs(walls) do
    local h = w.thickness / 2
    local dx, dy = w.x2 - w.x1, w.y2 - w.y1
    local len = math.sqrt(dx * dx + dy * dy)
    local bx1, bx2 = math.min(w.x1, w.x2) - h - TOL, math.max(w.x1, w.x2) + h + TOL
    local by1, by2 = math.min(w.y1, w.y2) - h - TOL, math.max(w.y1, w.y2) + h + TOL
    local i1, i2 = find(xs, bx1) or 1, find(xs, bx2) or nx
    local j1, j2 = find(ys, by1) or 1, find(ys, by2) or ny
    for j = j1, j2 do
      for i = i1, i2 do
        local px, py = cx[i], cy[j]
        local along, perp                           -- position le long du mur, distance à son axe
        if len == 0 then
          along, perp = 0, math.sqrt((px - w.x1) ^ 2 + (py - w.y1) ^ 2)
        else
          along = ((px - w.x1) * dx + (py - w.y1) * dy) / len
          perp = math.abs((px - w.x1) * dy - (py - w.y1) * dx) / len
        end
        if along >= -TOL and along <= len + TOL and perp <= h + TOL then
          local k = (j - 1) * nx + i
          cell[k] = 0
          if along >= 0 and along <= len and perp <= h then
            real[k] = true
          end
        end
      end
    end
  end

  -- remplissage : le dehors (depuis le bord), puis chaque zone
  local stack = {}
  local function fill(start, id)
    local n = 1
    stack[1] = start
    cell[start] = id
    while n > 0 do
      local k = stack[n]
      n = n - 1
      local i, j = (k - 1) % nx + 1, (k - 1) // nx + 1
      if i > 1 and cell[k - 1] == nil then
        cell[k - 1] = id
        n = n + 1
        stack[n] = k - 1
      end
      if i < nx and cell[k + 1] == nil then
        cell[k + 1] = id
        n = n + 1
        stack[n] = k + 1
      end
      if j > 1 and cell[k - nx] == nil then
        cell[k - nx] = id
        n = n + 1
        stack[n] = k - nx
      end
      if j < ny and cell[k + nx] == nil then
        cell[k + nx] = id
        n = n + 1
        stack[n] = k + nx
      end
    end
  end
  for i = 1, nx do
    if cell[i] == nil then
      fill(i, -1)
    end
    local k = (ny - 1) * nx + i
    if cell[k] == nil then
      fill(k, -1)
    end
  end
  for j = 1, ny do
    local k = (j - 1) * nx + 1
    if cell[k] == nil then
      fill(k, -1)
    end
    if cell[k + nx - 1] == nil then
      fill(k + nx - 1, -1)
    end
  end
  local count = 0
  for k = 1, nx * ny do
    if cell[k] == nil then
      count = count + 1
      fill(k, count)
    end
  end

  -- chaque zone (et le dehors) reprend le surplus des murs élargis
  local queue, head = {}, 1
  for k = 1, nx * ny do
    if cell[k] ~= 0 then
      queue[#queue + 1] = k
    end
  end
  while head <= #queue do
    local k = queue[head]
    head = head + 1
    local id = cell[k]
    local i = (k - 1) % nx + 1
    local nb = { i > 1 and k - 1 or nil, i < nx and k + 1 or nil, k > nx and k - nx or nil,
                 k <= (ny - 1) * nx and k + nx or nil }
    for _, n in pairs(nb) do
      if cell[n] == 0 and not real[n] then
        cell[n] = id
        queue[#queue + 1] = n
      end
    end
  end

  -- surfaces, centres
  local sx, sy, big = {}, {}, {}
  for id = 1, count do Z.area[id], sx[id], sy[id] = 0, 0, 0 end
  for k = 1, nx * ny do
    local id = cell[k]
    if id > 0 then
      local s, px, py = size(k)
      Z.area[id], sx[id], sy[id] = Z.area[id] + s, sx[id] + px * s, sy[id] + py * s
      if not big[id] or s > big[id][1] then
        big[id] = { s, px, py }
      end
    end
  end
  Z.xs, Z.ys, Z.nx, Z.ny, Z.cell, Z.count = xs, ys, nx, ny, cell, count
  -- (une zone en L : son centre peut tomber dehors ; alors sa plus grande case)
  for id = 1, count do
    Z.center[id] = { sx[id] / Z.area[id], sy[id] / Z.area[id] }
    if H.zoneAt(Z, Z.center[id][1], Z.center[id][2]) ~= id then
      Z.center[id] = { big[id][2], big[id][3] }
    end
  end
  H.markNamed(Z, home.rooms)
  return Z
end

-- Une petite zone où un nom est posé (placard, chaudière...) est une pièce
-- aussi : à refaire quand les noms bougent (rapide, sans recalculer les zones).
function H.markNamed(Z, rooms)
  Z.named = {}
  if Z.nx > 0 then
    for _, rm in ipairs(rooms or {}) do
      local i, j = find(Z.xs, tonumber(rm.x) or 0), find(Z.ys, tonumber(rm.y) or 0)
      local id = i and j and Z.cell[(j - 1) * Z.nx + i]
      if id and id > 0 then
        Z.named[id] = true
      end
    end
  end
  Z.total = 0
  for id = 1, Z.count do
    if H.isRoom(Z, id) then
      Z.total = Z.total + Z.area[id]
    end
  end
end

-- La zone id est-elle une pièce (assez grande, ou nommée) ?
function H.isRoom(Z, id)
  return id ~= nil and id > 0 and (Z.area[id] >= H.MIN_AREA or (Z.named and Z.named[id]) == true)
end

function H.zoneAt(Z, x, y)
  if Z.nx == 0 then
    return nil
  end
  local i, j = find(Z.xs, x), find(Z.ys, y)
  if not i or not j then
    return nil
  end
  local id = Z.cell[(j - 1) * Z.nx + i]
  if H.isRoom(Z, id) then
    return id
  end
end

-- La case brute du point : -1 dehors, 0 mur, k zone k (même petite), nil hors grille.
function H.cellAt(Z, x, y)
  if Z.nx == 0 then
    return nil
  end
  local i, j = find(Z.xs, x), find(Z.ys, y)
  if not i or not j then
    return nil
  end
  return Z.cell[(j - 1) * Z.nx + i]
end

-- Surfaces des pièces nommées : { [indice de room] = cm², ... } ; deux
-- noms dans une même zone : la surface va au premier.
function H.roomAreas(home, Z)
  local r, seen = {}, {}
  for i, rm in ipairs(home.rooms) do
    local id = H.zoneAt(Z, rm.x, rm.y)
    if id and not seen[id] then
      r[i], seen[id] = Z.area[id], true
    end
  end
  return r, seen
end

-- Surface habitable : toutes les pièces, sauf celles dont le nom (le
-- premier de la zone) est marqué habitable = false.
function H.habitableArea(home, Z)
  local areas = H.roomAreas(home, Z)
  local s = Z.total or 0
  local out = {}                                  -- les zones non habitables
  for i, rm in ipairs(home.rooms) do
    if areas[i] and rm.habitable == false then
      s = s - areas[i]
      out[H.zoneAt(Z, rm.x, rm.y)] = true
    end
  end
  if Z.low then                                   -- (sous le toit : trop bas, pas habitable)
    for id = 1, Z.count do
      if not out[id] and H.isRoom(Z, id) then
        s = s - (Z.low[id] or 0)
      end
    end
  end
  return s
end

-- ------------------------------------------------------------
-- Joindre deux murs (« limiter ») : le mur a est rallongé ou raccourci
-- jusqu'au mur b.
--   (ax, ay), (bx, by) : les points cliqués sur a et sur b, du côté que
--   l'on garde (sans eux : le milieu du mur, le bout le plus proche bouge).
-- Le croisement des axes des deux murs tombe :
--   - dans b, loin de ses bouts : un T, a s'arrête contre la face de b
--     (b ne change pas) ;
--   - sinon : un coin, b aussi est rallongé / raccourci jusqu'au croisement,
--     et a passe jusqu'à la face extérieure de b (un coin plein, comme
--     deux murs dessinés bout à bout).
-- mode : "T" ou "corner" pour l'imposer (sans : choisi comme ci-dessus ;
-- deux murs qui se croisent en X : "corner" les raccourcit tous les deux).
-- Renvoie "T" ou "corner" ; ou nil et la raison : "parallel" (les murs ne
-- se croisent pas), "short" (il ne resterait rien du mur).
-- ------------------------------------------------------------
function H.join2walls(a, ax, ay, b, bx, by, mode)
  local adx, ady = a.x2 - a.x1, a.y2 - a.y1
  local bdx, bdy = b.x2 - b.x1, b.y2 - b.y1
  local la = math.sqrt(adx * adx + ady * ady)
  local lb = math.sqrt(bdx * bdx + bdy * bdy)
  if la == 0 or lb == 0 then
    return nil, "short"
  end
  local den = adx * bdy - ady * bdx
  local sin = math.abs(den) / (la * lb)
  if sin < 0.05 then      -- (moins de 3° : parallèles)
    return nil, "parallel"
  end
  -- le croisement des axes : a1 + t·(a2 - a1) = b1 + u·(b2 - b1)
  local ex, ey = b.x1 - a.x1, b.y1 - a.y1
  local t = (ex * bdy - ey * bdx) / den
  local u = (ex * ady - ey * adx) / den
  local ix, iy = a.x1 + t * adx, a.y1 + t * ady
  -- le côté gardé : celui du point cliqué par rapport au croisement
  local function param(w, dx, dy, l, px, py, i)
    if not px then      -- (le bout le plus proche bouge)
      return i < 0.5 and 1 or 0
    end
    return ((px - w.x1) * dx + (py - w.y1) * dy) / (l * l)
  end
  local ta = param(a, adx, ady, la, ax, ay, t)
  local tb = param(b, bdx, bdy, lb, bx, by, u)
  local moveA2 = ta < t                              -- true : le bout 2 de a bouge
  local moveB2 = tb < u
  -- ua : de la partie gardée de a vers le croisement
  local s = moveA2 and 1 or -1
  local uax, uay = adx / la * s, ady / la * s
  local function setEnd(w, second, x, y)
    x, y = math.floor(x + 0.5), math.floor(y + 0.5)
    local kx, ky = w.x1, w.y1
    if not second then
      kx, ky = w.x2, w.y2
    end
    if math.abs(x - kx) + math.abs(y - ky) < 1 then
      return false
    end
    return function()
      if second then
        w.x2, w.y2 = x, y
      else
        w.x1, w.y1 = x, y
      end
    end
  end
  local offA = (b.thickness / 2) / sin               -- du croisement à une face de b, le long de a
  local margin = (a.thickness / 2) / sin + 1         -- (a tient entier dans la longueur de b)
  if mode == "T" or (mode ~= "corner" and u * lb > margin and (1 - u) * lb > margin) then   -- un T
    local fa = setEnd(a, moveA2, ix - uax * offA, iy - uay * offA)
    if not fa then
      return nil, "short"
    end
    fa()
    return "T"
  end
  local fa = setEnd(a, moveA2, ix + uax * offA, iy + uay * offA)   -- un coin
  local fb = setEnd(b, moveB2, ix, iy)
  if not (fa and fb) then
    return nil, "short"
  end
  fa(); fb()
  return "corner"
end

-- ------------------------------------------------------------
-- Écriture / lecture
-- ------------------------------------------------------------
local function q(s) return string.format("%q", tostring(s or "")) end

-- "#RRGGBB" -> { r, g, b } (nil : pas une couleur)
function H.hexColor(s)
  local r, g, b = tostring(s or ""):match("^#(%x%x)(%x%x)(%x%x)$")
  if r then
    return { tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) }
  end
end

-- L'image de fond d'un niveau, en texte. dir : le dossier du plan (une image
-- de ce dossier est enregistrée par son nom seul : les deux se déplacent
-- ensemble). Les octets non ASCII du chemin sont écrits \ddd.
local function backgroundText(b, dir)
  local f = b.file:gsub("\\", "/")
  dir = dir and dir:gsub("\\", "/")
  if dir and dir ~= "" and f:sub(1, #dir):lower() == dir:lower() then
    f = f:sub(#dir + 1)
  end
  local s = q(f):gsub("[\128-\255]", function(c) return string.format("\\%03d", c:byte()) end)
  return string.format("background = { file = %s, x = %.2f, y = %.2f, width = %.3f, height = %.3f, opacity = %d%s%s },",
    s, b.x, b.y, b.width, b.height, round(b.opacity), b.angle and string.format(", angle = %.2f", b.angle) or "", b.hidden and ", hidden = true" or "")
end

-- opt (facultatif) : dir = le dossier du plan, noBackground = sans les images de fond.
function H.text(home, opt)
  opt = opt or {}
  H.syncLevel(home)
  local t = {}
  t[#t + 1] = "-- Simplified house plan (homedit). Units: cm, angles: degrees."
  t[#t + 1] = "-- Rooms are the areas closed by the walls: a room only names the area it lies in."
  t[#t + 1] = "-- Levels: elevation = height of the floor above the ground floor (negative: basement, cellar)."
  t[#t + 1] = "return {"
  t[#t + 1] = "  name = " .. q(home.name) .. ","
  if home.wallThickness then      -- (nouveaux murs)
    t[#t + 1] = "  wallThickness = " .. round(home.wallThickness) .. ","
  end
  if home.partitionThickness then
    t[#t + 1] = "  partitionThickness = " .. round(home.partitionThickness) .. ","
  end
  if (home.owner or "") ~= "" then
    t[#t + 1] = "  owner = " .. q(home.owner) .. ","
  end
  if (home.address or "") ~= "" then
    t[#t + 1] = "  address = " .. q(home.address) .. ","
  end
  if (home.cadastre or "") ~= "" then
    t[#t + 1] = "  cadastre = " .. q(home.cadastre) .. ","
  end
  if home.north then
    t[#t + 1] = "  north = " .. round(home.north) .. ","
  end
  if home.roof then
    t[#t + 1] = "  roof = { shape = " .. q(home.roof.shape) .. ", height = " .. round(home.roof.height) .. ", tiles = " .. q(home.roof.tiles) .. ", thickness = " .. round(home.roof.thickness) .. ", overhang = " .. round(home.roof.overhang or H.ROOF.overhang) .. " },"
  end
  if home.locked then     -- construction verrouillée (murs, ouvertures)
    t[#t + 1] = "  locked = true,"
  end
  t[#t + 1] = "  current = " .. (home.current or 1) .. ","
  t[#t + 1] = "  levels = {"
  for _, L in ipairs(home.levels) do
    t[#t + 1] = "    {"
    t[#t + 1] = "      name = " .. q(L.name) .. ", elevation = " .. round(L.elevation) .. ", height = " .. round(L.height) .. ","
    if L.background and not opt.noBackground then
      t[#t + 1] = "      " .. backgroundText(L.background, opt.dir)
    end
    H.levelText(L, t, "      ")
    t[#t + 1] = "    },"
  end
  t[#t + 1] = "  },"
  t[#t + 1] = "}"
  return table.concat(t, "\n") .. "\n"
end

-- Les murs, ouvertures et pièces d'un niveau, ajoutés aux lignes t.
function H.levelText(L, t, ind)
  local Z = H.zones(L)
  local areas = H.roomAreas(L, Z)
  -- les murs, puis les cloisons (des murs fins, à part dans le fichier)
  local parts = {}
  for _, w in ipairs(L.walls) do
    if w.partition then
      parts[#parts + 1] = w
    end
  end
  for _, list in ipairs({ { "walls", false }, { "partitions", true } }) do
    if not list[2] or #parts > 0 then
      t[#t + 1] = ind .. list[1] .. " = {"
      for _, w in ipairs(L.walls) do
        if (w.partition == true) == list[2] then
          t[#t + 1] = string.format(ind .. "  { x1 = %d, y1 = %d, x2 = %d, y2 = %d, thickness = %d },",
            round(w.x1), round(w.y1), round(w.x2), round(w.y2), round(w.thickness))
        end
      end
      t[#t + 1] = ind .. "},"
    end
  end
  t[#t + 1] = ind .. "openings = {"
  for _, o in ipairs(L.openings) do
    local s = string.format(ind .. "  { type = %q, x = %d, y = %d, angle = %d, width = %d, height = %d, elevation = %d, " ..
      "leaves = %d, flipH = %s, flipV = %s", o.type, round(o.x), round(o.y), round(o.angle) % 360, round(o.width),
      round(o.height), round(o.elevation), o.leaves, tostring(o.flipH == true), tostring(o.flipV == true))
    if o.sliding then
      s = s .. ", sliding = true"
    end
    if o.fixed then
      s = s .. ", fixed = true"
    end
    if o.sidelight ~= "none" then
      s = s .. string.format(", sidelight = %q, sidelightWidth = %d", o.sidelight, round(o.sidelightWidth))
    end
    t[#t + 1] = s .. " },"
  end
  t[#t + 1] = ind .. "},"
  t[#t + 1] = ind .. "rooms = {"
  for i, rm in ipairs(L.rooms) do
    t[#t + 1] = string.format(ind .. "  { name = %s, x = %d, y = %d%s },%s", q(rm.name), round(rm.x), round(rm.y),
      (H.hexColor(rm.color) and (", color = " .. q(rm.color)) or "") .. (rm.habitable == false and ", habitable = false" or ""),
      areas[i] and ("  -- " .. H.m2(areas[i])) or "")
  end
  t[#t + 1] = ind .. "},"
  if #(L.furniture or {}) > 0 then                 -- les objets posés (obj : "fichier/id" de la bibliothèque)
    t[#t + 1] = ind .. "furniture = {"
    for _, f in ipairs(L.furniture) do
      t[#t + 1] = string.format(ind .. "  { obj = %s, name = %s, x = %d, y = %d, angle = %d, width = %d, depth = %d%s },",
        q(f.obj), q(f.name), round(f.x), round(f.y), round(f.angle) % 360, round(f.width), round(f.depth),
        f.flipH and ", flipH = true" or "")
    end
    t[#t + 1] = ind .. "},"
  end
end

function H.save(home, path)
  local f, err = io.open(path, "wb")
  if not f then
    return nil, err
  end
  f:write(H.text(home, { dir = path:match("^(.*[/\\])") }))
  f:close()
  return true
end

-- Remet un plan lu en forme (champs manquants, types inconnus).
local function cleanLevel(p, L)
  local b = p.background
  if type(b) == "table" and type(b.file) == "string" and b.file ~= "" then
    local function n(v, d)
      v = tonumber(v)
      return v and v == v and math.abs(v) < 1e7 and v or d
    end
    L.background = { file = b.file, x = n(b.x, 0), y = n(b.y, 0), width = math.max(1, n(b.width, 1000)),
                     height = math.max(1, n(b.height, 1000)), opacity = math.max(10, math.min(100, round(n(b.opacity, 60)))),
                     hidden = b.hidden == true or nil }
    local a = 180 - (180 - n(b.angle, 0)) % 360                -- (de -180 à 180)
    L.background.angle = a ~= 0 and a or nil
  end
  for _, list in ipairs({ { p.walls, nil }, { p.partitions, true } }) do   -- les cloisons : des murs marqués
    for _, w in ipairs(type(list[1]) == "table" and list[1] or {}) do
      L.walls[#L.walls + 1] = { x1 = round(w.x1), y1 = round(w.y1), x2 = round(w.x2), y2 = round(w.y2),
                                thickness = math.max(1, round(w.thickness or (list[2] and 7 or 20))),
                                partition = list[2] or (w.partition == true or nil) }
    end
  end
  for _, o in ipairs(type(p.openings) == "table" and p.openings or {}) do
    local ty = H.TYPE[o.type] and o.type or "door"
    local n = H.newOpening(ty, round(o.x), round(o.y), round(o.angle or 0) % 360)
    n.width = math.max(10, round(o.width or n.width))
    n.height = math.max(10, round(o.height or n.height))
    n.elevation = math.max(0, round(o.elevation or n.elevation))
    n.leaves = math.max(1, math.min(4, round(o.leaves or n.leaves)))
    n.flipH = (o.flipH == true) or (o.flip == true)
    n.flipV = o.flipV == true
    n.fixed = o.fixed == true and H.FIXABLE[ty] == true
    n.sliding = o.sliding == true and H.SLIDABLE[ty] == true and not n.fixed
    if o.sidelight == "left" or o.sidelight == "right" then
      n.sidelight = o.sidelight
    end
    n.sidelightWidth = math.max(5, round(o.sidelightWidth or n.sidelightWidth))
    L.openings[#L.openings + 1] = n
  end
  for _, rm in ipairs(type(p.rooms) == "table" and p.rooms or {}) do
    L.rooms[#L.rooms + 1] = { name = tostring(rm.name or ""), x = round(rm.x), y = round(rm.y),
                              color = H.hexColor(rm.color) and rm.color:upper() or nil,
                              habitable = rm.habitable }
    if rm.habitable ~= false then   -- (habitable : par défaut)
      L.rooms[#L.rooms].habitable = nil
    end
  end
  for _, f in ipairs(type(p.furniture) == "table" and p.furniture or {}) do
    if type(f) == "table" then
      L.furniture[#L.furniture + 1] = { obj = tostring(f.obj or ""), name = tostring(f.name or f.obj or "Objet"),
        x = round(f.x), y = round(f.y), angle = round(f.angle or 0) % 360,
        width = math.max(1, round(f.width or 50)), depth = math.max(1, round(f.depth or 50)),
        flipH = f.flipH == true or nil }
    end
  end
  return L
end

local function clean(p)
  local home = { name = tostring(p.name or "Nouveau plan"), levels = {}, current = 1 }
  if tonumber(p.wallThickness) then
    home.wallThickness = math.max(1, round(p.wallThickness))
  end
  if tonumber(p.partitionThickness) then
    home.partitionThickness = math.max(1, round(p.partitionThickness))
  end
  if type(p.owner) == "string" and p.owner ~= "" then
    home.owner = p.owner
  end
  if type(p.address) == "string" and p.address ~= "" then
    home.address = p.address
  end
  if type(p.cadastre) == "string" and p.cadastre ~= "" then
    home.cadastre = p.cadastre
  end
  home.north = H.north(p.north)
  if type(p.roof) == "table" then
    home.roof = H.roof(p.roof.shape, p.roof.height, p.roof.tiles, p.roof.thickness, p.roof.overhang)
  end
  if p.locked == true then
    home.locked = true
  end
  if type(p.levels) == "table" and #p.levels > 0 then
    for i, lp in ipairs(p.levels) do
      if type(lp) == "table" then
        local L = H.newLevel(tostring(lp.name or ("Niveau " .. i)), tonumber(lp.elevation) or 0,
                             math.max(50, tonumber(lp.height) or 250))
        home.levels[#home.levels + 1] = cleanLevel(lp, L)
      end
    end
  end
  if #home.levels == 0 then                       -- un ancien plan : un seul niveau
    home.levels[1] = cleanLevel(p, H.newLevel(H.NAMES.ground, 0, tonumber(p.wallHeight) or 250))
  end
  H.useLevel(home, math.floor(tonumber(p.current) or 1))
  H.sortLevels(home)
  return home
end

function H.fromText(src, name)
  local chunk, err = load(src, "=" .. (name or "plan"), "t", {})
  if not chunk then
    return nil, err
  end
  local ok, p = pcall(chunk)
  if not ok then
    return nil, p
  end
  if type(p) ~= "table" then
    return nil, "le fichier ne renvoie pas une table"
  end
  return clean(p)
end

function H.load(path)
  local f, err = io.open(path, "rb")
  if not f then
    return nil, err
  end
  local src = f:read("a")
  f:close()
  local home, err2 = H.fromText(src, path:match("[^/\\]+$"))
  for _, L in ipairs(home and home.levels or {}) do       -- (une image du dossier du plan)
    local b = L.background
    if b and not b.file:match("^%a:") and not b.file:match("^[/\\]") then
      b.file = (path:match("^(.*[/\\])") or "") .. b.file
    end
  end
  return home, err2
end

-- ------------------------------------------------------------
-- Import Sweet Home 3D (.sh3d = une archive zip qui contient Home.xml)
-- ------------------------------------------------------------
local function attrs(s)
  local a = {}
  for k, _, v in s:gmatch("([%w_]+)%s*=%s*(['\"])(.-)%2") do
    a[k] = v:gsub("&apos;", "'"):gsub("&quot;", '"'):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
  end
  return a
end

-- Le type d'une ouverture d'après son nom / son catalogue / sa largeur.
local function kindOf(a)
  local s = ((a.catalogId or "") .. " " .. (a.name or "")):lower()
  local w = tonumber(a.width) or 0
  if s:find("garage") then
    return "garage"
  end
  if s:find("french") or s:find("patio") or s:find("porte%-fen") or s:find("porte fen")
     or s:find("baie") then
    return "frenchdoor"
  end
  if s:find("window") or s:find("fen") then
    return "window"
  end
  if s:find("entr") or s:find("front") or w >= 100 then
    return "entrance"
  end
  return "door"
end

-- Un point à l'intérieur d'un polygone (pour y poser le nom d'une pièce).
local function interiorPoint(pts)
  local a, cx, cy = 0, 0, 0
  for i = 1, #pts do
    local p, r = pts[i], pts[i % #pts + 1]
    local f = p[1] * r[2] - r[1] * p[2]
    a, cx, cy = a + f, cx + (p[1] + r[1]) * f, cy + (p[2] + r[2]) * f
  end
  local y = math.abs(a) > 1e-9 and cy / (3 * a) or pts[1][2]
  local x = math.abs(a) > 1e-9 and cx / (3 * a) or pts[1][1]
  -- la ligne horizontale à cette hauteur : le milieu du plus large intervalle intérieur
  local xs = {}
  for i = 1, #pts do
    local p, r = pts[i], pts[i % #pts + 1]
    if (p[2] > y) ~= (r[2] > y) then
      xs[#xs + 1] = p[1] + (y - p[2]) * (r[1] - p[1]) / (r[2] - p[2])
    end
  end
  table.sort(xs)
  local best, bw = x, -1
  for i = 1, #xs - 1, 2 do
    if xs[i] <= x and x <= xs[i + 1] then
      return x, y
    end
    if xs[i + 1] - xs[i] > bw then
      best, bw = (xs[i] + xs[i + 1]) / 2, xs[i + 1] - xs[i]
    end
  end
  return best, y
end

-- Plan d'après le texte de Home.xml.
function H.fromHomeXml(xml, name)
  local home = { name = name or "Nouveau plan", levels = {}, current = 1 }
  local head = xml:match("<home%s(.-)>")
  local wallHeight = head and round(tonumber(attrs(head).wallHeight) or 250) or 250
  -- les niveaux (<level id= name= elevation= height= />) ; sans niveau : un seul
  local byId, default = {}, nil
  for body in xml:gmatch("<level%s(.-)/?>") do
    local a = attrs(body)
    if a.id then
      local L = H.newLevel(a.name or ("Niveau " .. (#home.levels + 1)), tonumber(a.elevation) or 0,
                           tonumber(a.height) or wallHeight)
      home.levels[#home.levels + 1] = L
      byId[a.id] = L
    end
  end
  local function levelOf(a)
    if a.level and byId[a.level] then
      return byId[a.level]
    end
    if not default then
      default = home.levels[1]
      if not default then
        default = H.newLevel(H.NAMES.ground, 0, wallHeight)
        home.levels[1] = default
      end
    end
    return default
  end
  for tag, body in xml:gmatch("<(%w+)%s(.-)/?>") do
    local a = attrs(body)
    if tag == "wall" and a.xStart then
      local L = levelOf(a)
      L.walls[#L.walls + 1] = { x1 = round(a.xStart), y1 = round(a.yStart), x2 = round(a.xEnd),
                                y2 = round(a.yEnd), thickness = math.max(1, round(a.thickness or 20)) }
      if L.walls[#L.walls].thickness <= 10 then   -- (mur fin : une cloison)
        L.walls[#L.walls].partition = true
      end
    end
  end
  -- Les ouvertures, avec leurs vantaux (<sash .../>) s'il y en a
  local pos = 1
  while true do
    local s, e, attrsText, closed = xml:find("<doorOrWindow%s(.-)(/?)>", pos)
    if not s then
      break
    end
    local body = ""
    pos = e + 1
    if closed == "" then
      local s2, e2 = xml:find("</doorOrWindow>", pos, true)
      if s2 then
        body, pos = xml:sub(e + 1, s2 - 1), e2 + 1
      end
    end
    local a = attrs(attrsText)
    local o = H.newOpening(kindOf(a), round(a.x), round(a.y), round(math.deg(tonumber(a.angle) or 0)) % 360)
    o.width = round(a.width)
    if a.height then
      o.height = round(a.height)
    end
    o.elevation = round(a.elevation or 0)
    o.flipH = a.modelMirrored == "true"
    local sashes = {}
    for sb in body:gmatch("<sash%s(.-)/>") do sashes[#sashes + 1] = attrs(sb) end
    if #sashes > 0 then
      o.leaves = math.min(4, #sashes)
    end
    -- un seul vantail plus étroit que la baie d'une porte d'entrée : le reste est une tierce
    local sw = #sashes == 1 and tonumber(sashes[1].width) or 1
    if o.type == "entrance" and sw < 0.9 then
      o.sidelightWidth = round((1 - sw) * o.width)
      local hingeLeft = (tonumber(sashes[1].xAxis) or 0) < 0.5
      if o.flipH then
        hingeLeft = not hingeLeft
      end
      o.sidelight = hingeLeft and "right" or "left"
    end
    local L = levelOf(a)
    L.openings[#L.openings + 1] = o
  end
  for rhead, body in xml:gmatch("<room%s(.-)>(.-)</room>") do
    local a = attrs(rhead)
    local pts = {}
    for pb in body:gmatch("<point%s(.-)/>") do
      local pa = attrs(pb)
      pts[#pts + 1] = { tonumber(pa.x) or 0, tonumber(pa.y) or 0 }
    end
    if #pts >= 3 and (a.name or "") ~= "" then
      local x, y = interiorPoint(pts)
      local L = levelOf(a)
      L.rooms[#L.rooms + 1] = { name = a.name, x = round(x), y = round(y) }
    end
  end
  levelOf({})                                      -- (au moins un niveau)
  -- le niveau courant : le rez-de-chaussée (l'altitude la plus proche de 0)
  local cur = 1
  for i, L in ipairs(home.levels) do
    if math.abs(L.elevation) < math.abs(home.levels[cur].elevation) then
      cur = i
    end
  end
  H.useLevel(home, cur)
  H.sortLevels(home)
  return home
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function base64(s)
  local r = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    for k = 0, 3 do
      local j = (n >> (18 - 6 * k)) & 63
      r[#r + 1] = B64:sub(j + 1, j + 1)
    end
    if not b then
      r[#r - 1], r[#r] = "=", "="
    elseif not c then
      r[#r] = "="
    end
  end
  return table.concat(r)
end

-- Une chaîne (un chemin) pour une commande PowerShell passée par cmd : en
-- base64, donc sans aucun caractère que cmd ou PowerShell interpréterait.
-- (UTF-8 si le texte en est, sinon la page de codes de Windows)
function H.psString(s)
  local enc = utf8.len(s) and "UTF8" or "Default"
  return "[Text.Encoding]::" .. enc .. ".GetString([Convert]::FromBase64String('" .. base64(s) .. "'))"
end

-- Extrait Home.xml de l'archive (PowerShell / .NET), puis le lit.
function H.fromSh3d(path)
  local tmp = (os.getenv("TEMP") or ".") .. "\\homedit_" .. os.time() .. "_Home.xml"
  local cmd = "powershell -NoProfile -ExecutionPolicy Bypass -Command \"Add-Type -AssemblyName System.IO.Compression.FileSystem; "
    .. "$z = [IO.Compression.ZipFile]::OpenRead(" .. H.psString(path) .. "); "
    .. "$e = $z.GetEntry('Home.xml'); if ($e) { [IO.Compression.ZipFileExtensions]::ExtractToFile($e, " .. H.psString(tmp) .. ", $true) }; "
    .. "$z.Dispose()\""
  os.execute(cmd)
  local f = io.open(tmp, "rb")
  if not f then
    return nil, "Home.xml introuvable dans " .. path .. " (fichier Sweet Home 3D 5.3 ou plus récent ?)"
  end
  local xml = f:read("a")
  f:close()
  os.remove(tmp)
  local name = (path:match("([^/\\]+)$") or "plan"):gsub("%.sh3d$", "")
  return H.fromHomeXml(xml, name)
end

-- Les limites d'une saisie : taille d'un objet, épaisseur d'un mur ; coordonnée.
H.MAXSIZE = 10000                -- (cm)
H.MAXPOS = 100000                -- (cm) à 1 km au plus de l'origine

return H
