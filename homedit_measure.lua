-- ============================================================
-- HOMEDIT_MEASURE - l'outil « Mesure » : la distance entre deux points.
--   require("homedit_measure")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- Glisser d'un point à l'autre, ou cliquer l'un puis l'autre. Les points
-- s'accrochent aux coins et aux faces des murs, aux bords des ouvertures et
-- aux objets (Maj : sans). La mesure (S.measure) n'est pas dans le plan :
-- elle reste à l'écran jusqu'à la suivante, Échap ou un autre outil.
-- ============================================================
return function(S)
  local ui, tr = S.ui, S.tr
  local sx, sy = S.sx, S.sy
  local view = S.view

  local COL = { 200, 0, 120 }

  -- Le point est-il dans l'épaisseur d'un mur (pas sur sa face) ?
  local function inWall(x, y)
    for _, w in ipairs(S.home.walls) do
      local l = S.wallLen(w)
      if l > 0 then
        local ux, uy = (w.x2 - w.x1) / l, (w.y2 - w.y1) / l
        local along = (x - w.x1) * ux + (y - w.y1) * uy
        local perp = math.abs((y - w.y1) * ux - (x - w.x1) * uy)
        if along > 0.5 and along < l - 0.5 and perp < w.thickness / 2 - 0.5 then
          return true
        end
      end
    end
    return false
  end

  -- Les bords proches du point (murs, objets) : { ax, ay, bx, by }.
  local function edgesNear(x, y, tol)
    local t = {}
    local function add(ax, ay, bx, by)
      if S.segDist(x, y, ax, ay, bx, by) <= tol then
        t[#t + 1] = { ax, ay, bx, by }
      end
    end
    local function rect(cx, cy, ca, sa, u, v)             -- centre, axes, demi-côtés
      local p = {}
      for _, c in ipairs({ { -u, -v }, { u, -v }, { u, v }, { -u, v } }) do
        p[#p + 1] = { cx + c[1] * ca - c[2] * sa, cy + c[1] * sa + c[2] * ca }
      end
      for i = 1, 4 do
        local a, b = p[i], p[i % 4 + 1]
        add(a[1], a[2], b[1], b[2])
      end
    end
    for _, w in ipairs(S.home.walls) do
      local l = S.wallLen(w)
      if l > 0 then
        local ux, uy, h = (w.x2 - w.x1) / l, (w.y2 - w.y1) / l, w.thickness / 2
        -- les faces, prolongées d'une demi-épaisseur (le coin extérieur de deux murs)
        for _, k in ipairs({ -h, h }) do
          add(w.x1 - ux * h - uy * k, w.y1 - uy * h + ux * k, w.x2 + ux * h - uy * k, w.y2 + uy * h + ux * k)
        end
        add(w.x1 - uy * h, w.y1 + ux * h, w.x1 + uy * h, w.y1 - ux * h)
        add(w.x2 - uy * h, w.y2 + ux * h, w.x2 + uy * h, w.y2 - ux * h)
      end
    end
    for _, f in ipairs(S.home.furniture) do
      if f.obj ~= "divers/faitiere" and S.shown(f, S.VV) then
        local ca, sa = S.cs(f.angle or 0)
        rect(f.x, f.y, ca, sa, f.width / 2, f.depth / 2)
      end
    end
    return t
  end

  -- Le croisement de deux bords (droites), ou nil s'ils sont parallèles.
  local function cross(a, b)
    local dx, dy, ex, ey = a[3] - a[1], a[4] - a[2], b[3] - b[1], b[4] - b[2]
    local d = dx * ey - dy * ex
    if math.abs(d) < 1e-6 * math.sqrt((dx * dx + dy * dy) * (ex * ex + ey * ey)) or d == 0 then
      return nil
    end
    local t = ((b[1] - a[1]) * ey - (b[2] - a[2]) * ex) / d
    return a[1] + t * dx, a[2] + t * dy
  end

  -- Le point accroché ; (x0, y0) : le premier point, pour rester droit.
  -- Rend x, y, et vrai s'il est accroché à un coin ou à une face.
  local function snapPoint(x, y, x0, y0)
    if S.shiftDown() then
      return x, y, false
    end
    local tol = 10 / view.z
    local best, bd
    local function try(px, py)
      local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
      if d <= tol and (not bd or d < bd) then
        best, bd = { px, py }, d
      end
    end
    -- 1. les coins, et les bords des ouvertures
    local near = edgesNear(x, y, tol)
    for i = 1, #near do
      for j = i + 1, #near do
        local px, py = cross(near[i], near[j])
        if px and not inWall(px, py) then
          try(px, py)
        end
      end
    end
    for _, o in ipairs(S.home.openings) do
      local h = S.hostOf(o)
      local ca, sa = S.cs(o.angle or 0)
      local hw, ht = o.width / 2, (h and h.thickness or 20) / 2
      for _, c in ipairs({ { -hw, -ht }, { hw, -ht }, { hw, ht }, { -hw, ht } }) do
        try(o.x + c[1] * ca - c[2] * sa, o.y + c[1] * sa + c[2] * ca)
      end
    end
    if best then
      return best[1], best[2], true
    end
    -- 2. droit si presque droit, puis la face la plus proche
    if x0 then
      x, y = S.ortho(x0, y0, x, y)
    end
    local lockX, lockY = x0 and x == x0, y0 and y == y0
    for _, e in ipairs(edgesNear(x, y, tol)) do
      local _, _, qx, qy = S.segDist(x, y, e[1], e[2], e[3], e[4])
      if (not lockX or math.abs(qx - x0) < 0.01) and (not lockY or math.abs(qy - y0) < 0.01) and not inWall(qx, qy) then
        try(qx, qy)
      end
    end
    if best then
      return best[1], best[2], true
    end
    return x, y, false
  end

  -- Un appui de la souris : le premier point, ou le second (après un clic simple).
  function S.measurePress(x, y)
    local q = S.measure
    if q and q.open then
      q.x2, q.y2 = snapPoint(x, y, q.x1, q.y1)
      q.open = nil
      return
    end
    local x1, y1 = snapPoint(x, y)
    S.measure = { x1 = x1, y1 = y1, x2 = x1, y2 = y1, level = S.home.current, home = S.home }
    S.drag = { kind = "measure" }
  end

  function S.measureMove(x, y)
    local q = S.measure
    if q then
      q.x2, q.y2 = snapPoint(x, y, q.x1, q.y1)
    end
  end

  local function length(q) return math.sqrt((q.x2 - q.x1) ^ 2 + (q.y2 - q.y1) ^ 2) end

  -- Relâché au même endroit : un clic simple, le second point est à cliquer.
  function S.measureEnd()
    local q = S.measure
    if q and length(q) * view.z < 5 then
      q.open = true
    end
  end

  -- Le texte de la barre d'état (en biais : avec l'horizontale et la verticale).
  function S.measureText()
    local q = S.measure
    if not q or length(q) < 0.05 then
      return nil
    end
    local dx, dy = math.abs(q.x2 - q.x1), math.abs(q.y2 - q.y1)
    if dx > 0.5 and dy > 0.5 then
      return tr("status.measure2", S.lenText(length(q)), S.lenText(dx), S.lenText(dy))
    end
    return tr("status.measure", S.lenText(length(q)))
  end

  -- La mesure, et le point où la souris s'accroche (x, y : la souris, en cm).
  function S.drawMeasure(V, x, y, inside)
    if V.tool ~= "measure" then
      S.measure = nil
      return
    end
    local q = S.measure
    if q and (q.level ~= S.home.current or q.home ~= S.home) then     -- (un autre niveau, un autre plan)
      q, S.measure = nil, nil
    end
    if q and q.open and inside then
      S.measureMove(x, y)
    end
    if inside and not S.drag and not (q and q.open) then
      local px, py, hit = snapPoint(x, y)
      if hit then
        ui.ellipse(sx(px), sy(py), 5, 5, COL, 2)
      end
    end
    if not q then
      return
    end
    local X1, Y1, X2, Y2 = sx(q.x1), sy(q.y1), sx(q.x2), sy(q.y2)
    local L = math.sqrt((X2 - X1) ^ 2 + (Y2 - Y1) ^ 2)
    if L < 1 then
      ui.ellipse(X1, Y1, 4, 4, COL)
      return
    end
    local nx, ny = -(Y2 - Y1) / L, (X2 - X1) / L
    ui.line(X1, Y1, X2, Y2, COL, 2)
    for _, p in ipairs({ { X1, Y1 }, { X2, Y2 } }) do      -- un trait à chaque bout
      ui.line(p[1] - nx * 7, p[2] - ny * 7, p[1] + nx * 7, p[2] + ny * 7, COL, 2)
    end
    local s = S.lenText(length(q))
    local hw = ui.textWidth(s, ui.F.b) / 2 + 6
    -- à côté du trait : au-dessus, ou à droite s'il est plutôt vertical
    if ny > 0 or (ny == 0 and nx < 0) then
      nx, ny = -nx, -ny
    end
    local off = math.abs(nx) * hw + math.abs(ny) * 10 + 6
    local cx, cy = (X1 + X2) / 2 + nx * off, (Y1 + Y2) / 2 + ny * off
    ui.rect(cx - hw, cy - 10, cx + hw, cy + 10, { 255, 255, 255 })
    ui.rect(cx - hw, cy - 10, cx + hw, cy + 10, COL, "STROKE")
    ui.text(s, cx, cy, COL, ui.F.b, "c")
  end
end
