-- ============================================================
-- HOMEDIT_LEVELS - les niveaux et leur barre.
--   require("homedit_levels")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local H = S.H
  local U = S.U
  local mix = S.mix
  local ui = S.ui
  local PAPER = S.PAPER
  local lenText = S.lenText
  local tr = S.tr
  local deepcopy = S.deepcopy
  local locked = S.locked
  local pushUndo = S.pushUndo
  local EV = S.ev           -- (les événements : homedit.lua les reporte ici)

  -- ------------------------------------------------------------
  -- Niveaux : cave, sous-sol, rez-de-chaussée, étages (onglets en haut du
  -- plan ; clic droit sur un onglet : renommer, supprimer)
  -- ------------------------------------------------------------
  local LVH = 30                   -- hauteur de la barre des niveaux (px)

  local function switchLevel(i)
    if not S.home.levels[i] or i == S.home.current then
      return
    end
    H.useLevel(S.home, i)
    S.sel, S.drag = nil, nil
  end

  local function uniqueName(name)
    local used = {}
    for _, L in ipairs(S.home.levels) do used[L.name] = true end
    if not used[name] then
      return name
    end
    local n = 2
    while used[name .. " " .. n] do n = n + 1 end
    return name .. " " .. n
  end

  -- kind : "up" (un étage au-dessus), "basement" (sous-sol) ou "cellar" (cave), en dessous.
  local function addLevel(kind)
    if locked() then
      return ui.toast(tr("edit.locked"), { kind = "warn" })
    end
    H.syncLevel(S.home)
    local lv = S.home.levels
    local top, bot = lv[#lv], lv[1]
    local name, elev, hgt
    if kind == "up" then
      local n = 0
      for _, L in ipairs(lv) do
        if L.elevation > 0 then
          n = n + 1
        end
      end
      name = n == 0 and tr("level.up1") or tr("level.upN", n + 1, n + 2)
      hgt = top.height
      elev = top.elevation + top.height + H.FLOOR
    else
      name = tr(kind == "cellar" and "level.cellar" or "level.basement")
      hgt = kind == "cellar" and U.cellar or U.basement
      elev = bot.elevation - H.FLOOR - hgt
    end
    name = uniqueName(name)
    local from = kind == "up" and top or bot
    local function make(copy)
      pushUndo()
      local L = H.newLevel(name, elev, hgt)
      if copy then
        for _, w in ipairs(from.walls) do L.walls[#L.walls + 1] = deepcopy(w) end
      end
      if kind == "up" then
        H.syncLevel(S.home)
        for _, o in ipairs(lv) do                          -- les sommets : sur le nouveau dernier étage
          local fu = o.furniture or {}
          for k = #fu, 1, -1 do
            if fu[k].obj == "divers/faitiere" then
              table.insert(L.furniture, 1, table.remove(fu, k))
            end
          end
        end
        lv[#lv + 1] = L
        H.useLevel(S.home, #lv)
      else
        table.insert(lv, 1, L)
        S.home.current = S.home.current + 1                -- (le niveau courant a glissé d'un rang)
        H.useLevel(S.home, 1)
      end
      S.sel, S.drag = nil, nil
      ui.toast(tr("level.added", name))
    end
    if #from.walls == 0 then
      return make(false)
    end
    ui.message("question", tr("level.newTitle", name), tr("level.copyAsk", from.name),
               { tr("level.copyWalls"), tr("level.empty"), tr("btn.cancel") },
               function(n)
                 if n == 1 then
                   make(true)
                 elseif n == 2 then
                   make(false)
                 end
               end)
  end

  local function renameLevel(i)
    local L = S.home.levels[i]
    if not L then
      return
    end
    ui.prompt(tr("level.renameTitle"), tr("level.renameAsk"), L.name, function(t)
      if t and t ~= "" and S.home.levels[i] == L then
        pushUndo()
        L.name = t
      end
    end)
  end

  local function deleteLevel(i)
    local L = S.home.levels[i]
    if not L then
      return
    end
    if locked() then
      return ui.toast(tr("edit.locked"), { kind = "warn" })
    end
    if #S.home.levels == 1 then
      return ui.toast(tr("level.keepOne"), { kind = "warn" })
    end
    ui.message("question", tr("level.deleteTitle"), tr("level.deleteAsk", L.name),
               { tr("btn.delete"), tr("btn.cancel") }, function(n)
      if n ~= 1 or S.home.levels[i] ~= L then
        return
      end
      pushUndo()
      H.syncLevel(S.home)
      local cur = S.home.current
      table.remove(S.home.levels, i)
      if i == cur then
        S.home.walls = nil                               -- (rien à ranger : le niveau n'est plus)
        cur = math.min(i, #S.home.levels)
      elseif i < cur then
        cur = cur - 1
      end
      S.home.current = cur
      H.useLevel(S.home, cur)
      S.sel, S.drag = nil, nil
    end)
  end

  local function levelHint(L)
    return tr("level.hint", L.name, lenText(L.elevation), lenText(L.height))
  end

  -- Les menus du formulaire : levelMenu (clic droit sur un onglet) et
  -- levelAddMenu (le bouton « ajouter »).
  local menuLevel = nil            -- le niveau de l'onglet cliqué

  -- (cherché au moment du choix : son rang a pu changer)
  local function onMenuLevel(fn)
    for i, L in ipairs(S.home.levels) do
      if L == menuLevel then
        fn(i)
        return
      end
    end
  end

  -- levelMenu : son action reçoit l'élément choisi (son id dit quoi faire).
  function EV.levelMenuClick(V, c, n, name, item)
    local id = item and item.id
    if id == "tabRename" then
      onMenuLevel(renameLevel)
    elseif id == "tabDelete" then
      onMenuLevel(deleteLevel)
    end
  end

  -- levelAddMenu : l'id de l'élément choisi est la sorte de niveau.
  local ADD_KIND = { addUp = "up", addBasement = "basement", addCellar = "cellar" }
  function EV.levelAddMenuClick(V, c, n, name, item)
    local kind = item and ADD_KIND[item.id]
    if kind then
      addLevel(kind)
    end
  end

  -- La barre des niveaux (du plus bas, à gauche, au plus haut).
  local function levelBar(id, x1, y1, x2)
    local y2 = y1 + LVH
    ui.rect(x1, y1, x2, y2, mix(ui.P.border, PAPER, 0.8))
    local x = x1 + 4
    for i, L in ipairs(S.home.levels) do
      local w = ui.textWidth(L.name, ui.F.b) + 24
      local bid = id .. ":lv" .. i
      if ui.button(bid, x, y1 + 3, x + w, y2 - 3, L.name,
                   { style = "tool", down = i == S.home.current, hint = levelHint(L) }) then
        switchLevel(i)
      end
      if ui.rightClicked(bid) then
        menuLevel = L
        ui.execute("levelMenu")
      end
      x = x + w + 4
    end
    if ui.button(id .. ":lvadd", x, y1 + 3, x + 96, y2 - 3, tr("level.add"),
                 { style = "tool", hint = tr("level.addHint") }) then
      ui.execute("levelAddMenu")
    end
  end

  -- La surface (totale, habitable) d'un niveau, gardée tant qu'il ne change pas.
  local statsCache = setmetatable({}, { __mode = "k" })
  local function levelStats(L)
    local t = {}
    for _, w in ipairs(L.walls) do t[#t + 1] = w.x1 .. "," .. w.y1 .. "," .. w.x2 .. "," .. w.y2 .. "," .. w.thickness end
    for _, r in ipairs(L.rooms) do t[#t + 1] = r.x .. "," .. r.y .. "," .. tostring(r.habitable) end
    local r = S.home.roof
    t[#t + 1] = table.concat({ L.elevation, L.height, S.U.minHeight, r and r.shape or "", r and r.height or 0, r and r.thickness or 0 }, ",")
    local _, at = S.apex()                   -- (un poinçon déplacé : la surface change)
    t[#t + 1] = at
    local s = table.concat(t, ";")
    local c = statsCache[L]
    if not c or c.sig ~= s then
      local z = H.zones(L)
      H.markNamed(z, L.rooms)
      z.low = S.lowAreas(L, z)
      local areas, named = H.roomAreas(L, z)
      local count = 0                      -- les pièces : nommées, et les zones sans nom assez grandes
      for i in ipairs(L.rooms) do
        if areas[i] then count = count + 1 end
      end
      for id = 1, z.count do
        if not named[id] and z.area[id] >= H.MIN_AREA then count = count + 1 end
      end
      c = { sig = s, total = z.total or 0, hab = H.habitableArea(L, z), count = count }
      statsCache[L] = c
    end
    return c
  end

  S.LVH = LVH
  S.switchLevel = switchLevel
  S.deleteLevel = deleteLevel
  S.levelBar = levelBar
  S.levelStats = levelStats
end
