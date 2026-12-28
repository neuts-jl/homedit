-- ============================================================
-- HOMEDIT_PROPS - le panneau des propriétés.
--   require("homedit_props")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local EV = S.ev           -- (les événements : homedit.lua les reporte ici)
  local H = S.H
  local U = S.U
  local ui = S.ui
  local view = S.view
  local R = S.R
  local TOOLS = S.TOOLS
  local fld = S.fld
  local lenText = S.lenText
  local sizeText = S.sizeText
  local thickOf = S.thickOf
  local tr = S.tr
  local unfld = S.unfld
  local locked = S.locked
  local objOf = S.objOf
  local roomOfZone = S.roomOfZone
  local wallAngle = S.wallAngle
  local wallLen = S.wallLen
  local zones = S.zones
  local O = S.O
  local CONSTRUCTION = S.CONSTRUCTION
  local change = S.change
  local furnDuplicate = S.furnDuplicate
  local furnRotate = S.furnRotate
  local startJoin = S.startJoin
  local splitWall = S.splitWall
  local pushUndo = S.pushUndo
  local selFurniture = S.selFurniture
  local deleteLevel = S.deleteLevel
  local levelStats = S.levelStats

  -- ------------------------------------------------------------
  -- Les propriétés (à droite) suivent la sélection
  -- ------------------------------------------------------------
  function EV.onFrame(V, w)
    S.VV = V
    if S.sel and not objOf(S.sel) then
      S.sel = nil
    end
    local lk = locked()
    if S.sel and lk and (S.sel.kind == "wall" or S.sel.kind == "opening") then   -- construction verrouillée
      S.sel = nil
    end
    if S.sel and S.sel.kind == "room" and V.areas == false then   -- pièces masquées
      S.sel = nil
    end
    if S.sel and S.sel.kind == "furniture" and not S.shown(S.home.furniture[S.sel.i] or {}, V) then   -- objet masqué
      S.sel = nil
    end
    -- joindre deux murs : annulé si le 1er mur n'est plus le mur choisi
    -- (autre niveau, autre plan, annuler, construction verrouillée...)
    if S.joinFrom and not (S.sel and S.sel.kind == "wall" and S.sel.i == S.joinFrom.i) then
      S.joinFrom = nil
    end
    if V.tool == "velux" or V.tool == "faitiere" then  -- (ces outils posent un élément de toiture)
      local def = S.O.def("divers/" .. V.tool)
      if V.tool == "velux" then
        V.roofwins = true
      end
      if S.placeDef ~= def then
        S.placeDef, S.placeAngle = def, 0
      end
    elseif V.tool ~= "object" then
      S.placeDef = nil
    end
    S.bgFrame(V)
    V.lock = lk
    for _, t in ipairs(TOOLS) do
      if CONSTRUCTION[t] then
        ui.control("t_" .. t).disabled = lk
      end
    end
    if lk and CONSTRUCTION[V.tool] then
      V.tool, S.drag = "select", nil
    end
    V.propPage = S.sel and ({ wall = 2, opening = 3, room = 4, furniture = 5 })[S.sel.kind] or 1
    -- un nouvel élément choisi : retour à l'onglet Propriétés
    local selKey = S.sel and (S.sel.kind .. ":" .. tostring(S.sel.i)) or nil
    if selKey ~= S.propSelKey then
      S.propSelKey = selKey
      if selKey then
        V.propTab = 1
      end
    end
    -- (les champs sont dans l'unité de la langue : fld / unfld)
    V.p_name, V.p_height = S.home.name, fld(S.home.wallHeight)
    V.p_owner, V.p_addr, V.p_cad = S.home.owner or "", S.home.address or "", S.home.cadastre or ""
    V.p_north = S.home.north or 0
    local roof = S.home.roof or H.ROOF
    V.p_rheight = fld(roof.height)
    V.p_rthick = fld(roof.thickness)
    V.p_rover = fld(roof.overhang or H.ROOF.overhang)
    V.p_tiles = roof.tiles
    for k, s in ipairs(H.ROOFS) do
      if s == roof.shape then
        V.p_roof = k
      end
    end
    V.wallThick, V.partThick = fld(thickOf("wall")), fld(thickOf("partition"))
    ui.control("wallThick").disabled, ui.control("partThick").disabled = lk, lk
    local CL = S.home.levels[S.home.current]
    V.lv_name, V.lv_elev = CL.name, fld(CL.elevation)
    ui.control("b_dellevel").disabled = #S.home.levels <= 1 or lk     -- (le dernier niveau reste)
    local o = objOf(S.sel)
    local z = zones()
    if S.sel and S.sel.kind == "furniture" then
      V.f_name, V.f_x, V.f_y, V.f_w, V.f_d, V.f_angle = o.name, fld(o.x), fld(o.y), fld(o.width), fld(o.depth), o.angle
      V.f_flip = o.flipH == true
      local def = O.def(o.obj)
      V.furnInfo = def and (def.cat.name .. " — " .. def.name .. " (" .. sizeText(def.width, def.depth) .. ")")
                   or tr("obj.unknown", tostring(o.obj))
    elseif S.sel and S.sel.kind == "wall" then
      V.w_x1, V.w_y1, V.w_x2, V.w_y2, V.w_th = fld(o.x1), fld(o.y1), fld(o.x2), fld(o.y2), fld(o.thickness)
      V.wallTitle = tr(o.partition and "wall.titlePartition" or "wall.title", S.sel.i)
      V.w_type = o.partition and "partition" or "bearing"   -- (les boutons radio)
      V.wallLen = tr("wall.length", lenText(wallLen(o)), R(wallAngle(o)) % 360)
    elseif S.sel and S.sel.kind == "opening" then
      V.o_type = H.TYPE[o.type].index
      V.o_x, V.o_y, V.o_w, V.o_angle = fld(o.x), fld(o.y), fld(o.width), o.angle
      V.o_h, V.o_elev, V.o_leaves, V.o_flipH, V.o_flipV = fld(o.height), fld(o.elevation), o.leaves, o.flipH, o.flipV
      V.o_slide = o.sliding == true
      V.o_fixed = o.fixed == true
      local slidable, plain = H.SLIDABLE[o.type] == true, o.type == "passage"
      local fixed = o.fixed == true
      ui.control("o_fixed").disabled = H.FIXABLE[o.type] ~= true
      ui.control("o_slide").disabled = not slidable or fixed         -- (grisés quand ils ne servent pas)
      ui.control("o_leaves").disabled = plain or (o.sliding == true and not fixed)
      ui.control("o_flipV").disabled = plain or fixed or (o.sliding == true and o.type ~= "door")
      ui.control("o_flipH").disabled = plain or fixed or (o.sliding == true and o.type ~= "door")
      V.openingTop = tr("opening.top", lenText(o.elevation + o.height))
      V.sidePage = o.type == "entrance" and 2 or 1
      for k, s in ipairs(H.SIDELIGHTS) do
        if s == o.sidelight then
          V.o_side = k
        end
      end
      V.o_sidew = fld(o.sidelightWidth)
    elseif S.sel and S.sel.kind == "room" then
      V.r_name = o.name
      V.r_color = o.color or ""
      V.r_hab = o.habitable ~= false
      local id = H.zoneAt(z, o.x, o.y)
      local first = roomOfZone(id)
      if not id then
        V.roomArea = tr("room.label")
        V.roomInfo = tr("room.labelOut")
      elseif first ~= S.sel.i then
        V.roomArea = tr("room.label")
        V.roomInfo = tr("room.labelIn", S.home.rooms[first].name)
      else
        -- la surface habitable (sans la partie trop basse sous le toit) et au sol
        local area = z.area[id]
        local low = math.min(z.low and z.low[id] or 0, area)
        V.roomArea = o.habitable == false and tr("room.nonHab") or tr("room.hab", H.m2(area - low))
        V.roomInfo = tr("room.floor", H.m2(area))
                     .. (low > 100 and ("\n" .. tr("room.low", lenText(S.U.minHeight), H.m2(low))) or "")
                     .. "\n" .. tr("room.computed")
      end
    end
    -- résumé du plan
    local n = {}
    for _, ov in ipairs(S.home.openings) do n[ov.type] = (n[ov.type] or 0) + 1 end
    local t = { tr("info.walls", #S.home.walls) }
    for _, ty in ipairs(H.TYPES) do
      if n[ty.id] then
        t[#t + 1] = tr("info.count", n[ty.id], ty.name:lower())
      end
    end
    local areas, named = H.roomAreas(S.home, z)
    local rooms, count = {}, 0
    for i, r in ipairs(S.home.rooms) do
      if areas[i] then
        count = count + 1
        local id = H.zoneAt(z, r.x, r.y)
        local low = r.habitable ~= false and z.low and z.low[id] or 0
        rooms[#rooms + 1] = "  " .. r.name .. " : " .. H.m2(areas[i]) .. (r.habitable == false and tr("info.nonHab") or "")
                            .. (low > 100 and "  (≥ " .. S.lenText(S.U.minHeight) .. " : " .. H.m2(areas[i] - low) .. ")" or "")
      end
    end
    for id = 1, z.count do
      if not named[id] and z.area[id] >= H.MIN_AREA then
        count = count + 1
        rooms[#rooms + 1] = "  " .. tr("room.noName") .. " : " .. H.m2(z.area[id])
      end
    end
    V.planInfo = CL.name .. " : " .. table.concat(t, ", ") .. "\n\n" .. tr("info.rooms", count, H.m2(z.total or 0)) ..
                 "\n" .. tr("info.habitable", H.m2(H.habitableArea(S.home, z))) ..
                 "\n" .. table.concat(rooms, "\n")
    V.houseInfo = ""
    do                                                       -- toute la maison (onglet Général)
      H.syncLevel(S.home)
      local lines, hab, tot = {}, 0, 0
      for i = #S.home.levels, 1, -1 do
        local L = S.home.levels[i]
        local s = levelStats(L)
        hab, tot = hab + s.hab, tot + s.total
        lines[#lines + 1] = "  " .. L.name .. " : " .. H.m2(s.hab) .. (s.total ~= s.hab and ("  (" .. H.m2(s.total) .. ")") or "")
      end
      V.houseInfo = tr("info.house", #S.home.levels, H.m2(hab), H.m2(tot)) .. "\n" .. table.concat(lines, "\n")
    end
    V.fileName = (S.path and S.path:match("[^/\\]+$") or tr("status.unsaved")) .. (S.modified and "  ●" or "")
    V.zoomText = R(view.z * 100) .. " %"
  end

  function EV.nameChanged(V)
    change("name")
    S.home.name = V.p_name or ""
  end

  -- Le propriétaire, l'adresse et les références cadastrales du plan.
  function EV.infoChanged(V, c)
    local o, a, k = V.p_owner or "", V.p_addr or "", V.p_cad or ""
    if o == (S.home.owner or "") and a == (S.home.address or "") and k == (S.home.cadastre or "") then
      return
    end
    change("info" .. c.id)
    S.home.owner = o ~= "" and o or nil
    S.home.address = a ~= "" and a or nil
    S.home.cadastre = k ~= "" and k or nil
  end

  -- Le toit de la vue 3D : sa forme, sa hauteur, ses tuiles, dans le plan.
  function EV.roofChanged(V)
    local old = S.home.roof or H.ROOF
    local r = H.roof(H.ROOFS[tonumber(V.p_roof) or 1], tonumber(V.p_rheight) and unfld(V.p_rheight, old.height),
                     H.hexColor(V.p_tiles) and V.p_tiles or old.tiles,
                     tonumber(V.p_rthick) and unfld(V.p_rthick, old.thickness),
                     tonumber(V.p_rover) and unfld(V.p_rover, old.overhang or H.ROOF.overhang))
    if r.shape == old.shape and r.height == old.height and r.tiles == old.tiles and r.thickness == old.thickness
       and r.overhang == (old.overhang or H.ROOF.overhang) then
      return
    end
    change("roof")
    S.home.roof = r
  end

  -- Le nord du plan (la boussole, en 2D et en 3D).
  function EV.northChanged(V)
    if not tonumber(V.p_north) then
      return
    end
    local n = H.north(V.p_north)
    if n == S.home.north then
      return
    end
    change("north")
    S.home.north = n
  end

  function EV.heightChanged(V)
    local h = tonumber(V.p_height) and unfld(V.p_height, S.home.wallHeight)
    if not h or h == S.home.wallHeight then
      return
    end
    change("height" .. S.home.current)
    S.home.wallHeight = h
    H.syncLevel(S.home)
  end

  function EV.levelNameChanged(V)
    local L = S.home.levels[S.home.current]
    local s = V.lv_name or ""
    if s == "" or s == L.name then
      return
    end
    change("lvname" .. S.home.current)
    L.name = s
  end

  -- L'épaisseur des nouveaux murs / cloisons (les murs déjà tracés ne changent pas).
  function EV.thickChanged(V)
    local w = math.max(1, unfld(V.wallThick, thickOf("wall")))
    local p = math.max(1, unfld(V.partThick, thickOf("partition")))
    if w == thickOf("wall") and p == thickOf("partition") then
      return
    end
    change("thickness:" .. (w ~= thickOf("wall") and "wall" or "partition"))
    S.home.wallThickness = w ~= U.wall and w or nil
    S.home.partitionThickness = p ~= U.partition and p or nil
  end

  -- Le bouton « Supprimer le niveau » : le niveau affiché (confirmation).
  function EV.levelDelete(V)
    deleteLevel(S.home.current)
  end

  -- L'altitude du sol du niveau : les niveaux se rangent d'après elle.
  function EV.levelElevChanged(V)
    local L = S.home.levels[S.home.current]
    local e = tonumber(V.lv_elev) and unfld(V.lv_elev, L.elevation)
    if not e or e == L.elevation then
      return
    end
    change("lvelev" .. S.home.current)
    L.elevation = e
    H.sortLevels(S.home)
  end

  function EV.wallChanged(V, c)
    local w = S.sel and S.sel.kind == "wall" and S.home.walls[S.sel.i]
    if not w then
      return
    end
    local function pos(v, old)
      return math.max(-H.MAXPOS, math.min(H.MAXPOS, unfld(v, old)))
    end
    local x1, y1 = pos(V.w_x1, w.x1), pos(V.w_y1, w.y1)
    local x2, y2 = pos(V.w_x2, w.x2), pos(V.w_y2, w.y2)
    if x1 == x2 and y1 == y2 then              -- (longueur nulle : refusée)
      x1, y1, x2, y2 = w.x1, w.y1, w.x2, w.y2
    end
    local th = math.max(1, math.min(H.MAXSIZE, unfld(V.w_th, w.thickness)))
    local part = V.w_type == "partition" or nil
    if x1 == w.x1 and y1 == w.y1 and x2 == w.x2 and y2 == w.y2 and th == w.thickness
       and part == w.partition then
      return
    end
    change("wall:" .. S.home.current .. ":" .. S.sel.i .. ":" .. c.id)
    w.x1, w.y1, w.x2, w.y2 = x1, y1, x2, y2
    w.thickness, w.partition = th, part
  end

  function EV.openingChanged(V, c)
    local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
    if not o then
      return
    end
    change("opening:" .. S.home.current .. ":" .. S.sel.i .. ":" .. c.id)
    o.x, o.y = unfld(V.o_x, o.x), unfld(V.o_y, o.y)
    o.width = math.max(10, unfld(V.o_w, o.width))
    o.height = math.max(10, unfld(V.o_h, o.height))
    o.elevation = math.max(0, unfld(V.o_elev, o.elevation))
    o.angle = (tonumber(V.o_angle) or o.angle) % 360
    o.leaves = math.max(1, math.min(4, tonumber(V.o_leaves) or o.leaves))
    o.flipH, o.flipV = V.o_flipH == true, V.o_flipV == true
    o.fixed = V.o_fixed == true and H.FIXABLE[o.type] == true
    o.sliding = V.o_slide == true and H.SLIDABLE[o.type] == true and not o.fixed
    o.sidelight = H.SIDELIGHTS[tonumber(V.o_side) or 1] or "none"
    o.sidelightWidth = math.max(5, unfld(V.o_sidew, o.sidelightWidth))
  end

  -- Un autre type : la place et la largeur restent ; hauteur, pose et
  -- vantaux prennent les valeurs du nouveau type.
  function EV.typeChanged(V, c)
    local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
    local t = H.TYPES[tonumber(V.o_type) or 0]
    if not o or not t or o.type == t.id then
      return
    end
    pushUndo()
    H.setType(o, t.id)
  end

  function EV.roomChanged(V)
    local r = S.sel and S.sel.kind == "room" and S.home.rooms[S.sel.i]
    if not r then
      return
    end
    local name = V.r_name or ""
    local color = H.hexColor(V.r_color) and V.r_color:upper() or nil
    local hab = V.r_hab ~= false
    if name == r.name and color == r.color and hab == (r.habitable ~= false) then
      return
    end
    change((name ~= r.name and "room:" or "roomprop:") .. S.home.current .. ":" .. S.sel.i)
    r.name, r.color = name, color
    if hab then   -- (habitable : par défaut)
      r.habitable = nil
    else
      r.habitable = false
    end
  end

  function EV.toolChanged(V)
    S.drag = nil
  end

  function EV.furnChanged(V, c)
    local f = selFurniture()
    if not f then
      return
    end
    local name = V.f_name or f.name
    local x, y = unfld(V.f_x, f.x), unfld(V.f_y, f.y)
    local w, d = math.max(1, unfld(V.f_w, f.width)), math.max(1, unfld(V.f_d, f.depth))
    local a = (tonumber(V.f_angle) or f.angle) % 360
    local fl = V.f_flip == true or nil
    if name == f.name and x == f.x and y == f.y and w == f.width and d == f.depth and a == f.angle and fl == f.flipH then
      return
    end
    change("furn:" .. S.home.current .. ":" .. S.sel.i .. ":" .. c.id)
    f.name, f.x, f.y, f.width, f.depth, f.angle, f.flipH = name, x, y, w, d, a, fl
  end

  -- Les boutons du mur choisi (les actions de son menu contextuel).
  -- Joindre : comme la touche J, le côté cliqué du mur est gardé.
  function EV.wallJoin()
    if S.sel and S.sel.kind == "wall" then
      local p = S.selAt and S.selAt[3] == S.sel.i and S.selAt
      startJoin(S.sel.i, p and p[1], p and p[2])
    end
  end

  function EV.wallSplit()
    splitWall()
  end

  function EV.furnRotate() furnRotate() end
  function EV.furnDuplicate() furnDuplicate() end

  -- Verrouiller la construction : murs et ouvertures ne se choisissent,
  -- ne se déplacent ni ne se suppriment plus (les noms de pièces, si).
  function EV.lockChanged(V)
    local lk = V.lock == true
    if lk == locked() then
      return
    end
    S.home.locked = lk or nil
    S.modified = true
    S.drag = nil
    ui.toast(tr(lk and "edit.lockOn" or "edit.lockOff"))
  end

end
