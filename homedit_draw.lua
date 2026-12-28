-- ============================================================
-- HOMEDIT_DRAW - le dessin du plan (écran et PDF).
--   require("homedit_draw")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local H = S.H
  local U = S.U
  local cv = S.cv
  local mix = S.mix
  local ui = S.ui
  local view = S.view
  local DIM = S.DIM
  local GRID1 = S.GRID1
  local GRID2 = S.GRID2
  local OCOL = S.OCOL
  local PAPER = S.PAPER
  local ROOMCOL = S.ROOMCOL
  local TEXT = S.TEXT
  local WALL = S.WALL
  local tr = S.tr
  local wallColor = S.wallColor
  local cs = S.cs
  local hostOf = S.hostOf
  local sx = S.sx
  local sy = S.sy
  local wx = S.wx
  local wy = S.wy
  local zones = S.zones
  local drawFurniture = S.drawFurniture
  local drawExteriorDims = S.drawExteriorDims
  local drawInteriorDims = S.drawInteriorDims

  -- ------------------------------------------------------------
  -- Dessin
  -- ------------------------------------------------------------
  -- Bande de largeur 2 * half autour du segment a-b (monde), remplie.
  local function band(ax, ay, bx, by, half, c)
    if ay == by then
      S.G.rect(sx(math.min(ax, bx)), sy(ay - half), sx(math.max(ax, bx)), sy(ay + half), c)
    elseif ax == bx then
      S.G.rect(sx(ax - half), sy(math.min(ay, by)), sx(ax + half), sy(math.max(ay, by)), c)
    else
      local l = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
      local nx, ny = -(by - ay) / l * half, (bx - ax) / l * half
      S.G.poly({ sx(ax + nx), sy(ay + ny), sx(bx + nx), sy(by + ny), sx(bx - nx), sy(by - ny), sx(ax - nx), sy(ay - ny) }, c)
    end
  end

  local function drawGrid(x1, y1, x2, y2)
    local step = U.grid                              -- (le pas de la langue : 50 cm, 1 pied...)
    while step * view.z < 12 do step = step * 2 end
    for k = math.floor(wx(x1) / step), math.ceil(wx(x2) / step) do
      local X = sx(k * step)
      S.G.rect(X, y1, X + 1, y2, k % 2 == 0 and GRID2 or GRID1)
    end
    for k = math.floor(wy(y1) / step), math.ceil(wy(y2) / step) do
      local Y = sy(k * step)
      S.G.rect(x1, Y, x2, Y + 1, k % 2 == 0 and GRID2 or GRID1)
    end
  end

  -- Les pièces : chaque zone fermée, rangée par rangée de la grille.
  local function drawZones(selZone)
    local z = zones()
    if z.nx == 0 then
      return
    end
    local xs, ys, nx = z.xs, z.ys, z.nx
    local own = {}                                   -- la couleur choisie : celle du premier nom de la pièce
    for _, r in ipairs(S.home.rooms) do
      local id = H.zoneAt(z, r.x, r.y)
      if id and own[id] == nil then
        own[id] = H.hexColor(r.color) or false
      end
    end
    for j = 1, z.ny do
      local Y1, Y2 = sy(ys[j]), sy(ys[j + 1])
      if Y2 >= cv.y1 and Y1 <= cv.y2 then
        local i = 1
        while i <= nx do
          local id = z.cell[(j - 1) * nx + i]
          local i2 = i
          while i2 < nx and z.cell[(j - 1) * nx + i2 + 1] == id do i2 = i2 + 1 end
          if H.isRoom(z, id) then
            local col = own[id] or ROOMCOL[(id - 1) % #ROOMCOL + 1]
            if id == selZone then
              col = mix(col, ui.P.accent, 0.3)
            end
            S.G.rect(sx(xs[i]), Y1, sx(xs[i2 + 1]), Y2, col)
          end
          i = i2 + 1
        end
      end
    end
  end

  local LOW = { 205, 105, 15 }                       -- la hauteur minimale sous le toit
  local FLOOR = { 200, 30, 30 }                      -- la surface au sol d'une pièce en partie trop basse
  local HAB = { 30, 100, 200 }                       -- sa surface habitable
  local NAME = { 20, 40, 110 }                       -- le nom d'une pièce : bleu foncé

  -- Une pièce en partie trop basse : sa surface habitable (« 6,83 m² ») et
  -- sa surface totale, en partie sous la hauteur minimale (« H < 1,80 m 24,08 m² ») ; sinon nil.
  local function highText(z, id)
    local low = z.low and z.low[id]
    if low and low > 100 then
      return H.m2(math.max(0, z.area[id] - low)), H.m2(z.area[id])   -- (« H < 1,80 m » : dans le panneau Propriétés)
    end
  end

  -- La limite de la hauteur minimale, en pointillés (option « Surfaces »).
  local function drawMinHeight()
    local L = S.home.levels[S.home.current]
    local segs = S.VV.surfaces ~= false and L and S.minHeightLine(L, zones())
    if not segs then
      return
    end
    local labelAt
    for _, s in ipairs(segs) do
      local mx, my = (s[1] + s[3]) / 2, (s[2] + s[4]) / 2
      if math.floor((mx + 2 * my) / 20) % 2 == 0 then
        band(s[1], s[2], s[3], s[4], 2, LOW)
      end
      if not labelAt or my < labelAt[2] or (my == labelAt[2] and mx < labelAt[1]) then
        labelAt = { mx, my }
      end
    end
    if labelAt then
      S.G.text(S.lenText(S.U.minHeight), sx(labelAt[1]), sy(labelAt[2]) - 8, LOW, ui.F.s, "c")
    end
  end
  S.drawMinHeight = drawMinHeight

  -- Le contour des murs du niveau du dessous, en pointillés, là où un mur de ce
  -- niveau les cache (option « Niveau voisin en fond ») : pour les aligner.
  local UNDER = { 255, 205, 0 }
  local function drawUnderWalls()
    local g = S.ghostLevel()
    if not g or g ~= S.home.levels[S.home.current - 1] then
      return
    end
    -- le segment a-b, limité au mur w (repère du mur : le long, en travers)
    local function dashIn(w, len, ux, uy, ax, ay, bx, by)
      local half = w.thickness / 2
      local pa, qa = (ax - w.x1) * ux + (ay - w.y1) * uy, (ay - w.y1) * ux - (ax - w.x1) * uy
      local pb, qb = (bx - w.x1) * ux + (by - w.y1) * uy, (by - w.y1) * ux - (bx - w.x1) * uy
      local t0, t1 = 0, 1
      for _, c in ipairs({ { pa, pb, 0, len }, { qa, qb, -half, half } }) do
        local v, dv = c[1], c[2] - c[1]
        if math.abs(dv) < 1e-6 then
          if v < c[3] or v > c[4] then
            return
          end
        else
          local a, b = (c[3] - v) / dv, (c[4] - v) / dv
          t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
        end
      end
      local X, Y = sx(ax), sy(ay)
      local DX, DY = sx(bx) - X, sy(by) - Y
      local L = math.sqrt(DX * DX + DY * DY)
      if t1 <= t0 or L < 1 then
        return
      end
      local s, stop = t0 * L, t1 * L
      while s < stop do
        local e = math.min(s + 6, stop)
        S.G.line(X + DX * s / L, Y + DY * s / L, X + DX * e / L, Y + DY * e / L, UNDER, 2)
        s = s + 10
      end
    end
    for _, w in ipairs(S.home.walls) do
      local dx, dy = w.x2 - w.x1, w.y2 - w.y1
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0 then
        for _, o in ipairs(g.walls) do
          local r = (w.thickness + o.thickness) / 2
          local ox, oy = o.x2 - o.x1, o.y2 - o.y1
          local ol = math.sqrt(ox * ox + oy * oy)
          if ol > 0 and math.min(o.x1, o.x2) <= math.max(w.x1, w.x2) + r and math.max(o.x1, o.x2) >= math.min(w.x1, w.x2) - r
             and math.min(o.y1, o.y2) <= math.max(w.y1, w.y2) + r and math.max(o.y1, o.y2) >= math.min(w.y1, w.y2) - r then
            local nx, ny = -oy / ol * o.thickness / 2, ox / ol * o.thickness / 2
            local p = { o.x1 + nx, o.y1 + ny, o.x2 + nx, o.y2 + ny, o.x2 - nx, o.y2 - ny, o.x1 - nx, o.y1 - ny }
            for k = 1, 7, 2 do
              dashIn(w, len, dx / len, dy / len, p[k], p[k + 1], p[(k + 1) % 8 + 1], p[(k + 2) % 8 + 1])
            end
          end
        end
      end
    end
  end
  S.drawUnderWalls = drawUnderWalls

  -- Les noms des pièces (option « Pièces ») et leurs surfaces (option « Surfaces »).
  local function drawRoomLabels()
    local z = zones()
    local showN, showS = S.VV.areas ~= false, S.VV.surfaces ~= false
    if S.G == ui and view.hideDims then     -- (juste après un déplacement : masquées)
      showS = false
    end
    local named = {}
    for i, r in ipairs(S.home.rooms) do
      local X, Y = sx(r.x), sy(r.y)
      local id = H.zoneAt(z, r.x, r.y)
      local name = r.name ~= "" and r.name or tr("room.noName")
      if id and not named[id] then
        named[id] = i
        local both = showN and showS
        local hab, floor = highText(z, id)
        if showN then
          S.G.text(name, X, both and Y - 8 or Y, NAME, ui.F.b, "c")
        end
        if showS then
          S.G.text(hab or H.m2(z.area[id]), X, both and Y + 8 or Y, hab and HAB or DIM, ui.F.s, "c")
          if floor then
            S.G.text(floor, X, both and Y + 22 or Y + 14, FLOOR, ui.F.s, "c")
          end
        end
      elseif showN then                             -- une étiquette : un texte libre
        S.G.text(name, X, Y, DIM, ui.F.i, "c")
      end
    end
    if not showS then
      return
    end
    for id = 1, z.count do                          -- les pièces sans nom : leur surface seule
      if not named[id] and z.area[id] >= H.MIN_AREA then
        local hab, floor = highText(z, id)
        S.G.text((showN and "? " or "") .. (hab or H.m2(z.area[id])), sx(z.center[id][1]), sy(z.center[id][2]), hab and HAB or DIM, ui.F.i, "c")
        if floor then
          S.G.text(floor, sx(z.center[id][1]), sy(z.center[id][2]) + 14, FLOOR, ui.F.s, "c")
        end
      end
    end
  end

  local function drawOpening(o, hi)
    local ca, sa = cs(o.angle)
    local function P_(u, v) return sx(o.x + u * ca - v * sa), sy(o.y + u * sa + v * ca) end
    local h = hostOf(o)
    local hw, ht = o.width / 2, (h and h.thickness or 20) / 2
    local col = hi and ui.P.accent or OCOL[o.type] or WALL
    local function L(u1, v1, u2, v2, w, c)
      local a, b = P_(u1, v1)
      local c2, d = P_(u2, v2)
      S.G.line(a, b, c2, d, c or col, (w or 1) + (hi and not c and 1 or 0))   -- choisie : traits plus épais
    end
    local vs = o.flipV and -1 or 1                   -- miroir vertical : s'ouvre de l'autre côté du mur
    local function Lv(u1, v1, u2, v2, w, c) L(u1, v1 * vs, u2, v2 * vs, w, c) end
    -- un vantail : charnière en u = hu, largeur r, fermé vers dir (+1 : à droite de la charnière)
    local function leaf(hu, r, dir, w)
      Lv(hu, ht, hu, ht + r, w)
      local pu, pv
      for k = 0, 16 do
        local t = math.pi / 2 * k / 16
        local u, v = hu + dir * r * math.cos(t), ht + r * math.sin(t)
        if pu then
          Lv(pu, pv, u, v, 1)
        end
        pu, pv = u, v
      end
    end
    -- n vantaux sur [a, b] : 1 vantail suit le miroir horizontal ; plusieurs :
    -- la moitié gauche s'ouvre à gauche, la moitié droite à droite
    local function leaves(a, b, n, w)
      local hinge = o.flipH and -1 or 1
      if n <= 1 then
        if hinge == 1 then
          leaf(a, b - a, 1, w)
        else
          leaf(b, b - a, -1, w)
        end
        return
      end
      local step = (b - a) / n
      for k = 1, n do
        local la, lb = a + (k - 1) * step, a + k * step
        local left = k <= n / 2
        if n % 2 == 1 and k == (n + 1) // 2 then
          left = hinge == 1
        end
        if left then
          leaf(la, step, 1, w)
        else
          leaf(lb, step, -1, w)
        end
      end
    end
    local function glass(a, b)                       -- un vitrage (fixe ou ouvrant)
      L(a, -ht * 0.45, b, -ht * 0.45, 1)
      L(a, ht * 0.45, b, ht * 0.45, 1)
      L(a, 0, b, 0, 2)
    end
    band(o.x - hw * ca, o.y - hw * sa, o.x + hw * ca, o.y + hw * sa, ht + 0.5, PAPER)   -- la baie
    L(-hw, -ht, -hw, ht, 2, WALL)                                                         -- tableaux
    L(hw, -ht, hw, ht, 2, WALL)
    local n = o.leaves or 1
    -- bâti fixe : le vitrage seul (les montants si plusieurs parties), aucun vantail
    if o.fixed and H.FIXABLE[o.type] then
      glass(-hw, hw)
      for k = 1, n - 1 do
        local u = -hw + k * o.width / n
        L(u, -ht * 0.45, u, ht * 0.45, 2)
      end
      return
    end
    -- coulissante : deux panneaux qui se chevauchent dans l'épaisseur du mur
    -- (fenêtre, porte-fenêtre) ; une porte : un panneau qui glisse le long du mur
    if o.sliding and H.SLIDABLE[o.type] then
      if o.type == "door" then
        local s = o.flipH and -1 or 1
        Lv(-hw, ht + 3, hw, ht + 3, 3)                                   -- le panneau (fermé)
        Lv(hw * s, ht + 9, hw * s + o.width * 0.6 * s, ht + 9, 1)          -- le sens où il glisse
        Lv(hw * s + o.width * 0.6 * s, ht + 9, hw * s + o.width * 0.6 * s - 8 * s, ht + 5, 1)
        Lv(hw * s + o.width * 0.6 * s, ht + 9, hw * s + o.width * 0.6 * s - 8 * s, ht + 13, 1)
      else
        local e = o.width * 0.05
        L(-hw, -ht * 0.3, e, -ht * 0.3, 3)
        L(-e, ht * 0.3, hw, ht * 0.3, 3)
        if o.type == "window" then
          L(-hw, -ht * 0.75, hw, -ht * 0.75, 1)                          -- l'appui
          L(-hw, ht * 0.75, hw, ht * 0.75, 1)
        end
      end
      return
    end
    if o.type == "passage" then           -- sans porte : la baie seule
      return
    end
    if o.type == "window" then
      glass(-hw, hw)
      for k = 1, n - 1 do local u = -hw + k * o.width / n; L(u, -ht * 0.45, u, ht * 0.45, 2) end
      leaves(-hw, hw, n, 1)
    elseif o.type == "frenchdoor" then
      L(-hw, 0, hw, 0, 2)
      leaves(-hw, hw, n, 2)
    elseif o.type == "door" then
      leaves(-hw, hw, n, 2)
    elseif o.type == "entrance" then
      local a, b = -hw, hw
      local side = o.sidelight
      if o.flipH and side ~= "none" then
        side = side == "left" and "right" or "left"
      end
      local sl = math.max(0, math.min(o.sidelightWidth or 0, o.width - 20))
      if side == "left" then
        glass(-hw, -hw + sl)
        a = -hw + sl
        L(a, -ht, a, ht, 2, WALL)
      elseif side == "right" then
        glass(hw - sl, hw)
        b = hw - sl
        L(b, -ht, b, ht, 2, WALL)
      end
      leaves(a, b, n, 3)
      Lv(-hw, -ht, hw, -ht, 3)                                                 -- le seuil (dehors)
    elseif o.type == "garage" then
      L(-hw, 0, hw, 0, 3)
      for u = -hw, hw - 1, 24 do Lv(u, ht + 30, math.min(u + 12, hw), ht + 30, 1) end   -- le rail, en pointillés
      Lv(-hw, ht, -hw, ht + 30, 1)
      Lv(hw, ht, hw, ht + 30, 1)
    end
  end

  local function handle(X, Y)
    S.G.rect(X - 4, Y - 4, X + 4, Y + 4, ui.WHITE)
    S.G.rect(X - 4, Y - 4, X + 4, Y + 4, ui.P.accent, "STROKE")
  end

  -- L'ouverture choisie : un cadre autour de la baie et du débattement.
  local function drawOpeningSel(o)
    local ca, sa = cs(o.angle)
    local h = hostOf(o)
    local hw, ht = o.width / 2, (h and h.thickness or 20) / 2
    local swing = o.type == "garage" and 30 or o.width / math.max(1, o.leaves or 1)
    if o.type == "passage" or (o.fixed and H.FIXABLE[o.type]) then
      swing = 0
    elseif o.sliding then
      swing = o.type == "door" and 16 or 0
    end
    local pad = 6 / view.z
    local u1, u2 = -hw - pad, hw + pad
    local v1, v2 = -ht - pad, ht + swing + pad
    if o.flipV then
      v1, v2 = -v2, -v1
    end
    local function P_(u, v) return sx(o.x + u * ca - v * sa), sy(o.y + u * sa + v * ca) end
    local pts = { { P_(u1, v1) }, { P_(u2, v1) }, { P_(u2, v2) }, { P_(u1, v2) } }
    for k = 1, 4 do
      local a, b = pts[k], pts[k % 4 + 1]
      S.G.line(a[1], a[2], b[1], b[2], ui.P.accent, 2)
    end
    local X1, Y1 = P_(-hw, 0)
    local X2, Y2 = P_(hw, 0)
    handle(X1, Y1); handle(X2, Y2)
  end

  -- ------------------------------------------------------------
  -- PDF et impression : homedit_pdf.lua. Ici le dessin du plan dans le PDF d
  -- (dans le cadre donné, à l'échelle z, centré sur mx, my).
  -- ------------------------------------------------------------
  local function renderTo(d, ax1, ay1, ax2, ay2, z, mx, my)
    -- la vue du PDF, le plan centré (la vue de l'écran est remise après)
    local sv, sc, ss = { view.z, view.ox, view.oy }, { cv.x1, cv.y1, cv.x2, cv.y2 }, S.sel
    cv.x1, cv.y1, cv.x2, cv.y2 = ax1, ay1, ax2, ay2
    view.z = z
    view.ox = mx - (ax2 - ax1) / 2 / z
    view.oy = my - (ay2 - ay1) / 2 / z
    S.sel, S.G = nil, d
    local ok, err = pcall(function()
      d.clip(ax1, ay1, ax2, ay2)
      if S.VV.areas ~= false then
        drawZones(nil)
      end
      for _, w in ipairs(S.home.walls) do band(w.x1, w.y1, w.x2, w.y2, w.thickness / 2, wallColor(w)) end
      for _, o in ipairs(S.home.openings) do drawOpening(o, false) end
      for pass = 1, 2 do                                 -- (les velux en dernier, devant les meubles)
        for _, f in ipairs(S.home.furniture) do
          if S.shown(f, S.VV) and f.obj ~= "divers/faitiere"     -- (le sommet : pas sur le plan imprimé)
             and (f.obj == "divers/velux") == (pass == 2) then
            drawFurniture(f, false)
          end
        end
      end
      drawMinHeight()
      if S.VV.areas ~= false or S.VV.surfaces ~= false then
        drawRoomLabels()
      end
      if S.VV.lengths ~= false then
        drawInteriorDims()
      end
      if S.VV.extdims ~= false then
        drawExteriorDims()
      end
      d.noclip()
    end)
    S.G, S.sel = ui, ss
    view.z, view.ox, view.oy = sv[1], sv[2], sv[3]
    cv.x1, cv.y1, cv.x2, cv.y2 = sc[1], sc[2], sc[3], sc[4]
    if not ok then
      error(err, 0)
    end
  end

  S.band = band
  S.drawGrid = drawGrid
  S.drawZones = drawZones
  S.drawRoomLabels = drawRoomLabels
  S.drawOpening = drawOpening
  S.handle = handle
  S.drawOpeningSel = drawOpeningSel
  S.renderTo = renderTo
end
