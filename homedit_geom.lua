-- ============================================================
-- HOMEDIT_GEOM - géométrie, vue, zones, limites du plan, aimant, élément sous le point.
--   require("homedit_geom")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local H = S.H
  local U = S.U
  local cv = S.cv
  local iup = S.iup
  local view = S.view
  local R = S.R

  local Z, zsig = nil, nil         -- les zones (pièces) calculées, et les murs qui les ont données
  local nsig = nil                 -- les places des noms (une petite zone nommée est une pièce)

  -- Les zones, recalculées quand les murs changent.
  local function zones()
    local t = {}
    for _, w in ipairs(S.home.walls) do t[#t + 1] = w.x1 .. "," .. w.y1 .. "," .. w.x2 .. "," .. w.y2 .. "," .. w.thickness end
    local s = (S.home.current or 1) .. ":" .. table.concat(t, ";")   -- (un autre niveau : d'autres zones)
    if s ~= zsig or not Z then
      Z, zsig, nsig = H.zones(S.home), s, nil
    end
    local r = {}                                     -- un nom fait d'une petite zone une pièce
    for _, rm in ipairs(S.home.rooms) do r[#r + 1] = rm.x .. "," .. rm.y end
    local n = table.concat(r, ";")
    if n ~= nsig then
      H.markNamed(Z, S.home.rooms)
      nsig, S.dimZ = n, nil                            -- (les cotes sont à refaire)
    end
    local L = S.home.levels[S.home.current]
    Z.low = L and S.lowAreas(L, Z) or nil            -- (sous le toit : la part trop basse)
    return Z
  end

  -- ------------------------------------------------------------
  -- Vue : monde (cm) <-> écran
  -- ------------------------------------------------------------
  local function sx(x) return cv.x1 + (x - view.ox) * view.z end
  local function sy(y) return cv.y1 + (y - view.oy) * view.z end
  local function wx(x) return view.ox + (x - cv.x1) / view.z end
  local function wy(y) return view.oy + (y - cv.y1) / view.z end

  local function zoomAt(px, py, f)
    local x, y = wx(px), wy(py)
    view.z = math.max(0.02, math.min(8, view.z * f))
    view.ox, view.oy = x - (px - cv.x1) / view.z, y - (py - cv.y1) / view.z
  end

  -- ------------------------------------------------------------
  -- Géométrie
  -- ------------------------------------------------------------
  local function segDist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and ((px - ax) * dx + (py - ay) * dy) / l2 or 0
    t = math.max(0, math.min(1, t))
    local qx, qy = ax + t * dx, ay + t * dy
    return math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2), t, qx, qy
  end
  local function wallLen(w) return math.sqrt((w.x2 - w.x1) ^ 2 + (w.y2 - w.y1) ^ 2) end
  local function wallAngle(w) return math.deg(math.atan(w.y2 - w.y1, w.x2 - w.x1)) end

  -- cos, sin exacts pour 0 / 90 / 180 / 270
  local function cs(angle)
    local a = angle % 360
    if a == 0 then
      return 1, 0
    elseif a == 90 then
      return 0, 1
    elseif a == 180 then
      return -1, 0
    elseif a == 270 then
      return 0, -1
    end
    local r = math.rad(a)
    return math.cos(r), math.sin(r)
  end

  -- Le mur qui porte une ouverture (pour son épaisseur).
  local function hostOf(o)
    local best, bd
    for _, w in ipairs(S.home.walls) do
      local d = segDist(o.x, o.y, w.x1, w.y1, w.x2, w.y2)
      if d <= w.thickness / 2 + 4 and (not bd or d < bd) then
        best, bd = w, d
      end
    end
    return best
  end

  -- Les limites (cm) de ce que montre le plan : épaisseur des murs,
  -- débattements des ouvertures, objets tournés, places des noms.
  local function bounds()
    -- L'emprise d'une ouverture dans son repère (u le long du mur, v en travers),
    -- avant le miroir vertical : la baie, le débattement, le panneau coulissant.
    local function openingBox(o)
      local h = hostOf(o)
      local hw, ht = o.width / 2, (h and h.thickness or 20) / 2
      local u1, u2, v2 = -hw, hw, ht
      if o.fixed and H.FIXABLE[o.type] then
        v2 = ht                                           -- (bâti fixe : rien ne s'ouvre)
      elseif o.sliding and H.SLIDABLE[o.type] then
        if o.type == "door" then
          v2 = ht + 13
          if o.flipH then
            u1 = -hw - o.width * 0.6
          else
            u2 = hw + o.width * 0.6
          end
        end
      elseif o.type == "garage" then
        v2 = ht + 30
      elseif o.type ~= "passage" then
        local span = o.width
        if o.type == "entrance" and o.sidelight ~= "none" then
          span = span - math.max(0, math.min(o.sidelightWidth or 0, o.width - 20))
        end
        v2 = ht + span / math.max(1, o.leaves or 1)
      end
      return u1, -ht, u2, v2
    end
    local a, b, c, d = math.huge, math.huge, -math.huge, -math.huge
    local function add(x, y)
      a, b, c, d = math.min(a, x), math.min(b, y), math.max(c, x), math.max(d, y)
    end
    -- le rectangle (u1, v1)-(u2, v2) tourné de angle autour de (x, y)
    local function addBox(x, y, angle, u1, v1, u2, v2)
      local ca, sa = cs(angle)
      for _, p in ipairs({ { u1, v1 }, { u2, v1 }, { u2, v2 }, { u1, v2 } }) do
        add(x + p[1] * ca - p[2] * sa, y + p[1] * sa + p[2] * ca)
      end
    end
    for _, w in ipairs(S.home.walls) do
      local l = wallLen(w)
      local nx, ny = 0, 0
      if l > 0 then
        nx, ny = -(w.y2 - w.y1) / l * w.thickness / 2, (w.x2 - w.x1) / l * w.thickness / 2
      end
      add(w.x1 + nx, w.y1 + ny)
      add(w.x1 - nx, w.y1 - ny)
      add(w.x2 + nx, w.y2 + ny)
      add(w.x2 - nx, w.y2 - ny)
    end
    for _, o in ipairs(S.home.openings) do
      local u1, v1, u2, v2 = openingBox(o)
      if o.flipV then
        v1, v2 = -v2, -v1
      end
      addBox(o.x, o.y, o.angle, u1, v1, u2, v2)
    end
    for _, r in ipairs(S.home.rooms) do
      add(r.x, r.y)
    end
    if S.VV.furniture ~= false then
      for _, f in ipairs(S.home.furniture or {}) do
        addBox(f.x, f.y, f.angle, -f.width / 2, -f.depth / 2, f.width / 2, f.depth / 2)
      end
    end
    if a == math.huge then
      return 0, 0, 1000, 800
    end
    return a, b, c, d
  end

  -- Les limites de ce qui est à l'écran : le plan et son image de fond.
  local function viewBounds()
    local a, b, c, d = bounds()
    local g = S.bgVisible() and S.background()
    if g then
      local h = S.home
      if #h.walls + #h.openings + #h.rooms + #(h.furniture or {}) == 0 then
        return S.bgBox(g)
      end
      local x1, y1, x2, y2 = S.bgBox(g)
      a, b, c, d = math.min(a, x1), math.min(b, y1), math.max(c, x2), math.max(d, y2)
    end
    return a, b, c, d
  end

  local function fitView()
    local a, b, c, d = viewBounds()
    local w, h = cv.x2 - cv.x1, cv.y2 - cv.y1
    local pad = 60 + (S.VV.extdims and (S.VV.opdims and 174 or 130) or 0)   -- (les cotes extérieures, autour)
    view.z = math.max(0.02, math.min(8, math.min((w - pad) / math.max(1, c - a), (h - pad) / math.max(1, d - b))))
    view.ox = (a + c) / 2 - w / 2 / view.z
    view.oy = (b + d) / 2 - h / 2 / view.z
  end

  local function listOf(kind)
    return kind == "wall" and S.home.walls or kind == "opening" and S.home.openings
           or kind == "furniture" and S.home.furniture or S.home.rooms
  end
  local function objOf(s) return s and listOf(s.kind)[s.i] end

  local function deepcopy(t)
    if type(t) ~= "table" then
      return t
    end
    local r = {}
    for k, v in pairs(t) do r[k] = deepcopy(v) end
    return r
  end

  -- La pièce nommée (indice de room) d'une zone : la première posée dedans.
  local function roomOfZone(id)
    if not id then
      return nil
    end
    for i, r in ipairs(S.home.rooms) do
      if H.zoneAt(zones(), r.x, r.y) == id then
        return i
      end
    end
  end

  -- L'élément sous un point : ouvertures, murs, puis le nom d'une pièce
  -- (son texte, ou la zone où il est posé ; labelOnly : son texte seul).
  local function locked() return S.home.locked == true end

  local function hitTest(x, y, labelOnly)
    local tol = 6 / view.z
    if not labelOnly then                               -- les objets, au-dessus de tout
      for pass = 1, 2 do                             -- (les velux d'abord : ils sont devant les meubles)
        for i = #S.home.furniture, 1, -1 do
          local f = S.home.furniture[i]
          if (f.obj == "divers/velux") == (pass == 1) and S.shown(f, S.VV) and S.furnHit(f, x, y, 2 / view.z) then
            return { kind = "furniture", i = i }
          end
        end
      end
    end
    if not locked() then                             -- construction verrouillée : murs et ouvertures figés
      for i = #S.home.openings, 1, -1 do
        local o = S.home.openings[i]
        local ca, sa = cs(o.angle)
        local hw = o.width / 2
        local h = hostOf(o)
        local d = segDist(x, y, o.x - hw * ca, o.y - hw * sa, o.x + hw * ca, o.y + hw * sa)
        if d <= math.max((h and h.thickness or 20) / 2, tol) then
          return { kind = "opening", i = i }
        end
      end
      for i = #S.home.walls, 1, -1 do
        local w = S.home.walls[i]
        if segDist(x, y, w.x1, w.y1, w.x2, w.y2) <= w.thickness / 2 + tol / 2 then
          return { kind = "wall", i = i }
        end
      end
    end
    if S.VV.areas == false then             -- pièces masquées : leurs noms ne se choisissent pas
      return
    end
    for i = #S.home.rooms, 1, -1 do
      local r = S.home.rooms[i]
      if math.abs(r.x - x) * view.z <= 50 and math.abs(r.y - y) * view.z <= 16 then
        return { kind = "room", i = i }
      end
    end
    if labelOnly then
      return
    end
    local i = roomOfZone(H.zoneAt(zones(), x, y))
    if i then
      return { kind = "room", i = i }
    end
  end

  -- Une poignée de l'élément choisi sous le point : bout de mur.
  local function handleAt(x, y)
    if not (S.sel and S.sel.kind == "wall") then
      return
    end
    local tol = 8 / view.z
    local w = S.home.walls[S.sel.i]
    if math.abs(w.x1 - x) <= tol and math.abs(w.y1 - y) <= tol then
      return 1
    end
    if math.abs(w.x2 - x) <= tol and math.abs(w.y2 - y) <= tol then
      return 2
    end
  end

  -- Le niveau voisin montré en fond : celui du dessous (le plus bas : celui du dessus).
  local function ghostLevel()
    if S.VV.ghost == false or not S.home.levels then
      return nil
    end
    return S.home.levels[S.home.current - 1] or S.home.levels[S.home.current + 1]
  end

  -- Aimant : les bouts des murs (sauf celui qu'on déplace), et ceux du
  -- niveau voisin, sinon la grille de 5 cm.
  local function snap(x, y, skipWall)
    local tol = 10 / view.z
    local best, bd
    local function try(walls, skip)
      for i, w in ipairs(walls) do
        if i ~= skip then
          for _, p in ipairs({ { w.x1, w.y1 }, { w.x2, w.y2 } }) do
            local d = math.abs(p[1] - x) + math.abs(p[2] - y)
            if d <= tol and (not bd or d < bd) then
              best, bd = p, d
            end
          end
        end
      end
    end
    try(S.home.walls, skipWall)
    if not best then
      local g = ghostLevel()
      if g then
        try(g.walls)
      end
    end
    if best then
      return best[1], best[2], true
    end
    if S.VV.snap then
      return R(x / U.snap) * U.snap, R(y / U.snap) * U.snap
    end
    return R(x), R(y)
  end

  -- La grille seule (5 cm si « Aimanter »).
  local function snapXY(x, y)
    if S.VV.snap then
      return R(x / U.snap) * U.snap, R(y / U.snap) * U.snap
    end
    return R(x), R(y)
  end

  -- Maj enfoncée (en ce moment).
  local function shiftDown()
    local ok, v = pcall(iup.GetGlobal, "SHIFTKEY")
    return ok and v == "ON"
  end

  -- Droit si presque horizontal / vertical.
  local function ortho(x0, y0, x, y)
    local dx, dy = x - x0, y - y0
    if math.abs(dy) <= math.abs(dx) * 0.1 then
      return x, y0
    end
    if math.abs(dx) <= math.abs(dy) * 0.1 then
      return x0, y
    end
    return x, y
  end

  -- Pose une ouverture sur le mur le plus proche du point (x, y).
  local function placeOnWall(o, x, y)
    local tol = 30 / view.z
    local best, bd, bq
    for _, w in ipairs(S.home.walls) do
      local d, _, qx, qy = segDist(x, y, w.x1, w.y1, w.x2, w.y2)
      if d <= w.thickness / 2 + tol and (not bd or d < bd) then
        best, bd, bq = w, d, { qx, qy }
      end
    end
    if not best then
      o.x, o.y = R(x), R(y)
      return false
    end
    o.x, o.y = R(bq[1]), R(bq[2])
    local wa = R(wallAngle(best)) % 360
    if (o.angle - wa) % 180 ~= 0 then
      o.angle = wa
    end
    return true
  end

  S.zones = zones
  S.sx = sx
  S.sy = sy
  S.wx = wx
  S.wy = wy
  S.zoomAt = zoomAt
  S.segDist = segDist
  S.wallLen = wallLen
  S.wallAngle = wallAngle
  S.cs = cs
  S.hostOf = hostOf
  S.bounds = bounds
  S.fitView = fitView
  S.viewBounds = viewBounds
  S.listOf = listOf
  S.objOf = objOf
  S.deepcopy = deepcopy
  S.roomOfZone = roomOfZone
  S.locked = locked
  S.hitTest = hitTest
  S.handleAt = handleAt
  S.ghostLevel = ghostLevel
  S.snap = snap
  S.snapXY = snapXY
  S.shiftDown = shiftDown
  S.ortho = ortho
  S.placeOnWall = placeOnWall
end
