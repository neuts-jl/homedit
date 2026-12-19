-- ============================================================
-- HOMEDIT_DIMS - les cotes intérieures et extérieures.
--   require("homedit_dims")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local H = S.H
  local ui = S.ui
  local view = S.view
  local DIM = S.DIM
  local m = S.m
  local tr = S.tr
  local hostOf = S.hostOf
  local sx = S.sx
  local sy = S.sy
  local wallLen = S.wallLen
  local zones = S.zones

  local function drawWallLength(w)
    local l = wallLen(w)
    if l * view.z < 46 then
      return
    end
    local mxw, myw = (w.x1 + w.x2) / 2, (w.y1 + w.y2) / 2
    local nx, ny = -(w.y2 - w.y1) / l, (w.x2 - w.x1) / l
    local off = w.thickness / 2 + 9 / view.z
    local X, Y = sx(mxw + nx * off), sy(myw + ny * off)
    if math.abs(w.x2 - w.x1) < math.abs(w.y2 - w.y1) then
      S.G.vtext(m(l), X, Y, DIM, ui.F.s, 270)
    else
      S.G.text(m(l), X, Y, DIM, ui.F.s, "c")
    end
  end

  -- ------------------------------------------------------------
  -- Cotes : intérieures (chaque face de mur d'une pièce, d'un mur à
  -- l'autre) et extérieures (le contour vu de chaque côté, et le total).
  -- Option « Lignes de cote » : ligne, flèches et traits de rappel ;
  -- sinon : la valeur seule.
  -- ------------------------------------------------------------
  local DIMCOL = { 72, 92, 140 }                       -- le texte des cotes
  local DIMLINE = { 160, 174, 206 }                    -- leurs traits, flèches et traits de rappel (plus clairs)

  -- Une cote de (X1, Y1) à (X2, Y2) (écran) ; le texte du côté (nx, ny).
  local function dim(X1, Y1, X2, Y2, s, nx, ny, t)
    local L = math.sqrt((X2 - X1) ^ 2 + (Y2 - Y1) ^ 2)
    if L < 1 then
      return
    end
    local ux, uy = (X2 - X1) / L, (Y2 - Y1) / L
    local col = S.VV.dimlines and DIMCOL or DIM
    if S.VV.dimlines then
      S.G.line(X1, Y1, X2, Y2, DIMLINE, 1)
      local a = math.min(6, L / 3)
      local px, py = -uy * a * 0.4, ux * a * 0.4
      S.G.poly({ X1, Y1, X1 + ux * a + px, Y1 + uy * a + py, X1 + ux * a - px, Y1 + uy * a - py }, DIMLINE)
      S.G.poly({ X2, Y2, X2 - ux * a + px, Y2 - uy * a + py, X2 - ux * a - px, Y2 - uy * a - py }, DIMLINE)
    end
    if not s then
      return
    end
    t = t or 0.5                                       -- (le texte, au milieu ou plus près d'un bout)
    local mx, my = X1 + (X2 - X1) * t + nx * 8, Y1 + (Y2 - Y1) * t + ny * 8
    if math.abs(ux) >= math.abs(uy) then
      S.G.text(s, mx, my, col, ui.F.s, "c")
    else
      S.G.vtext(s, mx, my, col, ui.F.s, 90)
    end
  end

  -- Les faces intérieures des murs droits : { id (zone), vert, s (côté), face, a, b }.
  local function interiorRuns(z)
    local runs = {}
    for _, w in ipairs(S.home.walls) do
      local h = w.thickness / 2
      local horiz = w.y1 == w.y2 and w.x1 ~= w.x2
      local vert = w.x1 == w.x2 and w.y1 ~= w.y2
      if horiz or vert then
        local lo, hi, c, along = math.min(w.x1, w.x2), math.max(w.x1, w.x2), w.y1, z.xs
        if vert then
          lo, hi, c, along = math.min(w.y1, w.y2), math.max(w.y1, w.y2), w.x1, z.ys
        end
        for _, s in ipairs({ 1, -1 }) do
          local face = c + s * h
          local probe = face + s * 0.5                 -- juste devant la face, dans la pièce
          local cur
          for i = 1, #along - 1 do
            local a, b = math.max(along[i], lo), math.min(along[i + 1], hi)
            if b > a then
              local t = (a + b) / 2
              local id = horiz and H.cellAt(z, t, probe) or H.cellAt(z, probe, t)
              if H.isRoom(z, id) then
                if cur and cur.id == id and math.abs(cur.b - a) < 0.01 then
                  cur.b = b
                else
                  cur = { id = id, vert = vert, s = s, face = face, a = a, b = b }
                  runs[#runs + 1] = cur
                end
              else
                cur = nil
              end
            end
          end
        end
      end
    end
    -- murs alignés : une seule face ; puis une seule cote par pièce pour une même portée
    table.sort(runs, function(p, q)
      if p.id ~= q.id then
        return p.id < q.id
      end
      if p.vert ~= q.vert then
        return q.vert
      end
      if p.s ~= q.s then
        return p.s > q.s
      end
      if p.face ~= q.face then
        return p.face < q.face
      end
      return p.a < q.a
    end)
    local merged = {}
    for _, r in ipairs(runs) do
      local l = merged[#merged]
      if l and l.id == r.id and l.vert == r.vert and l.s == r.s and math.abs(l.face - r.face) < 1 and r.a <= l.b + 1 then
        l.b = math.max(l.b, r.b)
      else
        merged[#merged + 1] = r
      end
    end
    -- la place devant une face (jusqu'au mur d'en face), en cm
    local function clearance(r)
      local t = (r.a + r.b) / 2
      local across = r.vert and z.xs or z.ys
      local k = 1
      while k < #across and across[k + 1] <= r.face do k = k + 1 end
      if r.s < 0 then
        k = k - 1
      end
      while k >= 1 and k < #across do
        local c = (across[k] + across[k + 1]) / 2
        local id = r.vert and H.cellAt(z, c, t) or H.cellAt(z, t, c)
        if id ~= r.id then
          return math.abs((r.s > 0 and across[k] or across[k + 1]) - r.face)
        end
        k = k + r.s
      end
      return math.huge
    end
    local out = {}
    for _, r in ipairs(merged) do
      local L = r.b - r.a
      local dup = L < 20 or clearance(r) < 30              -- (un vide entre deux murs : pas une pièce)
      for _, k in ipairs(out) do                           -- la face d'en face, même portée : déjà cotée
        local ov = math.min(k.b, r.b) - math.max(k.a, r.a)
        if not dup and k.id == r.id and k.vert == r.vert and math.abs((k.b - k.a) - L) <= 3 and ov >= L / 2 then
          dup = true
          k.alt = k.alt or {}
          k.alt[#k.alt + 1] = r                            -- (une autre place pour la même cote)
        end
      end
      if not dup then
        out[#out + 1] = r
      end
    end
    return out
  end

  -- Le contour vu d'un côté : les points où il change ({ pos, depth }), et
  -- sa limite la plus en avant.
  local function outline(z, side)
    local horiz = side == "top" or side == "bottom"
    local rev = side == "bottom" or side == "right"
    local along, across = horiz and z.xs or z.ys, horiz and z.ys or z.xs
    local na, nc = #along - 1, #across - 1
    local prof = {}
    for i = 1, na do
      local j1, j2, st = 1, nc, 1
      if rev then
        j1, j2, st = nc, 1, -1
      end
      for j = j1, j2, st do
        local c = horiz and z.cell[(j - 1) * z.nx + i] or z.cell[(i - 1) * z.nx + j]
        if c and c ~= -1 then
          prof[i] = rev and across[j + 1] or across[j]
          break
        end
      end
    end
    local function outer(p, q)
      if not p then
        return q
      end
      if not q then
        return p
      end
      return rev and math.max(p, q) or math.min(p, q)
    end
    local pts, ext = {}, nil
    for i = 1, na + 1 do
      local p, q = prof[i], prof[i - 1]
      if (p == nil) ~= (q == nil) or (p and q and math.abs(p - q) > 0.5) then
        pts[#pts + 1] = { pos = along[i], depth = outer(p, q) }
      end
      if p then
        ext = outer(ext, p)
      end
    end
    local f = {}                                       -- (pas de cote de moins de 15 cm : murs en biais)
    for k, p in ipairs(pts) do
      local l = f[#f]
      if not l or p.pos - l.pos >= 15 then
        f[#f + 1] = p
      elseif k == #pts and #f > 1 then
        p.depth = outer(p.depth, l.depth)
        f[#f] = p
      else
        l.depth = outer(l.depth, p.depth)
      end
    end
    return f, ext
  end

  local function dimData()
    local z = zones()
    if S.dimZ ~= z then
      S.dimZ, S.dimRuns, S.dimOut = z, {}, {}
      if z.nx > 0 then
        S.dimRuns = interiorRuns(z)
        for _, side in ipairs({ "top", "bottom", "left", "right" }) do
          local pts, ext = outline(z, side)
          S.dimOut[side] = { pts = pts, ext = ext }
        end
      end
    end
    return S.dimRuns, S.dimOut
  end

  local function textW(s, font)
    if S.G == ui then
      return ui.textWidth(s, font)
    end
    return S.G.textW(s, font)
  end

  -- Les cotes intérieures, les plus longues d'abord ; une cote dont le texte
  -- toucherait un autre texte (une cote, le nom d'une pièce) est omise.
  local function drawInteriorDims()
    local runs = {}
    for _, r in ipairs((dimData())) do runs[#runs + 1] = r end
    table.sort(runs, function(p, q) return p.b - p.a > q.b - q.a end)
    local boxes = {}
    local function free(x1, y1, x2, y2)
      for _, b in ipairs(boxes) do
        if x1 < b[3] and x2 > b[1] and y1 < b[4] and y2 > b[2] then
          return false
        end
      end
      boxes[#boxes + 1] = { x1, y1, x2, y2 }
      return true
    end
    if S.VV.areas ~= false or S.VV.surfaces ~= false then  -- les noms des pièces (et leurs surfaces)
      local named = {}
      for _, r in ipairs(S.home.rooms) do
        local id = H.zoneAt(zones(), r.x, r.y)
        local h = (id and not named[id]) and 13 or 5        -- un nom et sa surface, ou une étiquette
        if id then
          named[id] = true
        end
        local w = textW(r.name ~= "" and r.name or tr("room.noName"), ui.F.b) / 2
        boxes[#boxes + 1] = { sx(r.x) - w, sy(r.y) - h, sx(r.x) + w, sy(r.y) + h }
      end
    end
    -- une place pour la cote : sur sa face ou celle d'en face, le texte au
    -- milieu, ou plus près d'un bout
    local function place(r0, s, hw, hh)
      for _, r in ipairs({ r0, table.unpack(r0.alt or {}) }) do
        for _, t in ipairs({ 0.5, 0.3, 0.7, 0.15, 0.85 }) do
          local off = r.s * 10
          if r.vert then
            local X = sx(r.face) + off
            local cx, cy = X + r.s * 8, sy(r.a + (r.b - r.a) * t)
            if free(cx - hh, cy - hw, cx + hh, cy + hw) then
              return r, t
            end
          else
            local Y = sy(r.face) + off
            local cx, cy = sx(r.a + (r.b - r.a) * t), Y + r.s * 8
            if free(cx - hw, cy - hh, cx + hw, cy + hh) then
              return r, t
            end
          end
        end
      end
    end
    for _, r0 in ipairs(runs) do
      local L = r0.b - r0.a
      if L * view.z >= 18 then
        local s = m(L)
        local r, t = place(r0, s, textW(s, ui.F.s) / 2 + 1, 6)
        if r and r.vert then
          local X = sx(r.face) + r.s * 10
          dim(X, sy(r.a), X, sy(r.b), s, r.s, 0, t)
        elseif r then
          local Y = sy(r.face) + r.s * 10
          dim(sx(r.a), Y, sx(r.b), Y, s, 0, r.s, t)
        end
      end
    end
    for _, w in ipairs(S.home.walls) do                  -- les murs en biais : leur longueur
      if w.x1 ~= w.x2 and w.y1 ~= w.y2 then
        drawWallLength(w)
      end
    end
  end

  local EXTSTEP = 22                                   -- l'écart des rangées de cotes extérieures (px)

  -- Les ouvertures d'une façade (le dehors devant elles, de ce côté) :
  -- leurs bords { pos, depth }.
  local function facadeOpenings(z, side)
    local horiz = side == "top" or side == "bottom"
    local out = (side == "top" or side == "left") and -1 or 1
    local pts = {}
    for _, o in ipairs(S.home.openings) do
      if o.angle % 180 == (horiz and 0 or 90) then
        local h = hostOf(o)
        local ht = (h and h.thickness or 20) / 2
        local c, d = horiz and o.x or o.y, (horiz and o.y or o.x) + out * ht
        local id = horiz and H.cellAt(z, o.x, d + out * 2) or H.cellAt(z, d + out * 2, o.y)
        if id == -1 then
          pts[#pts + 1] = { pos = c - o.width / 2, depth = d }
          pts[#pts + 1] = { pos = c + o.width / 2, depth = d }
        end
      end
    end
    return pts
  end

  local function drawExteriorDims()
    local _, outs = dimData()
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
      local o = outs[side]
      if o and #o.pts >= 2 then
        local horiz = side == "top" or side == "bottom"
        local out = (side == "top" or side == "left") and -1 or 1
        local function S_(v) return horiz and sy(v) or sx(v) end    -- profondeur -> écran
        local function A_(v) return horiz and sx(v) or sy(v) end    -- long du côté -> écran
        local base = S_(o.ext)
        local chains = {}
        local ops = S.VV.opdims and facadeOpenings(S.dimZ, side) or {}
        if #ops > 0 then                              -- les ouvertures et les trumeaux, d'un coin à l'autre
          local all = {}
          for _, p in ipairs(o.pts) do all[#all + 1] = p end
          for _, p in ipairs(ops) do all[#all + 1] = p end
          table.sort(all, function(p, q) return p.pos < q.pos end)
          local c = {}
          for _, p in ipairs(all) do
            if #c == 0 or p.pos - c[#c].pos >= 3 then
              c[#c + 1] = p
            end
          end
          chains[#chains + 1] = c
        end
        chains[#chains + 1] = o.pts                     -- le contour
        if #o.pts > 2 then   -- le total
          chains[#chains + 1] = { o.pts[1], o.pts[#o.pts] }
        end
        local rows = {}
        for k, c in ipairs(chains) do rows[k] = { base + out * EXTSTEP * k, c } end
        for _, row in ipairs(rows) do
          local Rw, P = row[1], row[2]
          for k, p in ipairs(P) do
            if S.VV.dimlines then                         -- trait de rappel
              local d0, q = S_(p.depth) + out * 4, A_(p.pos)
              if horiz then
                S.G.line(q, d0, q, Rw + out * 4, DIMLINE, 1)
              else
                S.G.line(d0, q, Rw + out * 4, q, DIMLINE, 1)
              end
            end
            if k > 1 then
              local a, b = P[k - 1].pos, p.pos
              local txt = (b - a) * view.z >= 17 and m(b - a) or nil
              if horiz then
                dim(A_(a), Rw, A_(b), Rw, txt, 0, out)
              else
                dim(Rw, A_(a), Rw, A_(b), txt, out, 0)
              end
            end
          end
        end
      end
    end
  end

  S.drawInteriorDims = drawInteriorDims
  S.drawExteriorDims = drawExteriorDims
end
