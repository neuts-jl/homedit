-- ============================================================
-- HOMEDIT_EDIT - annuler / rétablir, souris, actions sur l'élément choisi.
--   require("homedit_edit")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local EV = S.ev           -- (les événements : homedit.lua les reporte ici)
  local H = S.H
  local U = S.U
  local cv = S.cv
  local ui = S.ui
  local view = S.view
  local R = S.R
  local thickOf = S.thickOf
  local tr = S.tr
  local deepcopy = S.deepcopy
  local handleAt = S.handleAt
  local hitTest = S.hitTest
  local listOf = S.listOf
  local locked = S.locked
  local objOf = S.objOf
  local ortho = S.ortho
  local placeOnWall = S.placeOnWall
  local roomOfZone = S.roomOfZone
  local segDist = S.segDist
  local shiftDown = S.shiftDown
  local snap = S.snap
  local snapXY = S.snapXY
  local zones = S.zones
  local fitToWall = S.fitToWall
  local newFurniture = S.newFurniture

  -- ------------------------------------------------------------
  -- Annuler / rétablir (des copies du plan en texte)
  -- ------------------------------------------------------------
  local function snapshot() return H.text(S.home) end
  local function pushUndo(s)
    S.undo[#S.undo + 1] = s or snapshot()
    if #S.undo > 200 then
      table.remove(S.undo, 1)
    end
    S.redo = {}
    S.modified = true
    S.lastKey = nil                  -- (la prochaine modification d'un champ : une nouvelle étape)
  end
  -- Avant une modification par les propriétés (les changements d'un même
  -- champ à moins de 1,5 s font une seule étape).
  local function change(key)
    local now = ui.clock()
    if key ~= S.lastKey or now - S.lastT > 1.5 then
      pushUndo()
    else
      S.modified = true
    end
    S.lastKey, S.lastT = key, now
  end
  local function restore(s)
    local p = H.fromText(s)
    if p then   -- (annuler ne touche pas au verrou)
      p.locked, S.home = S.home.locked, p
    end
    S.sel, S.drag, S.lastKey = nil, nil, nil
  end
  local function doUndo()
    if #S.undo == 0 then
      return ui.toast(tr("edit.noUndo"))
    end
    S.redo[#S.redo + 1] = snapshot()
    restore(table.remove(S.undo))
    S.modified = true
  end
  local function doRedo()
    if #S.redo == 0 then
      return ui.toast(tr("edit.noRedo"))
    end
    S.undo[#S.undo + 1] = snapshot()
    restore(table.remove(S.redo))
    S.modified = true
  end

  -- ------------------------------------------------------------
  -- Les objets (mobilier) : homedit_obj.lua
  -- ------------------------------------------------------------
  -- L'objet cliqué dans la barre des objets : le prendre pour le poser.
  local function pickObject(V, def)
    if S.placeDef == def then                          -- (un second clic : le reprendre)
      S.placeDef, V.tool = nil, "select"
      return
    end
    S.placeDef, S.placeAngle, S.sel, S.drag = def, 0, nil, nil
    V.tool = "object"
    if def.key == "divers/velux" then                -- (masqués : on les remontre pour voir où poser)
      V.roofwins = true
    else
      V.furniture = true
    end
  end
  -- ------------------------------------------------------------
  -- Souris
  -- ------------------------------------------------------------
  local function nameRoom(x, y)
    local id = H.zoneAt(zones(), x, y)
    local title, ask = tr("room.nameTitle"), id and tr("room.nameAsk", H.m2(zones().area[id]))
    if not id or roomOfZone(id) then                -- dehors, ou pièce déjà nommée : une étiquette
      title, ask = tr("room.labelTitle"), tr("room.labelAsk")
    end
    ui.prompt(title, ask, "", function(t)
      if t and t ~= "" then
        pushUndo()
        S.home.rooms[#S.home.rooms + 1] = { name = t, x = R(x), y = R(y) }
        S.sel = { kind = "room", i = #S.home.rooms }
      end
    end)
  end

  local CONSTRUCTION = { wall = true, partition = true, door = true, window = true, entrance = true, garage = true,
                         frenchdoor = true, passage = true }

  local finishJoin                                        -- (plus bas : Actions)

  local function onPress(V, x, y, px, py)
    if S.joinFrom then           -- le 2e mur à joindre
      finishJoin(x, y)
      return
    end
    if locked() and CONSTRUCTION[V.tool] then
      V.tool = "select"
    end
    if S.bgPress(V, x, y) then                             -- l'image de fond : échelle, place
      return
    end
    local tool = V.tool or "select"
    if tool == "select" then
      local h = handleAt(x, y)
      if h then
        S.drag = { kind = "end", k = h, before = snapshot() }
        return
      end
      S.sel = hitTest(x, y)
      S.selAt = S.sel and { x, y, S.sel.i }
      local z = zones()
      local zid = not S.sel and H.zoneAt(z, x, y)
      -- dans une pièce nommée, hors de son nom : la pièce est choisie, mais
      -- glisser déplace la vue (seul un glisser sur le nom le déplace)
      local movable = S.sel and (S.sel.kind ~= "room" or hitTest(x, y, true))
      if movable then
        S.drag = { kind = "move", sx = x, sy = y, orig = deepcopy(objOf(S.sel)), before = snapshot() }
      elseif zid and V.areas ~= false and not roomOfZone(zid) and math.abs(z.center[zid][1] - x) * view.z <= 50
             and math.abs(z.center[zid][2] - y) * view.z <= 16 then
        nameRoom(x, y)                                      -- un clic sur « ? surface » : la nommer
      else
        S.drag = { kind = "view", mx = px, my = py, ox = view.ox, oy = view.oy }
      end
    elseif tool == "wall" or tool == "partition" then
      local x1, y1 = snap(x, y)
      S.drag = { kind = "wall", x1 = x1, y1 = y1, x2 = x1, y2 = y1, th = thickOf(tool), part = tool == "partition" or nil }
    elseif tool == "measure" then
      S.measurePress(x, y)
    elseif tool == "room" then
      nameRoom(x, y)
    elseif tool == "object" or tool == "velux" or tool == "faitiere" then   -- un objet de la bibliothèque
      if not S.placeDef then
        V.tool = "select"
        return
      end
      local top = #S.home.levels
      if tool == "faitiere" and S.home.current ~= top then   -- (les sommets : sur le dernier étage seulement)
        return ui.toast(tr("roof.apexTop", S.home.levels[top].name), { kind = "warn" })
      end
      local before = snapshot()
      local f = newFurniture(S.placeDef, x, y, S.placeAngle)
      f.x, f.y = snapXY(x, y)
      if V.snap and not shiftDown() then
        fitToWall(f)
      end
      S.home.furniture[#S.home.furniture + 1] = f
      pushUndo(before)
      S.sel = { kind = "furniture", i = #S.home.furniture }
      S.drag = { kind = "move", sx = x, sy = y, orig = deepcopy(f) }   -- (glisser : ajuster la place)
    else                                                  -- une ouverture
      local t = H.TYPE[tool]
      local o = H.newOpening(tool, R(x), R(y), 0)
      local before = snapshot()
      if placeOnWall(o, x, y) then
        S.home.openings[#S.home.openings + 1] = o
        pushUndo(before)
        S.sel = { kind = "opening", i = #S.home.openings }
        S.drag = { kind = "move", sx = x, sy = y, orig = deepcopy(o) }   -- (glisser : la place sur le mur)
      else
        ui.toast(tr("edit.clickWall", t.name), { kind = "warn" })
      end
    end
  end

  local function onDrag(V, x, y, px, py)
    local d = S.drag
    if d.kind == "view" then
      view.ox, view.oy = d.ox - (px - d.mx) / view.z, d.oy - (py - d.my) / view.z
    elseif d.kind == "measure" then
      S.measureMove(x, y)
    elseif d.kind == "bgscale" or d.kind == "bgmove" then
      S.bgDrag(d, x, y)
    elseif d.kind == "wall" then
      local x2, y2, hit = snap(x, y)
      if not hit then
        x2, y2 = ortho(d.x1, d.y1, x2, y2)
      end
      d.x2, d.y2 = x2, y2
    elseif d.kind == "end" then
      local w = S.home.walls[S.sel.i]
      local x2, y2, hit = snap(x, y, S.sel.i)
      local ax, ay = w.x2, w.y2
      if d.k == 2 then
        ax, ay = w.x1, w.y1
      end
      if not hit then
        x2, y2 = ortho(ax, ay, x2, y2)
      end
      if x2 ~= ax or y2 ~= ay then               -- (pas de mur de longueur nulle)
        if d.k == 1 then
          w.x1, w.y1 = x2, y2
        else
          w.x2, w.y2 = x2, y2
        end
      end
    elseif d.kind == "move" then
      local dx, dy = x - d.sx, y - d.sy
      if V.snap then
        dx, dy = R(dx / U.snap) * U.snap, R(dy / U.snap) * U.snap
      else
        dx, dy = R(dx), R(dy)
      end
      local o = d.orig
      if S.sel.kind == "wall" then
        local w = S.home.walls[S.sel.i]
        w.x1, w.y1, w.x2, w.y2 = o.x1 + dx, o.y1 + dy, o.x2 + dx, o.y2 + dy
      elseif S.sel.kind == "opening" then
        placeOnWall(S.home.openings[S.sel.i], o.x + (x - d.sx), o.y + (y - d.sy))
      elseif S.sel.kind == "furniture" then
        local f = S.home.furniture[S.sel.i]
        f.x, f.y, f.angle = o.x + dx, o.y + dy, o.angle
        if V.snap and (dx ~= 0 or dy ~= 0) and not shiftDown() then   -- (contre le mur : « Aimanter » coché)   -- (un simple clic ne la bouge pas)
          fitToWall(f)
        end
      else
        local r = S.home.rooms[S.sel.i]
        r.x, r.y = R(o.x + x - d.sx), R(o.y + y - d.sy)
      end
    end
  end

  local function endDrag()
    local d = S.drag
    S.drag = nil
    if d.kind == "measure" then
      S.measureEnd()
    elseif d.kind == "bgscale" then
      S.bgEndScale()
    elseif d.kind == "wall" then
      if math.sqrt((d.x2 - d.x1) ^ 2 + (d.y2 - d.y1) ^ 2) >= 5 then
        pushUndo()
        S.home.walls[#S.home.walls + 1] = { x1 = d.x1, y1 = d.y1, x2 = d.x2, y2 = d.y2, thickness = d.th or thickOf("wall"),
                                         partition = d.part }
        S.sel = { kind = "wall", i = #S.home.walls }
      end
    elseif d.before and snapshot() ~= d.before then
      pushUndo(d.before)
    end
  end

  -- ------------------------------------------------------------
  -- Actions sur l'élément choisi
  -- ------------------------------------------------------------
  function EV.delete(V)
    if not objOf(S.sel) then
      return ui.toast(tr("edit.noSelection"))
    end
    pushUndo()
    table.remove(listOf(S.sel.kind), S.sel.i)
    S.sel = nil
  end

  local function mirrorV()                   -- l'ouverture s'ouvre de l'autre côté du mur
    local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
    if not o then
      return
    end
    pushUndo()
    o.flipV = not o.flipV
  end

  local function rotate90()
    local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
    if not o then
      return
    end
    pushUndo()
    o.angle = (o.angle + 90) % 360
  end

  local function mirrorH()                   -- charnières (et tierce) de l'autre côté
    local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
    if not o then
      return
    end
    pushUndo()
    o.flipH = not o.flipH
  end

  -- Change le type de l'ouverture choisie (menu du clic droit).
  local function setTypeOf(ty)
    return function()
      local o = S.sel and S.sel.kind == "opening" and S.home.openings[S.sel.i]
      if not o or o.type == ty then
        return
      end
      pushUndo()
      H.setType(o, ty)
    end
  end

  -- L'objet choisi : pivoter de 90°, miroir, dupliquer.
  local function selFurniture() return S.sel and S.sel.kind == "furniture" and S.home.furniture[S.sel.i] end

  local function furnRotate()
    local f = selFurniture()
    if not f then
      return
    end
    pushUndo()
    f.angle = (f.angle + 90) % 360
  end

  local function furnMirror()
    local f = selFurniture()
    if not f then
      return
    end
    pushUndo()
    f.flipH = not f.flipH or nil
  end

  local function furnDuplicate()
    local f = selFurniture()
    if not f then
      return
    end
    pushUndo()
    local c = deepcopy(f)
    c.x, c.y = c.x + 20, c.y + 20
    S.home.furniture[#S.home.furniture + 1] = c
    S.sel = { kind = "furniture", i = #S.home.furniture }
  end

  -- ------------------------------------------------------------
  -- Couper / copier / coller / dupliquer l'élément choisi (mur, cloison,
  -- ouverture, objet, nom de pièce). Le presse-papiers (S.clip) reste quand
  -- on change de niveau ou de plan : on peut coller sur un autre niveau.
  -- Coller sans point : à côté de l'original (décalé de 20 cm à chaque
  -- collage ; une ouverture glisse le long de son mur) ; sur un autre
  -- niveau : à la même place. Coller avec un point (menu d'un endroit vide) :
  -- là (une ouverture : sur le mur le plus proche).
  -- ------------------------------------------------------------
  local function clipLocked(kind)
    if locked() and (kind == "wall" or kind == "opening") then
      ui.toast(tr("edit.locked"), { kind = "warn" })
      return true
    end
    return false
  end

  local function copySel(quiet)
    local o = objOf(S.sel)
    if not o then
      ui.toast(tr("edit.noSelection"))
      return false
    end
    S.clip = { kind = S.sel.kind, obj = deepcopy(o), level = S.home.current, n = 0 }
    if quiet ~= true then
      ui.toast(tr("edit.copied"))
    end
    return true
  end

  local function cutSel()
    if not objOf(S.sel) then
      return ui.toast(tr("edit.noSelection"))
    end
    if clipLocked(S.sel.kind) then
      return
    end
    copySel(true)
    EV.delete(S.VV)
    ui.toast(tr("edit.cut"))
  end

  local function pasteClip(at)
    local c = S.clip
    if not c then
      return ui.toast(tr("edit.clipEmpty"))
    end
    if clipLocked(c.kind) then
      return
    end
    local o = deepcopy(c.obj)
    local step = (c.level == S.home.current) and (c.n + 1) or c.n
    if c.kind == "wall" then
      local dx, dy = 20 * step, 20 * step
      if at then
        dx, dy = at[1] - (o.x1 + o.x2) / 2, at[2] - (o.y1 + o.y2) / 2
      end
      o.x1, o.y1, o.x2, o.y2 = R(o.x1 + dx), R(o.y1 + dy), R(o.x2 + dx), R(o.y2 + dy)
    elseif c.kind == "opening" then
      local ox, oy, placed = o.x, o.y, false
      local a = math.rad(o.angle)
      local tries = { { ox, oy } }
      if at then
        tries = { { at[1], at[2] } }
      elseif step > 0 then
        tries = { { ox + math.cos(a) * o.width * step, oy + math.sin(a) * o.width * step },
                  { ox - math.cos(a) * o.width * step, oy - math.sin(a) * o.width * step } }
      end
      for _, p in ipairs(tries) do
        if not placed then
          o.x, o.y = ox, oy
          placed = placeOnWall(o, p[1], p[2])
        end
      end
      if not placed then
        return ui.toast(tr("edit.clickWall", H.TYPE[o.type].name), { kind = "warn" })
      end
    elseif at then                                          -- un objet, un nom
      o.x, o.y = R(at[1]), R(at[2])
    else
      o.x, o.y = o.x + 20 * step, o.y + 20 * step
    end
    pushUndo()
    local list = listOf(c.kind)
    list[#list + 1] = o
    S.sel = { kind = c.kind, i = #list }
    c.n = c.n + 1
  end

  local function duplicateSel()                              -- (le presse-papiers ne change pas)
    local o = objOf(S.sel)
    if not o then
      return ui.toast(tr("edit.noSelection"))
    end
    if clipLocked(S.sel.kind) then
      return
    end
    local keep = S.clip
    S.clip = { kind = S.sel.kind, obj = deepcopy(o), level = S.home.current, n = 0 }
    pasteClip(nil)
    S.clip = keep
  end

  -- Premier plan / arrière-plan : l'ordre de la liste est l'ordre du dessin
  -- (le dernier est dessiné par-dessus). Pour les objets (mobilier).
  local function reorder(toFront)
    local o = objOf(S.sel)
    if not o then
      return ui.toast(tr("edit.noSelection"))
    end
    if clipLocked(S.sel.kind) then
      return
    end
    local list = listOf(S.sel.kind)
    local i = S.sel.i
    if (toFront and i == #list) or (not toFront and i == 1) then
      return
    end
    pushUndo()
    table.remove(list, i)
    if toFront then
      list[#list + 1] = o
      S.sel.i = #list
    else
      table.insert(list, 1, o)
      S.sel.i = 1
    end
  end

  -- L'action d'un élément de menu ou de bouton ; false : ce n'en est pas une.
  local function clipAction(id)
    if id == "cut" then
      cutSel()
    elseif id == "copy" then
      copySel()
    elseif id == "paste" then
      pasteClip(nil)
    elseif id == "duplicate" then
      duplicateSel()
    elseif id == "front" then
      reorder(true)
    elseif id == "back" then
      reorder(false)
    else
      return false
    end
    return true
  end

  function EV.cut() cutSel() end
  function EV.copy() copySel() end
  function EV.paste() pasteClip(nil) end
  function EV.duplicate() duplicateSel() end
  function EV.toFront() reorder(true) end
  function EV.toBack() reorder(false) end

  local function splitWall()
    local w = S.sel and S.sel.kind == "wall" and S.home.walls[S.sel.i]
    if not w then
      return
    end
    pushUndo()
    local cx, cy = R((w.x1 + w.x2) / 2), R((w.y1 + w.y2) / 2)
    table.insert(S.home.walls, S.sel.i + 1, { x1 = cx, y1 = cy, x2 = w.x2, y2 = w.y2, thickness = w.thickness,
                                          partition = w.partition })
    w.x2, w.y2 = cx, cy
  end

  -- Le mur sous un point (sans les ouvertures ni les objets posés dessus).
  local function wallAt(x, y)
    local tol = 6 / view.z
    for i = #S.home.walls, 1, -1 do
      local w = S.home.walls[i]
      if segDist(x, y, w.x1, w.y1, w.x2, w.y2) <= w.thickness / 2 + tol / 2 then
        return i
      end
    end
  end

  -- Joindre deux murs (H.join2walls) : on choisit le 1er mur (clic droit
  -- dessus, ou touche J), puis on clique le 2e. Le 1er est rallongé ou
  -- raccourci jusqu'au 2e ; du côté où on l'a cliqué, il est gardé.
  -- Maj enfoncée au 2e clic : toujours un coin (deux murs en X : les deux
  -- sont raccourcis).
  local function startJoin(i, x, y)
    if locked() then
      return ui.toast(tr("edit.locked"), { kind = "warn" })
    end
    local w = S.home.walls[i]
    if not w then
      return
    end
    if not x then
      x, y = (w.x1 + w.x2) / 2, (w.y1 + w.y2) / 2
    end
    S.joinFrom = { i = i, x = x, y = y }
    S.sel, S.drag = { kind = "wall", i = i }, nil
    ui.toast(tr("edit.joinAsk"))
  end

  finishJoin = function(x, y)
    local f = S.joinFrom
    S.joinFrom = nil
    local j = wallAt(x, y)
    local a, b = S.home.walls[f.i], j and S.home.walls[j]
    if not (a and b) or j == f.i then
      return ui.toast(tr("edit.joinCancel"))
    end
    local before = snapshot()
    local r, why = H.join2walls(a, f.x, f.y, b, x, y, shiftDown() and "corner" or nil)
    if not r then
      return ui.toast(tr(why == "parallel" and "edit.joinParallel" or "edit.joinShort"), { kind = "warn" })
    end
    pushUndo(before)
    S.sel = { kind = "wall", i = f.i }
  end

  local function rename()
    local r = S.sel and S.sel.kind == "room" and S.home.rooms[S.sel.i]
    if not r then
      return
    end
    local i = S.sel.i
    ui.prompt(tr("room.renameTitle"), tr("room.renameAsk"), r.name, function(t)
      if t and S.home.rooms[i] then
        pushUndo()
        S.home.rooms[i].name = t
      end
    end)
  end

  -- Le menu d'une ouverture : « Changer en » un élément par autre type.
  local function openingMenu(o)
    local items = {}
    local function add(name, act)
      items[#items + 1] = { name = name, act = act }
    end
    add(tr("menu.flipH"), mirrorH)
    add(tr("menu.flipV"), mirrorV)
    add(tr("menu.rotate"), rotate90)
    items[#items + 1] = { sep = true }
    add(tr("menu.cut"), cutSel)
    add(tr("menu.copy"), copySel)
    add(tr("menu.paste"), function() pasteClip(nil) end)
    add(tr("menu.duplicate"), duplicateSel)
    items[#items + 1] = { sep = true }
    for _, t in ipairs(H.TYPES) do
      if t.id ~= o.type then
        add(tr("menu.changeTo", t.name:lower()), setTypeOf(t.id))
      end
    end
    items[#items + 1] = { sep = true }
    add(tr("menu.delete"), EV.delete)
    S.VV.openingItems = items
    ui.execute("openingMenu")
  end

  local function onRight(V, x, y)
    local hit = hitTest(x, y)
    if not hit then
      if V.areas == false then            -- (pièces masquées : rien à nommer)
        return
      end
      local id = H.zoneAt(zones(), x, y)
      S.VV.emptyItems = { { name = tr((id and not roomOfZone(id)) and "menu.nameRoom" or "menu.addLabel"),
                            act = function() nameRoom(x, y) end },
                          { sep = true },
                          { name = tr("menu.paste"), act = function() pasteClip({ x, y }) end } }
      ui.execute("emptyMenu")
      return
    end
    S.sel = hit
    S.selAt = { x, y, hit.i }
    if hit.kind == "opening" then
      openingMenu(S.home.openings[hit.i])
    elseif hit.kind == "wall" then
      ui.execute(S.home.walls[hit.i].partition and "partitionMenu" or "wallMenu")
    elseif hit.kind == "furniture" then
      ui.execute("furnitureMenu")
    else
      ui.execute("roomMenu")
    end
  end

  -- Les menus du clic droit (l'élément cliqué : sel). Chaque menu a son
  -- action (onClick du popupmenu, reportée ici par homedit.lua) ; elle
  -- reçoit l'élément choisi, son id dit quoi faire. (Les boutons du
  -- panneau : EV.wallJoin, EV.wallSplit, EV.furnRotate, EV.furnDuplicate,
  -- EV.delete : les mêmes gestes.)
  local function wallToggle()
    local w = S.sel and S.sel.kind == "wall" and S.home.walls[S.sel.i]
    if not w then
      return
    end
    pushUndo()
    w.partition = not w.partition or nil
  end

  -- wallMenu et partitionMenu (un mur, une cloison).
  function EV.wallMenuClick(V, c, n, name, item)
    local id = item and item.id
    if clipAction(id) then
      return
    end
    if id == "wallJoin" then
      EV.wallJoin(V)
    elseif id == "wallSplit" then
      EV.wallSplit(V)
    elseif id == "wallToggle" then
      wallToggle()
    elseif id == "delete" then
      EV.delete(V)
    end
  end

  -- furnitureMenu (un objet).
  function EV.furnitureMenuClick(V, c, n, name, item)
    local id = item and item.id
    if clipAction(id) then
      return
    end
    if id == "furnRotate" then
      furnRotate()
    elseif id == "furnMirror" then
      furnMirror()
    elseif id == "furnDuplicate" then
      furnDuplicate()
    elseif id == "delete" then
      EV.delete(V)
    end
  end

  -- roomMenu (le nom d'une pièce).
  function EV.roomMenuClick(V, c, n, name, item)
    local id = item and item.id
    if clipAction(id) then
      return
    end
    if id == "roomRename" then
      rename()
    elseif id == "delete" then
      EV.delete(V)
    end
  end

  S.pushUndo = pushUndo
  S.change = change
  S.doUndo = doUndo
  S.doRedo = doRedo
  S.pickObject = pickObject
  S.CONSTRUCTION = CONSTRUCTION
  S.onPress = onPress
  S.onDrag = onDrag
  S.endDrag = endDrag
  S.selFurniture = selFurniture
  S.furnRotate = furnRotate
  S.furnDuplicate = furnDuplicate
  S.splitWall = splitWall
  S.wallAt = wallAt
  S.startJoin = startJoin
  S.onRight = onRight
end
