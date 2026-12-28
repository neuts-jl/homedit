-- ============================================================
-- HOMEDIT_BG - l'image de fond d'un niveau : un scan, un plan à redessiner.
--   require("homedit_bg")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- Elle est dans le niveau : L.background = { file =, x =, y = (le coin haut
-- gauche, cm), width =, height = (cm), opacity = 10..100, hidden = true }.
-- angle = (degrés, dans le sens des aiguilles, autour du centre ; x, y,
-- width, height sont ceux de l'image non tournée).
-- Trois outils : « bgscale » (glisser sur une longueur connue, puis la
-- donner : l'image est mise à l'échelle), « bgmove » (la déplacer) et
-- « bglevel » (glisser sur un trait qui doit être droit : elle est redressée).
-- Elle n'est ni dans le PDF ni dans la vue 3D.
-- ============================================================
return function(S)
  local EV = S.ev           -- (les événements : homedit.lua les reporte ici)
  local ui, tr = S.ui, S.tr
  local sx, sy = S.sx, S.sy
  local view = S.view
  local U = S.U
  local PAPER = S.PAPER

  local COL = { 200, 0, 120 }
  local MINW, MAXW = 10, 200000            -- la largeur d'une image (cm)
  local BGTOOLS = { bgscale = true, bgmove = true, bglevel = true }

  local function level() return S.home.levels[S.home.current] end
  function S.background() return level() and level().background end

  -- Affichée (les pièces n'ont alors pas de fond : elles la cacheraient) ?
  function S.bgVisible()
    local b = S.background()
    return b ~= nil and not b.hidden
  end

  -- Le rectangle droit qui contient l'image tournée (cm).
  function S.bgBox(b)
    local c, s = S.cs(b.angle or 0)
    c, s = math.abs(c), math.abs(s)
    local w, h = b.width * c + b.height * s, b.width * s + b.height * c
    local cx, cy = b.x + b.width / 2, b.y + b.height / 2
    return cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2
  end

  -- Les images lues : { img =, w =, h = } ou { err = } (par fichier).
  local cache = {}
  local function picture(file)
    local c = cache[file]
    if not c then
      local ok, img, err = pcall(ui.loadImage, file)
      if ok and img then
        local w, h = ui.imageSize(img)
        c = { img = img, w = w, h = h }
      else
        c = { err = tostring(ok and err or img) }
      end
      cache[file] = c
    end
    return c
  end

  -- L'image à dessiner. nil : pas encore tournée (l'angle change encore).
  local function shownImage(b, c)
    local a = b.angle or 0
    if a == 0 then
      return c.img
    end
    if c.rot and c.rot.angle == a then
      return c.rot.img
    end
    if c.rot then                                              -- (tourner prend environ une seconde)
      if c.wanted ~= a then
        c.wanted, c.since = a, ui.clock()
      end
      if ui.clock() - c.since < 0.5 then
        ui.animate()
        return nil
      end
    end
    local ok, img = pcall(S.rotateImage, b.file, a)
    if c.rot and c.rot.img then
      S.iup.Destroy(c.rot.img)
    end
    c.rot = { angle = a, img = ok and img or nil }
    collectgarbage()
    if not ok then
      ui.toast(tr("bg.noRotate", tostring(img)), { kind = "warn" })
    end
    return c.rot.img
  end

  -- Le contour de l'image (tourné).
  local function outline(b, col)
    local ca, sa = S.cs(b.angle or 0)
    local cx, cy, u, v = b.x + b.width / 2, b.y + b.height / 2, b.width / 2, b.height / 2
    local p = {}
    for i, q in ipairs({ { -u, -v }, { u, -v }, { u, v }, { -u, v } }) do
      p[i] = { sx(cx + q[1] * ca - q[2] * sa), sy(cy + q[1] * sa + q[2] * ca) }
    end
    for i = 1, 4 do
      local q = p[i % 4 + 1]
      ui.line(p[i][1], p[i][2], q[1], q[2], col, 1)
    end
  end

  -- Un voile de la couleur du papier, plus ou moins transparent (un seul
  -- pixel, étiré) : il éclaircit l'image.
  local veils = {}
  local function veil(opacity)
    local a = math.floor(255 * (100 - opacity) / 100 + 0.5)
    if a <= 0 then
      return nil
    end
    veils[a] = veils[a] or ui.pixelsImage(1, 1, { PAPER[1], PAPER[2], PAPER[3], a })
    return veils[a]
  end

  function S.drawBackground()
    local b = S.background()
    if not b or b.hidden then
      return
    end
    local x1, y1, x2, y2 = S.bgBox(b)
    x1, y1, x2, y2 = sx(x1), sy(y1), sx(x2), sy(y2)
    local p = picture(b.file)
    local img = p.img and shownImage(b, p)
    if p.img and not img then
      outline(b, COL)
    elseif img then
      ui.image(img, x1, y1, x2 - x1, y2 - y1)
      local v = veil(b.opacity)
      if v then
        ui.image(v, x1 - 1, y1 - 1, x2 - x1 + 2, y2 - y1 + 2)
      end
    else                                                     -- (fichier déplacé, supprimé)
      outline(b, COL)
      ui.text(tr("bg.missing", b.file:match("[^/\\]+$") or b.file), (x1 + x2) / 2, (y1 + y2) / 2, COL, ui.F.b, "c")
    end
    if S.VV.tool == "bgmove" then
      outline(b, ui.P.accent)
    end
  end

  -- ------------------------------------------------------------
  -- Mettre à l'échelle : le trait, puis sa vraie longueur
  -- ------------------------------------------------------------
  local function lineLen(q) return math.sqrt((q.x2 - q.x1) ^ 2 + (q.y2 - q.y1) ^ 2) end

  -- « 3,59 » (l'unité des cotes), « 3,59 m », « 359 cm », « 11'-9" » -> cm (nil : pas une longueur)
  function S.parseLen(s)
    s = tostring(s or ""):lower():gsub(",", "."):gsub("%s+", "")
    local ft, inch = s:match("^(%d+%.?%d*)'%-?(%d*%.?%d*)\"?$")
    local v
    if ft then
      v = tonumber(ft) * 30.48 + (tonumber(inch) or 0) * 2.54
    else
      local n, unit = s:match("^(%d*%.?%d*)([a-z\"]*)$")
      local k = ({ m = 100, cm = 1, mm = 0.1, ft = 30.48, ["in"] = 2.54, ['"'] = 2.54,
                   [""] = U.dims == "m" and 100 or U.k })[unit or "?"]
      v = tonumber(n) and k and tonumber(n) * k
    end
    return v and v > 0 and v or nil
  end

  local function askLength(b, q)
    local eg = U.dims == "ftin" and "11'-9\"" or (U.dims == "m" and ("3" .. U.dec .. "59 m") or "359 cm")
    ui.prompt(tr("bg.scaleTitle"), tr("bg.scaleAsk", eg), S.lenText(lineLen(q)), function(t)
      S.bgLine = nil
      if not t or S.background() ~= b then
        return
      end
      local real = S.parseLen(t)
      local k = real and real / lineLen(q)
      if not k or b.width * k < MINW or b.width * k > MAXW or b.height * k > MAXW then
        return ui.toast(tr("bg.badLength"), { kind = "warn" })
      end
      S.pushUndo()
      -- (le début du trait ne bouge pas)
      b.x, b.y = q.x1 + (b.x - q.x1) * k, q.y1 + (b.y - q.y1) * k
      b.width, b.height = b.width * k, b.height * k
      S.VV.tool, view.fit = "select", true
      ui.toast(tr("bg.scaled", S.lenText(real)))
    end)
  end

  -- L'angle, au centième, de -180 à 180.
  local function setAngle(b, a)
    a = 180 - (180 - S.R(a * 100) / 100) % 360
    b.angle = a ~= 0 and a or nil
  end

  -- Redresser : le trait devient horizontal ou vertical (le plus proche).
  local function levelTo(b, q)
    local t = math.deg(math.atan(q.y2 - q.y1, q.x2 - q.x1))
    S.pushUndo()
    setAngle(b, (b.angle or 0) - (t - S.R(t / 90) * 90))
    S.bgLine, S.VV.tool = nil, "select"
    ui.toast(tr("bg.leveled", (string.format("%.2f", b.angle or 0):gsub("%.", U.dec))))
  end

  -- Souris (homedit_edit) : rend vrai si l'outil en cours est un de ceux-ci.
  function S.bgPress(V, x, y)
    local b = S.background()
    if not BGTOOLS[V.tool] or not b then
      return false
    end
    if V.tool ~= "bgmove" then
      S.bgLine = { x1 = x, y1 = y, x2 = x, y2 = y }
      S.drag = { kind = "bgscale" }
    else
      S.drag = { kind = "bgmove", sx = x, sy = y, x = b.x, y = b.y, before = S.H.text(S.home) }
    end
    return true
  end

  function S.bgDrag(d, x, y)
    local b = S.background()
    if d.kind == "bgscale" and S.bgLine then
      S.bgLine.x2, S.bgLine.y2 = x, y
    elseif d.kind == "bgmove" and b then
      b.x, b.y = d.x + x - d.sx, d.y + y - d.sy
    end
  end

  function S.bgEndScale()
    local b, q = S.background(), S.bgLine
    if not b or not q or lineLen(q) * view.z < 8 then        -- (un simple clic)
      S.bgLine = nil
      return
    end
    if S.VV.tool == "bglevel" then
      levelTo(b, q)
    else
      askLength(b, q)
    end
  end

  -- Les flèches, avec l'outil « Déplacer ».
  function S.bgNudge(dx, dy)
    local b = S.background()
    if b then
      S.change("bgmove:" .. S.home.current)
      b.x, b.y = b.x + dx, b.y + dy
    end
  end

  -- Le trait de la mise à l'échelle, par-dessus le plan.
  function S.drawBgLine(V)
    if V.tool ~= "bgscale" and V.tool ~= "bglevel" then
      S.bgLine = nil
    end
    local q = S.bgLine
    if not q then
      return
    end
    local X1, Y1, X2, Y2 = sx(q.x1), sy(q.y1), sx(q.x2), sy(q.y2)
    local L = math.sqrt((X2 - X1) ^ 2 + (Y2 - Y1) ^ 2)
    if L < 1 then
      return
    end
    local nx, ny = -(Y2 - Y1) / L * 8, (X2 - X1) / L * 8
    ui.line(X1, Y1, X2, Y2, COL, 2)
    for _, p in ipairs({ { X1, Y1 }, { X2, Y2 } }) do
      ui.line(p[1] - nx, p[2] - ny, p[1] + nx, p[2] + ny, COL, 2)
    end
  end

  -- ------------------------------------------------------------
  -- Le panneau du plan (homedit_props appelle bgFrame à chaque image)
  -- ------------------------------------------------------------
  function S.bgFrame(V)
    local b = S.background()
    if BGTOOLS[V.tool] and not b then
      V.tool, S.drag = "select", nil
    end
    for _, id in ipairs({ "bg_remove", "bg_scale", "bg_move", "bg_show", "bg_opacity", "bg_angle", "bg_turn", "bg_level" }) do
      ui.control(id).disabled = b == nil
    end
    V.bg_show = b ~= nil and not b.hidden
    V.bg_opacity = b and b.opacity or 60
    V.bg_angle = b and S.R(b.angle or 0) or 0
  end

  local function startTool(tool)
    local b = S.background()
    if not b then
      return
    end
    b.hidden = nil
    S.sel, S.drag, S.bgLine = nil, nil, nil
    S.VV.tool = tool
  end

  function EV.bgChoose(V)
    local dlg = ui.control("dlgImage")
    local old = S.background()
    dlg.dir = old and old.file:match("^(.*[/\\])") or S.lastDir
    local f = ui.execute("dlgImage")
    if not f then
      return
    end
    cache[f] = nil                                           -- (relue : le fichier a pu changer)
    local p = picture(f)
    if not p.img then
      return ui.message("error", tr("bg.title"), tr("file.cantRead", p.err))
    end
    S.pushUndo()
    local L = level()
    local b = { file = f, opacity = old and old.opacity or 60 }
    if old then                                              -- une autre image : à la même place, à la même largeur
      b.x, b.y, b.width = old.x, old.y, old.width
    else                                                     -- sur le plan, ou 10 m de large
      local x1, y1, x2, y2 = S.bounds()
      b.x, b.y, b.width = x1, y1, math.max(MINW, math.min(x2 - x1, (y2 - y1) * p.w / p.h))
    end
    b.height = b.width * p.h / p.w
    L.background = b
    startTool("bgscale")
    view.fit = true
    ui.toast(tr("bg.added"))
  end

  function EV.bgRemove(V)
    if S.background() then
      S.pushUndo()
      level().background = nil
    end
  end

  function EV.bgScale(V) startTool("bgscale") end
  function EV.bgMove(V) startTool("bgmove") end
  function EV.bgLevel(V) startTool("bglevel") end

  function EV.bgTurn(V)                                      -- + 90°
    local b = S.background()
    if b then
      S.pushUndo()
      setAngle(b, (b.angle or 0) + 90)
    end
  end

  function EV.bgAngle(V)                                     -- (le champ est arrondi au degré)
    local b, v = S.background(), tonumber(V.bg_angle)
    if not b or not v or v == S.R(b.angle or 0) then
      return
    end
    S.change("bgangle:" .. S.home.current)
    setAngle(b, v)
  end

  function EV.bgChanged(V)
    local b = S.background()
    if not b then
      return
    end
    local hidden = V.bg_show ~= true or nil
    local op = math.max(10, math.min(100, S.R(tonumber(V.bg_opacity) or b.opacity)))
    if hidden == b.hidden and op == b.opacity then
      return
    end
    S.change("background:" .. S.home.current)
    b.hidden, b.opacity = hidden, op
  end
end
