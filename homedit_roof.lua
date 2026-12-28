-- ============================================================
-- HOMEDIT_ROOF - la hauteur sous le toit, pour la surface habitable : la
-- même forme de toit que la vue 3D (homedit3d.html : roofField, roofCeiling ;
-- à changer aux deux endroits).
--   require("homedit_roof")(S)   -> S.lowAreas, S.minHeightLine
-- Une surface n'est habitable que si le plafond y atteint la hauteur
-- minimale ; sinon ce n'est que de la surface au sol (tous les niveaux).
-- ============================================================
local H = require("homedit_file")

local floor, ceil, min, max, abs, huge = math.floor, math.ceil, math.min, math.max, math.abs, math.huge
local SAMPLE = 10                 -- le pas des mesures (cm)

-- Des combles : un niveau sans mur extérieur épais, au-dessus d'un étage plein.
local function isAttic(L)
  if L.elevation <= 0 or #L.walls == 0 then
    return false
  end
  for _, w in ipairs(L.walls) do
    if w.thickness >= 12 and not w.partition then   -- (une cloison, même épaisse, ne porte pas le toit)
      return false
    end
  end
  return true
end

-- Le niveau qui porte le toit : l'étage plein le plus haut.
local function groundLevel(home)
  local full, any
  for _, L in ipairs(home.levels) do
    if #L.walls > 0 then
      any = any or L
      if not isAttic(L) then
        full = L
      end
    end
  end
  return full or any
end

-- Toit multipente : t (0 au bord, 1 à la faîtière) sur une grille.
local function multiField(L, roof, marks)
  local Z = H.zones({ walls = L.walls, rooms = {} })
  if Z.nx == 0 then
    return nil
  end
  local X, Y, nx, ny, cell, over = Z.xs, Z.ys, Z.nx, Z.ny, Z.cell, roof.overhang or 30
  local rects = {}
  local a, b, c, d = huge, huge, -huge, -huge
  for j = 1, ny do
    for i = 1, nx do
      if cell[(j - 1) * nx + i] ~= -1 then
        local q = { X[i] - over, Y[j] - over, X[i + 1] + over, Y[j + 1] + over }
        rects[#rects + 1] = q
        a, b, c, d = min(a, q[1]), min(b, q[2]), max(c, q[3]), max(d, q[4])
      end
    end
  end
  if #rects == 0 then
    return nil
  end
  local step = max(10, max(c - a, d - b) / 400)
  local w, h = ceil((c - a) / step), ceil((d - b) / step)
  local function round(v) return floor(v + 0.5) end
  local inside = {}                                   -- les cases sous le toit (indices dès 0)
  for _, q in ipairs(rects) do
    local i0, i1 = max(0, round((q[1] - a) / step)), min(w, round((q[3] - a) / step))
    local j0, j1 = max(0, round((q[2] - b) / step)), min(h, round((q[4] - b) / step))
    for j = j0, j1 - 1 do
      for i = i0, i1 - 1 do inside[j * w + i] = true end
    end
  end
  local W, HH = w + 1, h + 1
  local t = {}
  for k = 0, W * HH - 1 do t[k] = 0 end

  -- les ailes : les plus grands rectangles contenus, larges d'au moins 2 m
  local minSide, wings, col = ceil(200 / step), {}, {}
  for i = 0, w do col[i] = 0 end
  for j = 0, h - 1 do
    for i = 0, w - 1 do col[i] = inside[j * w + i] and col[i] + 1 or 0 end
    local open = {}
    for i = 0, w do
      local i0 = i
      while #open > 0 and open[#open].n >= col[i] do
        local q = table.remove(open)
        i0 = q.i
        if q.n ~= col[i] then
          local down = j + 1 < h                      -- pourrait descendre : pas encore maximal
          local k = q.i
          while down and k < i do
            down = inside[(j + 1) * w + k] == true
            k = k + 1
          end
          if not down and min(q.n, i - q.i) >= minSide then
            wings[#wings + 1] = { [0] = q.i, j + 1 - q.n, i, j + 1 }
          end
        end
      end
      if col[i] > 0 and not (#open > 0 and open[#open].n == col[i]) then
        open[#open + 1] = { i = i0, n = col[i] }
      end
    end
  end
  if #wings == 0 then
    return nil
  end

  local parts = {}
  for _, r in ipairs(wings) do
    parts[#parts + 1] = { r = r, m = min(r[2] - r[0], r[3] - r[1]) / 2 }
  end
  local function side(q, k) return q.r[k + 2] - q.r[k] end
  local function shared(p, q, k) return min(p.r[k + 2], q.r[k + 2]) - max(p.r[k], q.r[k]) end
  local function long(q) return max(side(q, 0), side(q, 1)) / min(side(q, 0), side(q, 1)) end
  -- le sens du faîtage (u : 0 est-ouest, 1 nord-sud)
  for _, q in ipairs(parts) do q.u = side(q, 0) >= side(q, 1) and 0 or 1 end
  for _, q in ipairs(parts) do
    if long(q) < 1.25 then
      local best, area = nil, 0
      for _, o in ipairs(parts) do
        local s = max(0, shared(o, q, 0)) * max(0, shared(o, q, 1))
        if long(o) >= 1.25 and s > area then
          best, area = o, s
        end
      end
      if best then
        q.u = best.u
      end
    end
  end
  -- des ailes parallèles qui se recouvrent : un même corps, une seule ligne de faîte
  local group = {}
  for n = 1, #parts do group[n] = n end
  local function root(n)
    if group[n] ~= n then
      group[n] = root(group[n])
    end
    return group[n]
  end
  for n, p in ipairs(parts) do
    for k, q in ipairs(parts) do
      if k > n and p.u == q.u and shared(p, q, p.u) > 0 and shared(p, q, 1 - p.u) > min(p.m, q.m) then
        group[root(k)] = root(n)
      end
    end
  end
  for n, q in ipairs(parts) do
    local v = 1 - q.u
    q.mates = {}
    local main
    for k, o in ipairs(parts) do
      if root(k) == root(n) then
        q.mates[#q.mates + 1] = o
        if not main or o.m > main.m then
          main = o
        end
      end
    end
    q.vr = (main.r[v] + main.r[v + 2]) / 2
    if q.vr <= q.r[v] + 2 or q.vr >= q.r[v + 2] - 2 then
      q.vr = (q.r[v] + q.r[v + 2]) / 2
    end
  end

  -- les poinçons : chacun porte la pointe de faîtière la plus proche
  for _, mark in ipairs(marks) do
    local p = { [0] = (mark.x - a) / step, (mark.y - b) / step }
    local host, hd
    for _, q in ipairs(parts) do
      if p[0] >= q.r[0] and p[0] <= q.r[2] and p[1] >= q.r[1] and p[1] <= q.r[3] then
        local u = q.u
        local function at(x)
          local e = {}
          e[u], e[1 - u] = x, q.vr
          return math.sqrt((p[0] - e[0]) ^ 2 + (p[1] - e[1]) ^ 2)
        end
        local far = min(at(q.r[u] + q.m), at(q.r[u + 2] - q.m))
        if not host or far < hd or (far == hd and q.m > host.m) then
          host, hd = q, far
        end
      end
    end
    if host then
      local u, main = host.u, host.mates[1]
      local v = 1 - u
      for _, o in ipairs(host.mates) do
        if o.m > main.m then main = o end
      end
      local last = p[u] > (main.r[u] + main.r[u + 2]) / 2 and "peak1" or "peak0"
      -- en travers, la pointe reste au milieu de la largeur ; seulement pour les
      -- parties où il est (pas une partie qui commence plus loin), et de deux
      -- pointes du même côté, la plus éloignée
      for _, q in ipairs(host.mates) do
        if p[u] > q.r[u] and p[u] < q.r[u + 2] then
          if q[last] == nil then q[last] = p[u]
          elseif last == "peak0" then q[last] = min(q[last], p[u])
          else q[last] = max(q[last], p[u]) end
        end
      end
    end
  end

  local half, roofed = 0, {}
  for _, q in ipairs(parts) do
    local i0, j0, i1, j1 = q.r[0], q.r[1], q.r[2], q.r[3]
    local u, vr = q.u, q.vr
    local v = 1 - u
    local function ending(at)                         -- le retrait de la croupe au bord at
      if #q.mates > 1 then
        local best = huge
        for _, o in ipairs(q.mates) do
          if abs(o.r[at] - q.r[at]) <= 3 then best = min(best, o.m) end
        end
        return best
      end
      local best = q.m
      for _, o in ipairs(parts) do
        if abs(o.r[at] - q.r[at]) <= 3 and o.r[v] < q.r[v + 2] and o.r[v + 2] > q.r[v] then
          best = max(best, o.m)
        end
      end
      return best
    end
    local e0, e1 = ending(u), ending(u + 2)
    for _, o in ipairs(parts) do                      -- une aile en travers va jusqu'à sa faîtière
      if o.u ~= u and o.m >= q.m and shared(o, q, 0) > 0 and shared(o, q, 1) > 0
         and vr >= o.r[v] and vr <= o.r[v + 2] then
        if o.vr > q.r[u] and o.vr < q.r[u] + e0 then e0 = o.vr - q.r[u] end
        if o.vr < q.r[u + 2] and o.vr > q.r[u + 2] - e1 then e1 = q.r[u + 2] - o.vr end
      end
    end
    local len = q.r[u + 2] - q.r[u]
    if e0 + e1 > len then
      e0, e1 = len / 2, len / 2
    end
    if q.peak0 or q.peak1 then
      local function fit(x) return max(1, min(len - 1, x)) end
      if q.peak0 then e0 = fit(q.peak0 - q.r[u]) end
      if q.peak1 then e1 = fit(q.r[u + 2] - q.peak1) end
      -- sans jamais couper la faîtière d'une aile en travers (si elle passe
      -- dans celle-ci : une faîtière à côté ne ramène pas la croupe au mur)
      for _, o in ipairs(parts) do
        if o.u ~= u and shared(o, q, 0) > 0 and shared(o, q, 1) > 0 and vr >= o.r[v] and vr <= o.r[v + 2]
           and o.vr > q.r[u] and o.vr < q.r[u + 2] then
          if o.vr < (q.r[u] + q.r[u + 2]) / 2 then
            if q.peak0 then e0 = min(e0, fit(o.vr - q.r[u])) end
          elseif q.peak1 then
            e1 = min(e1, fit(q.r[u + 2] - o.vr))
          end
        end
      end
      if e0 + e1 > len then
        if not q.peak1 then
          e1 = len - e0
        elseif not q.peak0 then
          e0 = len - e1
        else
          e0, e1 = len / 2, len / 2
        end
      end
    end
    q.ridge = {}
    q.ridge[v], q.ridge[v + 2] = vr, vr
    q.ridge[u], q.ridge[u + 2] = q.r[u] + e0, q.r[u + 2] - e1
    half = max(half, q.m)
    for j = j0, j1 do
      for i = i0, i1 do
        local k = j * W + i
        local p = { [0] = i, j }
        t[k] = max(t[k], min(1, (p[v] - q.r[v]) / (vr - q.r[v]), (q.r[v + 2] - p[v]) / (q.r[v + 2] - vr),
                             (p[u] - q.r[u]) / e0, (q.r[u + 2] - p[u]) / e1))
        if i < i1 and j < j1 then
          roofed[j * w + i] = true
        end
      end
    end
  end
  local function at(i, j) return i >= 0 and j >= 0 and i < w and j < h and roofed[j * w + i] == true end

  -- les faîtes des ailes qui ne se touchent pas sont reliés, à la même hauteur
  local ridges = {}
  for _, q in ipairs(parts) do ridges[#ridges + 1] = { r = q.ridge, m = q.m } end
  local function gap(p, q)
    return math.sqrt(max(0, p[0] - q[2], q[0] - p[2]) ^ 2 + max(0, p[1] - q[3], q[1] - p[3]) ^ 2)
  end
  local done, links = { table.remove(ridges, 1) }, {}
  while #ridges > 0 do
    local best
    for n, q in ipairs(ridges) do
      for _, p in ipairs(done) do
        local g = gap(p.r, q.r)
        if not best or g < best.g then best = { g = g, p = p, q = q, n = n } end
      end
    end
    local p, q = best.p, best.q
    table.remove(ridges, best.n)
    done[#done + 1] = q
    if best.g >= 0.01 then
      local function near(k)                          -- les deux points les plus proches
        if p.r[k] > q.r[k + 2] then
          return p.r[k], q.r[k + 2]
        elseif q.r[k] > p.r[k + 2] then
          return p.r[k + 2], q.r[k]
        end
        local m = (max(p.r[k], q.r[k]) + min(p.r[k + 2], q.r[k + 2])) / 2
        return m, m
      end
      local x0, x1 = near(0)
      local y0, y1 = near(1)
      local lo, m = min(p.m, q.m), max(p.m, q.m)
      links[#links + 1] = { r = { min(x0, x1), y0, max(x0, x1), y0 }, m = m, lo = lo }
      links[#links + 1] = { r = { x1, min(y0, y1), x1, max(y0, y1) }, m = m, lo = lo }
    end
  end
  if #links > 0 then
    local edge = {}                                   -- distance au bord du toit (en cases)
    for j = 0, HH - 1 do
      for i = 0, W - 1 do
        edge[j * W + i] = (at(i - 1, j - 1) and at(i, j - 1) and at(i - 1, j) and at(i, j)) and 1e9 or 0
      end
    end
    local function from(k, i, j)
      if i >= 0 and j >= 0 and i < W and j < HH then edge[k] = min(edge[k], edge[j * W + i] + 1) end
    end
    for j = 0, HH - 1 do
      for i = 0, W - 1 do
        local k = j * W + i
        from(k, i - 1, j); from(k, i - 1, j - 1); from(k, i, j - 1); from(k, i + 1, j - 1)
      end
    end
    for j = HH - 1, 0, -1 do
      for i = W - 1, 0, -1 do
        local k = j * W + i
        from(k, i + 1, j); from(k, i + 1, j + 1); from(k, i, j + 1); from(k, i - 1, j + 1)
      end
    end
    for _, l in ipairs(links) do
      local r = l.r
      for k = 0, W * HH - 1 do
        local i, j = k % W, k // W
        local dd = max(r[1] - i, i - r[3], r[2] - j, j - r[4], 0)
        t[k] = max(t[k], min(1 - dd / l.m, edge[k] / l.lo))
      end
    end
  end

  local rise = roof.height
  local slope = rise / (half * step - over)
  local eave = L.elevation + L.height - over * slope + 6
  local top = L.elevation + L.height + rise - eave
  local function get(i, j) return t[max(0, min(h, j)) * W + max(0, min(w, i))] end
  return function(x, z)                               -- la hauteur du dessous du toit
    local u, v = (x - a) / step, (z - b) / step
    local i, j = floor(u), floor(v)
    local fu, fv = u - i, v - j
    local s = (get(i, j) * (1 - fu) + get(i + 1, j) * fu) * (1 - fv)
              + (get(i, j + 1) * (1 - fu) + get(i + 1, j + 1) * fu) * fv
    return eave + s * top
  end
end

-- Toits 2 et 4 pans : sur le rectangle qui entoure les murs.
local function panField(L, roof)
  local a, b, c, d = huge, huge, -huge, -huge
  for _, w in ipairs(L.walls) do
    local h = w.thickness / 2
    a, c = min(a, w.x1 - h, w.x2 - h), max(c, w.x1 + h, w.x2 + h)
    b, d = min(b, w.y1 - h, w.y2 - h), max(d, w.y1 + h, w.y2 + h)
  end
  if a == huge then
    return nil
  end
  local slope = roof.height / (min(c - a, d - b) / 2)
  local alongX = c - a >= d - b
  local top = L.elevation + L.height
  return function(x, z)
    local dist = alongX and min(z - b, d - z) or min(x - a, c - x)
    if roof.shape == "4" then
      dist = min(dist, x - a, c - x, z - b, d - z)
    end
    return top + max(0, dist) * slope
  end
end

return function(S)
  -- Les poinçons posés sur le plan (à n'importe quel niveau), et leur signature.
  local function apex()
    H.syncLevel(S.home)
    local marks, sig = {}, {}
    for _, L in ipairs(S.home.levels) do
      for _, f in ipairs(L.furniture or {}) do
        if f.obj == "divers/faitiere" then
          marks[#marks + 1] = f
          sig[#sig + 1] = f.x .. "," .. f.y
        end
      end
    end
    return marks, table.concat(sig, " ")
  end
  S.apex = apex

  local field, fieldSig                                -- le toit calculé, et ce qui l'a donné
  local lows = setmetatable({}, { __mode = "k" })     -- par zones : { sig, low }
  local lines = setmetatable({}, { __mode = "k" })    -- par zones : { sig, segments }

  -- La hauteur libre au-dessus du sol du niveau L : f(x, y), et la signature
  -- de ce qui la donne. Partout le plafond est à la hauteur des murs ; sous le
  -- toit, c'est le plus bas des deux.
  local function clearance(L)
    local home = S.home
    local roof = home.roof
    local function flat()
      local height = L.height
      return function() return height end, "plat|" .. height .. "|" .. S.U.minHeight
    end
    if not roof then
      return flat()
    end
    H.syncLevel(home)
    local base = groundLevel(home)
    if not base or L.elevation < base.elevation + base.height then
      return flat()
    end
    local t = { roof.shape, roof.height, roof.thickness, roof.overhang or 30, base.elevation, base.height }
    for _, w in ipairs(base.walls) do t[#t + 1] = w.x1 .. "," .. w.y1 .. "," .. w.x2 .. "," .. w.y2 .. "," .. w.thickness end
    local marks, at = apex()
    t[#t + 1] = at
    local sig = table.concat(t, ";")
    if sig ~= fieldSig then
      local build = roof.shape == "multi" and multiField or panField
      field, fieldSig = build(base, roof, marks), sig
    end
    if not field then
      return flat()
    end
    local top, elevation, height = field, L.elevation, L.height
    local th = roof.thickness
    local function under(x, y)     -- le plafond : l'épaisseur est prise perpendiculairement au pan
      local gx = (top(x + 5, y) - top(x - 5, y)) / 10
      local gy = (top(x, y + 5) - top(x, y - 5)) / 10
      return top(x, y) - th * math.sqrt(1 + gx * gx + gy * gy)
    end
    return function(x, y) return min(height, under(x, y) - elevation) end,
           sig .. "|" .. elevation .. "|" .. height .. "|" .. S.U.minHeight
  end

  -- La surface (cm²) sous la hauteur minimale de chaque zone de Z, niveau L.
  local function lowAreas(L, Z)
    local f, sig = clearance(L)
    if not f or Z.nx == 0 then
      return nil
    end
    local c = lows[Z]
    if c and c.sig == sig then
      return c.low
    end
    local minH, low = S.U.minHeight, {}
    for j = 1, Z.ny do
      local y1, y2 = Z.ys[j], Z.ys[j + 1]
      for i = 1, Z.nx do
        local id = Z.cell[(j - 1) * Z.nx + i]
        if id > 0 then
          local x1, x2 = Z.xs[i], Z.xs[i + 1]
          local n, m = max(1, ceil((x2 - x1) / SAMPLE)), max(1, ceil((y2 - y1) / SAMPLE))
          local dx, dy, count = (x2 - x1) / n, (y2 - y1) / m, 0
          for q = 1, m do
            for p = 1, n do
              if f(x1 + (p - 0.5) * dx, y1 + (q - 0.5) * dy) < minH then count = count + 1 end
            end
          end
          low[id] = (low[id] or 0) + count * dx * dy
        end
      end
    end
    lows[Z] = { sig = sig, low = low }
    return low
  end

  -- La limite de la hauteur minimale dans les pièces du niveau L : des petits
  -- segments { x1, y1, x2, y2 } (cm).
  local function minHeightLine(L, Z)
    local f, sig = clearance(L)
    if not f or Z.nx == 0 then
      return nil
    end
    local c = lines[Z]
    if c and c.sig == sig then
      return c.segments
    end
    local minH, segs = S.U.minHeight, {}
    local x0, y0 = Z.xs[1], Z.ys[1]
    local n, m = ceil((Z.xs[Z.nx + 1] - x0) / SAMPLE), ceil((Z.ys[Z.ny + 1] - y0) / SAMPLE)
    local prev
    for j = 0, m do
      local row = {}
      for i = 0, n do row[i] = f(x0 + i * SAMPLE, y0 + j * SAMPLE) - minH end
      if prev then
        for i = 0, n - 1 do
          local X, Y = x0 + i * SAMPLE, y0 + (j - 1) * SAMPLE
          local v = { prev[i], prev[i + 1], row[i + 1], row[i] }
          local px, py = { X, X + SAMPLE, X + SAMPLE, X }, { Y, Y, Y + SAMPLE, Y + SAMPLE }
          local cut = {}
          for k = 1, 4 do
            local l = k % 4 + 1
            if (v[k] < 0) ~= (v[l] < 0) then
              local s = v[k] / (v[k] - v[l])
              cut[#cut + 1] = { px[k] + (px[l] - px[k]) * s, py[k] + (py[l] - py[k]) * s }
            end
          end
          for k = 1, #cut - 1, 2 do
            local p, q = cut[k], cut[k + 1]
            local id = H.cellAt(Z, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2)
            if id and id > 0 then
              segs[#segs + 1] = { p[1], p[2], q[1], q[2] }
            end
          end
        end
      end
      prev = row
    end
    lines[Z] = { sig = sig, segments = segs }
    return segs
  end

  S.lowAreas = lowAreas
  S.minHeightLine = minHeightLine
end
