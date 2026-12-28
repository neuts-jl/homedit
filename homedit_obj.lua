-- ============================================================
-- HOMEDIT_OBJ - la gestion des objets de homedit (mobilier, équipements) :
-- lecture et contrôle de la bibliothèque, dessin, pose, barre des objets.
--   require("homedit_obj")(S)   -> S.O, S.drawFurniture, S.fitToWall...
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
local H = require("homedit_file")

return function(S)
  local ui, tr, view, cv = S.ui, S.tr, S.view, S.cv
  local mix = ui.mix
  local PAPER, DIM = S.PAPER, S.DIM
  local sx, sy, cs = S.sx, S.sy, S.cs
  local segDist, wallLen, sizeText = S.segDist, S.wallLen, S.sizeText
  local LIB = { cats = {}, byKey = {}, errors = {} }   -- la bibliothèque (dossier objects)
  local lang                                           -- la langue des noms

  local function R(v)
    return math.floor(v + 0.5)
  end

  -- ------------------------------------------------------------
  -- Contrôle des objets lus (un fichier *.homeditobj vient d'ailleurs)
  -- ------------------------------------------------------------
  local MAXCOORD = 100000          -- coordonnées et angles d'une forme
  local MAXPOINTS = 1000           -- points d'un polygone
  local MAXSHAPES = 500            -- formes d'un objet
  local MAXOBJECTS = 1000          -- objets d'un fichier
  local MAXSTEPS = 5000000         -- instructions Lua pour lire un fichier
  -- le nombre de valeurs de chaque forme (poly : à part)
  local SHAPEARGS = { rect = 4, circle = 3, ellipse = 4, arc = 5, line = 4 }

  -- Un nombre fini, pas trop grand (NaN : la comparaison est fausse).
  local function isNum(v)
    return type(v) == "number" and math.abs(v) <= MAXCOORD
  end

  local function validShape(s)
    if type(s) ~= "table" then
      return false
    end
    local n = SHAPEARGS[s[1]]
    if s[1] == "poly" then
      n = #s - 1
      if n < 4 or n % 2 ~= 0 or n > 2 * MAXPOINTS then
        return false
      end
    elseif not n then
      return false
    end
    for i = 2, n + 1 do
      if not isNum(s[i]) then
        return false
      end
    end
    if s.r ~= nil and not isNum(s.r) then
      return false
    end
    return s.w == nil or isNum(s.w)
  end

  local function validSize(v)
    v = tonumber(v)
    if v and v > 0 and v <= H.MAXSIZE then
      return v
    end
  end

  -- Les formes valables d'un objet, et le nombre de celles qui sont refusées.
  local function cleanShapes(list)
    local r, bad = {}, 0
    if type(list) ~= "table" then
      return r, bad
    end
    for i, s in ipairs(list) do
      if i <= MAXSHAPES and validShape(s) then
        s._pts, s._closed = nil, nil           -- (calculés par shapePts seulement)
        r[#r + 1] = s
      else
        bad = bad + 1
      end
    end
    return r, bad
  end

  -- Exécute le texte d'un fichier d'objets : sans bibliothèques, et arrêté
  -- s'il dépasse MAXSTEPS instructions (boucle sans fin).
  local function runSandbox(src, name)
    local chunk, err = load(src, "=" .. name, "t", {})
    if not chunk then
      return false, err
    end
    local co = coroutine.create(chunk)
    debug.sethook(co, function() error("too many instructions", 0) end, "", MAXSTEPS)
    local ok, t = coroutine.resume(co)
    return ok and coroutine.status(co) == "dead", t
  end

  -- ------------------------------------------------------------
  -- Objets (mobilier, équipements) : la bibliothèque est faite des fichiers
  -- *.homeditobj du dossier objects (un fichier par catégorie, en Lua ;
  -- voir objects/sejour.homeditobj). Un objet posé : { obj = "fichier/id",
  -- name, x, y (centre), angle, width, depth, flipH }.
  -- ------------------------------------------------------------
  local OBJDIR = S.APPDIR .. "objects/"
  local OBJEXT = ".homeditobj"
  local FURN_LINE = { 70, 76, 88 }
  local FURN_FILL = { 255, 255, 255 }

  -- Les fichiers *ext d'un dossier (aucun si le dossier n'existe pas).
  local function listFiles(dir, ext)
    local lfs = require("lfs")
    local files = {}
    local root = dir:gsub("[/\\]$", "")
    if lfs.attributes(root, "mode") ~= "directory" then
      return files
    end
    for f in lfs.dir(root) do
      if f:lower():sub(-#ext) == ext and lfs.attributes(dir .. f, "mode") == "file" then
        files[#files + 1] = f
      end
    end
    table.sort(files)
    return files
  end

  -- Les noms des catégories et des objets dans la langue (sections
  -- categories, objects ; sinon ceux des fichiers : name0).
  local function applyObjNames()
    local cn = lang and lang:section("categories") or {}
    local on = lang and lang:section("objects") or {}
    for _, cat in ipairs(LIB.cats) do
      cat.name0 = cat.name0 or cat.name
      cat.name = cn[cat.file] or cat.name0
      for _, d in ipairs(cat.objects) do
        d.name0 = d.name0 or d.name
        d.name = on[d.key] or d.name0
      end
    end
    local p = LIB.byKey["divers/faitiere"]     -- (hors des listes : nommé à part)
    if p then
      p.name0 = p.name0 or p.name
      p.name = on[p.key] or p.name0
    end
  end

  -- (Re)lit la bibliothèque d'objets.
  local function loadObjects()
    LIB = { cats = {}, byKey = {}, errors = {} }
    for _, f in ipairs(listFiles(OBJDIR, OBJEXT)) do
      local fh = io.open(OBJDIR .. f, "rb")
      local src = fh and fh:read("a")
      if fh then
        fh:close()
      end
      local ok, t = runSandbox(src or "", f)
      if ok and type(t) == "table" and type(t.objects) == "table" then
        local base = f:sub(1, #f - #OBJEXT)
        local cat = { file = base, name = tostring(t.name or base), order = tonumber(t.order) or 100, objects = {} }
        local refused = 0                       -- (objets et formes non valables)
        for i, o in ipairs(t.objects) do
          local width = type(o) == "table" and validSize(o.width)
          local depth = type(o) == "table" and validSize(o.depth)
          if i <= MAXOBJECTS and width and depth then
            local shapes, bad = cleanShapes(o.shapes)
            refused = refused + bad
            local d = { key = base .. "/" .. tostring(o.id or i), name = tostring(o.name or o.id or tr("obj.default", i)),
                        width = width, depth = depth, color = o.color, shapes = shapes, cat = cat }
            if d.key ~= "divers/faitiere" then   -- (le poinçon : un outil de toiture, pas un objet)
              cat.objects[#cat.objects + 1] = d
            end
            LIB.byKey[d.key] = d
          else
            refused = refused + 1
          end
        end
        if #cat.objects > 0 then
          LIB.cats[#LIB.cats + 1] = cat
        end
        if refused > 0 then
          LIB.errors[#LIB.errors + 1] = f .. " : " .. tr("obj.invalid", refused)
        end
      else
        LIB.errors[#LIB.errors + 1] = f .. " : " .. tostring(t or tr("obj.notTable"))
      end
    end
    applyObjNames()
    table.sort(LIB.cats, function(a, b)
      if a.order ~= b.order then
        return a.order < b.order
      end
      return a.name < b.name
    end)
  end

  -- Les points (u, v) d'une forme, et si elle est fermée (gardés dans la forme).
  local function shapePts(s)
    if s._pts then
      return s._pts, s._closed
    end
    local k, p, closed = s[1], {}, true
    local function add(u, v) p[#p + 1] = tonumber(u) or 0; p[#p + 1] = tonumber(v) or 0 end
    local function oval(cu, cv, ru, rv, a1, a2, n)
      for i = 0, n do
        local a = math.rad(a1 + (a2 - a1) * i / n)
        add(cu + ru * math.cos(a), cv + rv * math.sin(a))
      end
    end
    if k == "rect" then
      local u1, v1, u2, v2 = math.min(s[2], s[4]), math.min(s[3], s[5]), math.max(s[2], s[4]), math.max(s[3], s[5])
      local r = math.min(tonumber(s.r) or 0, (u2 - u1) / 2, (v2 - v1) / 2)
      if r <= 0 then
        add(u1, v1)
        add(u2, v1)
        add(u2, v2)
        add(u1, v2)
      else
        oval(u2 - r, v1 + r, r, r, -90, 0, 10)
        oval(u2 - r, v2 - r, r, r, 0, 90, 10)   -- (coins arrondis)
        oval(u1 + r, v2 - r, r, r, 90, 180, 10)
        oval(u1 + r, v1 + r, r, r, 180, 270, 10)
      end
    elseif k == "circle" then
      oval(s[2], s[3], s[4], s[4], 0, 360, 48)
      p[#p] = nil
      p[#p] = nil
    elseif k == "ellipse" then
      oval(s[2], s[3], s[4], s[5], 0, 360, 48)
      p[#p] = nil
      p[#p] = nil
    elseif k == "arc" then
      local n = math.max(2, math.ceil(math.abs((s[6] or 0) - (s[5] or 0)) / 10))
      oval(s[2], s[3], s[4], s[4], s[5] or 0, s[6] or 0, n)
      closed = false
    elseif k == "line" then
      add(s[2], s[3])
      add(s[4], s[5])
      closed = false
    elseif k == "poly" then
      for i = 2, #s do p[#p + 1] = tonumber(s[i]) or 0 end
      closed = not s.open
    end
    s._pts, s._closed = p, closed
    return p, closed
  end

  -- (u, v) de l'objet -> écran, pour l'objet f (posé), de définition def.
  local function furnXf(f, def)
    local W0, D0 = def and def.width or f.width, def and def.depth or f.depth
    local kx, ky = f.width / W0, f.depth / D0
    local ca, sa = cs(f.angle)
    local fl = f.flipH and -1 or 1
    return function(u, v)
      local a, b = (u - W0 / 2) * kx * fl, (v - D0 / 2) * ky
      return sx(f.x + a * ca - b * sa), sy(f.y + a * sa + b * ca)
    end
  end

  -- Dessine les formes de def par la transformation T ; hi : choisi, ghost : en aperçu.
  -- À l'écran : remplissages et traits lissés (ui.aaFill / ui.aaStroke, sans
  -- arrondi au pixel) ; dans le PDF : tels quels.
  local function drawShapes(def, T, hi, ghost, lw)
    -- Un cercle ou une ellipse par l'ellipse native de l'écran (bien ronde même
    -- petite ; un polygone a ses points arrondis au pixel), si ses axes restent
    -- droits (objet tourné de 0, 90, 180, 270°) ou si c'est un cercle.
    -- -> true si la forme est dessinée.
    local function drawRound(s, T, own, line, hi, ghost, lw)
      local cu, cw, ru = tonumber(s[2]) or 0, tonumber(s[3]) or 0, tonumber(s[4]) or 0
      local rv = s[1] == "circle" and ru or (tonumber(s[5]) or 0)
      local X, Y = T(cu, cw)
      local ax, ay = T(cu + ru, cw)
      local bx, by = T(cu, cw + rv)
      local dax, day, dbx, dby = ax - X, ay - Y, bx - X, by - Y
      local la, lb = math.sqrt(dax * dax + day * day), math.sqrt(dbx * dbx + dby * dby)
      local aligned = math.abs(day) <= 0.01 * la or math.abs(dax) <= 0.01 * la
      local round = math.abs(la - lb) <= 0.01 * math.max(la, lb)
      if not (aligned or round) then
        return false
      end
      local rx, ry = math.abs(dax) + math.abs(dbx), math.abs(day) + math.abs(dby)
      if not aligned then
        rx, ry = la, la
      end
      if s.fill then
        local fc = (type(s.fill) == "string" and H.hexColor(s.fill)) or own
        if ghost then
          fc = mix(fc, PAPER, 0.5)
        end
        ui.ellipse(X, Y, rx, ry, fc)
      end
      if s.stroke ~= false then
        ui.ellipse(X, Y, rx, ry, line, (tonumber(s.w) or 1) * (lw or 1) + (hi and 1 or 0))
      end
      return true
    end
    local G = S.G
    local line = hi and ui.P.accent or FURN_LINE
    if ghost then
      line = mix(ui.P.accent, PAPER, 0.35)
    end
    local own = def and H.hexColor(def.color) or FURN_FILL
    local smooth = G == ui and ui.aaStroke ~= nil
    for _, s in ipairs(def.shapes) do
      local done = false
      if smooth and ui.ellipse and (s[1] == "circle" or s[1] == "ellipse") then
        done = drawRound(s, T, own, line, hi, ghost, lw)
      end
      if not done then
        local pts, closed = shapePts(s)
        if #pts >= 4 then
          local sp = {}
          for i = 1, #pts - 1, 2 do
            local X, Y = T(pts[i], pts[i + 1])
            sp[#sp + 1] = X
            sp[#sp + 1] = Y
          end
          if closed and s.fill and #sp >= 6 then
            local fc = (type(s.fill) == "string" and H.hexColor(s.fill)) or own
            if ghost then
              fc = mix(fc, PAPER, 0.5)
            end
            if smooth then
              ui.aaFill({ sp }, fc)
            else
              G.poly(sp, fc)
            end
          end
          if s.stroke ~= false then
            local w = (tonumber(s.w) or 1) * (lw or 1) + (hi and 1 or 0)
            if smooth then
              ui.aaStroke(sp, closed, line, w)
            else
              local n = #sp
              for i = 1, n - 3, 2 do
                G.line(sp[i], sp[i + 1], sp[i + 2], sp[i + 3], line, w)
              end
              if closed and n >= 6 then
                G.line(sp[n - 1], sp[n], sp[1], sp[2], line, w)
              end
            end
          end
        end
      end
    end
  end

  local function drawFurniture(f, hi, ghost)
    local G = S.G
    if G == ui then                                  -- hors de la vue : rien à dessiner
      local r = (math.abs(f.width) + math.abs(f.depth)) / 2 * view.z + 4
      local X, Y = sx(f.x), sy(f.y)
      if X + r < cv.x1 or X - r > cv.x2 or Y + r < cv.y1 or Y - r > cv.y2 then
        return
      end
    end
    local def = LIB.byKey[f.obj]
    local T = furnXf(f, def)
    if def then
      drawShapes(def, T, hi, ghost, G ~= ui and 0.6 or 1)   -- (dans le PDF : des traits plus fins)
    else                                             -- (un objet dont le fichier manque : son rectangle et son nom)
      drawShapes({ shapes = { { "rect", 0, 0, f.width, f.depth, fill = true } } }, T, hi, ghost)
      G.text(f.name or "?", sx(f.x), sy(f.y), DIM, ui.F.s, "c")
    end
  end

  -- L'objet choisi : un cadre autour.
  local function drawFurnitureSel(f)
    local G = S.G
    local pad = 4 / view.z
    local ca, sa = cs(f.angle)
    local hw, hd = f.width / 2 + pad, f.depth / 2 + pad
    local function P_(a, b) return sx(f.x + a * ca - b * sa), sy(f.y + a * sa + b * ca) end
    local pts = { { P_(-hw, -hd) }, { P_(hw, -hd) }, { P_(hw, hd) }, { P_(-hw, hd) } }
    for k = 1, 4 do
      local a, b = pts[k], pts[k % 4 + 1]
      G.line(a[1], a[2], b[1], b[2], ui.P.accent, 1)
    end
    local X, Y = P_(0, -hd)                          -- le dos (contre le mur)
    G.rect(X - 3, Y - 3, X + 3, Y + 3, ui.P.accent)
  end

  -- Plaque l'objet f au mur le plus proche (son dos contre la face du mur),
  -- si son centre en est assez près ; sinon le laisse.
  local function fitToWall(f)
    if f.obj == "divers/velux" or f.obj == "divers/faitiere" then   -- (sur le toit : jamais contre un mur)
      return
    end
    local best, bd
    for _, w in ipairs(S.home.walls) do
      local d, _, qx, qy = segDist(f.x, f.y, w.x1, w.y1, w.x2, w.y2)
      local reach = w.thickness / 2 + math.min(f.width, f.depth) / 2 + 30 / view.z
      if d > w.thickness / 2 and d <= math.max(reach, w.thickness / 2 + f.depth / 2 + 12 / view.z)
         and (not bd or d < bd) then
        best, bd = { w = w, qx = qx, qy = qy }, d
      end
    end
    if not best then
      return false
    end
    local w = best.w
    local l = wallLen(w)
    if l < 1 then
      return false
    end
    local nx, ny = -(w.y2 - w.y1) / l, (w.x2 - w.x1) / l     -- la normale, du mur vers l'objet
    if (f.x - best.qx) * nx + (f.y - best.qy) * ny < 0 then
      nx, ny = -nx, -ny
    end
    f.angle = R(math.deg(math.atan(-nx, ny))) % 360        -- le dos (v = 0) face au mur
    local off = w.thickness / 2 + f.depth / 2
    f.x, f.y = R(best.qx + nx * off), R(best.qy + ny * off)
    return true
  end

  -- Un objet de la bibliothèque, posé en (x, y).
  local function newFurniture(def, x, y, angle)
    return { obj = def.key, name = def.name, x = R(x), y = R(y), angle = angle or 0,
             width = R(def.width), depth = R(def.depth) }
  end

  -- Le point (x, y) est-il sur l'objet f (son rectangle tourné, élargi de pad) ?
  local function furnHit(f, x, y, pad)
    local ca, sa = cs(f.angle)
    local dx, dy = x - f.x, y - f.y
    local a, b = dx * ca + dy * sa, -dx * sa + dy * ca
    return math.abs(a) <= f.width / 2 + pad and math.abs(b) <= f.depth / 2 + pad
  end

  -- ------------------------------------------------------------
  -- La barre des objets (onglet Outils, sous les outils) : une catégorie
  -- par fichier du dossier objects ; un clic sur un en-tête l'ouvre ou la
  -- ferme ; un clic sur un objet le prend pour le poser (outil « object »).
  -- ------------------------------------------------------------
  local objUI = { open = {}, scroll = 0, init = false }
  local TILE_W, TILE_H, CAT_H = 74, 72, 24

  -- L'aperçu d'un objet, tenu dans le rectangle.
  local function drawPreview(def, x1, y1, x2, y2)
    local W, D = def.width, def.depth
    local k = math.min((x2 - x1) / W, (y2 - y1) / D)
    local ox, oy = (x1 + x2) / 2 - W * k / 2, (y1 + y2) / 2 - D * k / 2
    drawShapes(def, function(u, v) return ox + u * k, oy + v * k end, false, false)
  end

  -- Pour le filtre : en minuscules, sans accents.
  local FOLD = { ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["á"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e",
                 ["ê"] = "e", ["ë"] = "e", ["î"] = "i", ["ï"] = "i", ["í"] = "i", ["ô"] = "o", ["ö"] = "o",
                 ["ó"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ú"] = "u", ["ÿ"] = "y", ["œ"] = "oe", ["æ"] = "ae",
                 ["À"] = "a", ["Â"] = "a", ["Ç"] = "c", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
                 ["Î"] = "i", ["Ï"] = "i", ["Ô"] = "o", ["Ù"] = "u", ["Û"] = "u", ["Œ"] = "oe" }
  local function foldText(s)
    s = tostring(s or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("[\xC3\xC5][\x80-\xBF]", function(c) return FOLD[c] or FOLD[c:lower()] or c end)
    return s
  end

  local function drawLibrary(V, x1, y1, x2, y2, pid)
    local P = ui.P
    local id = pid .. ":lib"
    if not objUI.init then
      objUI.init = true
      if LIB.cats[1] then
        objUI.open[LIB.cats[1].file] = true
      end
    end
    ui.text(tr("obj.title"), x1 + 2, y1 + 11, P.text, ui.F.b)
    if ui.button(id .. ":reload", x2 - 24, y1, x2, y1 + 22, "", { icon = "refresh", style = "tool",
                 hint = tr("obj.reload", OBJEXT) }) then
      loadObjects()
      ui.toast(tr("obj.loaded", #LIB.cats) .. (#LIB.errors > 0 and tr("obj.error", LIB.errors[1]) or ""),
               { kind = #LIB.errors > 0 and "warn" or nil })
    end
    -- le filtre : les objets (ou catégories) dont le nom contient le texte
    local fid = id .. ":filter"
    local ftext = ui.edit(fid, x1, y1 + 26, x2, y1 + 50, { placeholder = tr("obj.search"),
                          hint = tr("obj.searchHint") })
    local q = foldText(ftext)
    if q ~= "" and ui.button(fid .. ":x", x2 - 22, y1 + 28, x2 - 2, y1 + 48, "×", { style = "tool",
                             hint = tr("obj.clear") }) then
      ui.setText(fid, "")
      q = ""
    end
    if q ~= objUI.query then   -- (un autre filtre : en haut de la liste)
      objUI.query, objUI.scroll = q, 0
    end
    local cats = LIB.cats
    if q ~= "" then
      cats = {}
      for _, cat in ipairs(LIB.cats) do
        local all = foldText(cat.name):find(q, 1, true)
        local list = {}
        for _, def in ipairs(cat.objects) do
          if all or foldText(def.name):find(q, 1, true) then
            list[#list + 1] = def
          end
        end
        if #list > 0 then
          cats[#cats + 1] = { name = cat.name, file = cat.file, objects = list, shown = true }
        end
      end
    end
    local top = y1 + 54
    ui.rect(x1, top, x2, y2, mix(P.border, PAPER, 0.85))
    ui.rect(x1, top, x2, y2, P.border, "STROKE")
    if q ~= "" and #cats == 0 then
      ui.text(tr("obj.notFound"), x1 + 6, top + 14, P.dim, ui.F.s)
      return
    end
    if #LIB.cats == 0 then
      ui.text(tr("obj.empty1"), x1 + 6, top + 14, P.dim, ui.F.s)
      ui.text(tr("obj.empty2"), x1 + 6, top + 30, P.dim, ui.F.s)
      ui.text(tr("obj.empty3", OBJEXT), x1 + 6, top + 46, P.dim, ui.F.s)
      return
    end
    -- la hauteur du contenu
    local inner = x2 - x1 - 4
    local cols = math.max(1, math.floor((inner - 12) / TILE_W))
    local total = 4
    for _, cat in ipairs(cats) do
      total = total + CAT_H + 2
      if cat.shown or objUI.open[cat.file] then
        total = total + math.ceil(#cat.objects / cols) * (TILE_H + 4) + 2
      end
    end
    local viewH = y2 - top
    local bar = total > viewH
    local cx2 = bar and x2 - 13 or x2 - 2
    local maxS = math.max(0, total - viewH)
    objUI.scroll = math.max(0, math.min(objUI.scroll, maxS))
    ui.area(id, x1, top, x2, y2, { wheel = true })
    local wh = ui.wheel(id)
    if wh then
      objUI.scroll = math.max(0, math.min(maxS, objUI.scroll - wh * 48))
    end
    local mx, my = ui.mouse()
    local function visible(a, b) return b > top and a < y2 end
    local function clampArea(aid, ax1, ay1, ax2, ay2, o)  -- (seulement la partie visible se clique)
      return ui.area(aid, ax1, math.max(ay1, top), ax2, math.min(ay2, y2), o)
    end
    local cw = (cx2 - x1 - 4 - (cols - 1) * 4) / cols
    ui.clip(x1 + 1, top + 1, cx2, y2 - 1)
    local y = top + 4 - objUI.scroll
    for _, cat in ipairs(cats) do
      local open = cat.shown or objUI.open[cat.file]       -- (filtrées : toujours ouvertes)
      if visible(y, y + CAT_H) then
        local hot = mx >= x1 and mx <= cx2 and my >= math.max(y, top) and my <= math.min(y + CAT_H, y2)
        ui.rect(x1 + 2, y, cx2, y + CAT_H, mix(P.accent, PAPER, hot and 0.7 or 0.86))
        ui.arrow(x1 + 11, y + CAT_H / 2, open and "down" or "right", 4, P.text)
        ui.text(ui.fitText(cat.name, cx2 - x1 - 50, ui.F.b), x1 + 20, y + CAT_H / 2, P.text, ui.F.b)
        ui.text(tostring(#cat.objects), cx2 - 6, y + CAT_H / 2, P.dim, ui.F.s, "r")
        if clampArea(id .. ":c:" .. cat.file, x1 + 2, y, cx2, y + CAT_H, { link = true }) then
          objUI.open[cat.file] = not open
        end
      end
      y = y + CAT_H + 2
      if open then
        for k, def in ipairs(cat.objects) do
          local col, row = (k - 1) % cols, (k - 1) // cols
          local tx1 = x1 + 2 + col * (cw + 4)
          local ty1 = y + row * (TILE_H + 4)
          local tx2, ty2 = tx1 + cw, ty1 + TILE_H
          if visible(ty1, ty2) then
            local chosen = S.placeDef == def
            local hot = mx >= tx1 and mx <= tx2 and my >= math.max(ty1, top) and my <= math.min(ty2, y2)
            ui.rect(tx1, ty1, tx2, ty2, chosen and mix(P.accent, PAPER, 0.75) or (hot and mix(P.accent, PAPER, 0.9) or PAPER))
            ui.rect(tx1, ty1, tx2, ty2, chosen and P.accent or P.border, "STROKE")
            drawPreview(def, tx1 + 6, ty1 + 5, tx2 - 6, ty2 - 20)
            ui.text(ui.fitText(def.name, cw - 4, ui.F.s), (tx1 + tx2) / 2, ty2 - 9, P.text, ui.F.s, "c")
            if clampArea(id .. ":o:" .. def.key, tx1, ty1, tx2, ty2,
                         { link = true, hint = def.name .. " — " .. sizeText(def.width, def.depth) }) then
              S.pickObject(V, def)
            end
          end
        end
        y = y + math.ceil(#cat.objects / cols) * (TILE_H + 4) + 2
      end
    end
    ui.noclip()
    if bar then
      local np = ui.scrollbar(id .. ":sb", cx2 + 1, top + 1, x2 - 1, y2 - 1, objUI.scroll, viewH, total,
                              { vertical = true, step = 48 })
      objUI.scroll = math.max(0, math.min(maxS, np))
    end
  end

  S.O = {
    load = loadObjects,
    setLanguage = function(l)
      lang = l
      applyObjNames()
    end,
    library = function()
      return LIB
    end,
    def = function(key)
      return LIB.byKey[key]
    end,
    runSandbox = runSandbox,
    cleanShapes = cleanShapes,
    new = newFurniture,
    hit = furnHit,
    fitToWall = fitToWall,
    draw = drawFurniture,
    drawSel = drawFurnitureSel,
    drawShapes = drawShapes,
    drawLibrary = drawLibrary,
  }
  S.drawFurniture, S.drawFurnitureSel = drawFurniture, drawFurnitureSel
  S.fitToWall, S.newFurniture, S.furnHit = fitToWall, newFurniture, furnHit
end
