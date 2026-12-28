-- Directives (Lua comments, read by the tools that build the program):
--   PC, LuaToExe / LuaToExeW:
--#icon "homedit.ico"
--#include "homedit_file.lua"
--#include "homedit_units.lua"
--#include "homedit_geom.lua"
--#include "homedit_obj.lua"
--#include "homedit_dims.lua"
--#include "homedit_draw.lua"
--#include "homedit_pdf.lua"
--#include "homedit_edit.lua"
--#include "homedit_levels.lua"
--#include "homedit_props.lua"
--#include "homedit_3d.lua"
--#include "homedit_roof.lua"
--#include "homedit_measure.lua"
--#include "homedit_bg.lua"
--#include "homedit_bgrot.lua"
--#include "homedit3d.html"
--#include "homedit.form"
--#include "homedit.lua"
-- ============================================================
-- HOMEDIT - le code de homedit.form (fait avec formedit).
-- Éditeur de plan de maison simplifié : murs, portes, fenêtres, porte
-- d'entrée, porte de garage, porte-fenêtre. Les pièces sont calculées :
-- ce sont les zones fermées par les murs (surface comprise) ; l'outil
-- « Nom de pièce » leur donne un nom. Des niveaux (cave, sous-sol, étages)
-- et des objets 2D à poser (mobilier : bibliothèque du dossier objects,
-- un fichier *.homeditobj par catégorie).
-- Le plan est un fichier Lua (voir homedit_file.lua) ; un fichier Sweet
-- Home 3D (.sh3d) peut être importé.
--   Souris : molette = zoom, glisser le fond = déplacer la vue,
--            clic droit = menu de l'élément.
--   Touches : Suppr, Ctrl+X / C / V / D (couper, copier, coller, dupliquer), flèches (1 cm), Ctrl+Z / Ctrl+Y, Ctrl+S, Ctrl+O,
--             Ctrl+N, Échap, F (tout voir), 1..9, 0 (outils), M (mesure).
-- ============================================================
local ui, form = ...
if type(ui) ~= "table" then                     -- lancé comme programme : ouvre son formulaire
  local HERE = (arg and arg[0] or ""):match("^(.*[/\\])") or ""
  package.path = HERE .. "?.lua;" .. package.path
  ui = require("lib.skin")
  require("lib.skinform")
  ui.runForm("homedit", { config = "homedit" })
  return
end

-- ce que homedit et ses modules partagent : l'état et les fonctions
local S = {}

local DIR = (type(form) == "table" and form._dir) or ""
package.path = DIR .. "?.lua;" .. package.path
-- Les dossiers langs et objects : à côté de l'exe (_APP_PATH). Lancé en
-- script (LuaToExeW -r), _APP_PATH est le dossier de LuaToExeW : alors
-- ceux du dossier du formulaire (DIR).
local function dirExists(d) return os.rename(d, d) and true or false end
S.APPDIR = DIR
local APPPATH = DIR              -- le dossier de l'exe : celui des dialogues Ouvrir / Enregistrer par défaut
if _APP_PATH and _APP_PATH ~= "" then
  local a = _APP_PATH:match("[/\\]$") and _APP_PATH or (_APP_PATH .. "\\")
  APPPATH = a
  if dirExists(a .. "objects") or dirExists(a .. "langs") then
    S.APPDIR = a
  end
end
local H = require("homedit_file")
local iup = ui.iup
local mix = ui.mix
S.G = ui                     -- où le plan se dessine : l'écran (ui), ou un PDF (pdfdoc)

local F = {}

-- (les cotes et les surfaces : masquées seulement pendant le déplacement d'un objet)
local HIDE_DIMS_DELAY = 0

-- ------------------------------------------------------------
-- État
-- ------------------------------------------------------------
S.home = H.new()
S.path = nil                 -- le fichier .homedit du plan (nil : pas encore enregistré)
S.lastDir = APPPATH
S.modified = false
S.sel = nil                  -- { kind = "wall" | "opening" | "room", i = n }
S.undo, S.redo = {}, {}
S.lastKey, S.lastT = nil, -10
-- fast : pendant un glisser, un zoom ou la pose d'un objet, les cotes sont
-- masquées (elles reviennent ensuite) ; wheelAt, movedAt : l'heure du
-- dernier zoom molette, du dernier mouvement de la souris sur le plan.
local view = { z = 0.5, ox = 0, oy = 0, fit = true, fast = false, wheelAt = -10 }
local cv = { x1 = 0, y1 = 0, x2 = 100, y2 = 100, id = "" }
S.drag = nil                 -- glissement en cours
local U = {}                     -- les unités de la langue en cours (setUnits, plus bas)
S.joinFrom = nil             -- joindre deux murs : { i = le 1er mur, x, y = le point cliqué dessus }
S.selAt = nil                -- le point cliqué pour choisir sel : { x, y, i }
S.VV = {}                    -- les valeurs du formulaire
S.placeDef, S.placeAngle = nil, 0                   -- l'objet à poser (outil « object ») et son angle
S.dimZ, S.dimRuns, S.dimOut = nil, nil, nil   -- les cotes calculées (pour ces zones)

-- ------------------------------------------------------------
-- Langues et unités (lib/skinform/i18n.lua) : un fichier par langue dans
-- le dossier langs (fr.lua, en.lua...) : les textes du formulaire (forms),
-- du programme (strings : tr("tool.wall")), les noms des objets
-- (categories, objects), et les usages du pays (units) : l'unité des
-- champs (cm, pouces), des cotes (3,59 ; 11'-9"), des surfaces (m², ft²),
-- le séparateur décimal, l'aimant, la grille, le papier, la date, les
-- échelles du PDF et les mesures d'un nouveau plan. Le plan reste en cm.
-- ------------------------------------------------------------
local VERSION = "1.1.0"                            -- version de homedit (affichée dans « À propos »)
local I18n = require("lib.skinform.i18n")
S.lang = nil                                         -- les langues (faites à l'ouverture)

S.ui = ui
S.DIR = DIR
S.H = H
S.iup = iup
S.mix = mix
S.F = F
S.ev = {}                    -- les événements faits par les modules (reportés ici, plus bas)
S.view = view
S.cv = cv
S.U = U

-- ------------------------------------------------------------
-- Les menus du clic droit : un composant « popupmenu » du formulaire par
-- contexte (wallMenu, roomMenu...) ; chacun a son action (wallMenuClick,
-- roomMenuClick... dans homedit_edit et homedit_levels), qui reçoit
-- l'élément choisi. Deux menus dont les choix changent sont remplis par
-- le code (openingMenu, emptyMenu) : chaque élément porte son action.
-- ------------------------------------------------------------
function F.ctxChosen(V, c, n, name, item)
  if item.act then
    item.act(V)
  end
end
-- ------------------------------------------------------------
-- Les modules (chacun prend et donne par S)
-- ------------------------------------------------------------
require("homedit_units")(S)
require("homedit_geom")(S)
require("homedit_obj")(S)
require("homedit_dims")(S)
require("homedit_draw")(S)
require("homedit_pdf")(S)
require("homedit_3d")(S)
require("homedit_roof")(S)
require("homedit_measure")(S)
require("homedit_bgrot")(S)
require("homedit_bg")(S)
require("homedit_edit")(S)
require("homedit_levels")(S)
require("homedit_props")(S)

local PAPER = S.PAPER
local TOOLS = S.TOOLS
local WALL = S.WALL
local fieldText = S.fieldText
local fld = S.fld
local lenText = S.lenText
local setUnits = S.setUnits
local sizeText = S.sizeText
local thickOf = S.thickOf
local tr = S.tr
local wallColor = S.wallColor
local viewBounds = S.viewBounds
local fitView = S.fitView
local ghostLevel = S.ghostLevel
local hitTest = S.hitTest
local locked = S.locked
local objOf = S.objOf
local shiftDown = S.shiftDown
local snapXY = S.snapXY
local sx = S.sx
local sy = S.sy
local wallLen = S.wallLen
local wx = S.wx
local wy = S.wy
local zones = S.zones
local zoomAt = S.zoomAt
local O = S.O
local drawFurniture = S.drawFurniture
local drawFurnitureSel = S.drawFurnitureSel
local fitToWall = S.fitToWall
local newFurniture = S.newFurniture
local drawExteriorDims = S.drawExteriorDims
local drawInteriorDims = S.drawInteriorDims
local band = S.band
local drawGrid = S.drawGrid
local drawOpening = S.drawOpening
local drawOpeningSel = S.drawOpeningSel
local drawRoomLabels = S.drawRoomLabels
local drawZones = S.drawZones
local handle = S.handle
local exportPdf = S.exportPdf
local printPlan = S.printPlan
local CONSTRUCTION = S.CONSTRUCTION
local change = S.change
local doRedo = S.doRedo
local doUndo = S.doUndo
local endDrag = S.endDrag
local furnRotate = S.furnRotate
local onDrag = S.onDrag
local onPress = S.onPress
local onRight = S.onRight
local startJoin = S.startJoin
local wallAt = S.wallAt
local LVH = S.LVH
local levelBar = S.levelBar
local switchLevel = S.switchLevel

-- ------------------------------------------------------------
-- Les événements du formulaire faits par les modules : ils sont ici (les
-- événements d'un formulaire sont dans son code) et reportés au module
-- qui fait le travail (S.ev, rempli par homedit_props, homedit_edit,
-- homedit_levels).
-- ------------------------------------------------------------
local EV = S.ev

function F.onFrame(V, w) return EV.onFrame(V, w) end            -- homedit_props

-- Le plan (panneau Plan) et ses niveaux
function F.nameChanged(V) EV.nameChanged(V) end
function F.infoChanged(V, c) EV.infoChanged(V, c) end
function F.roofChanged(V) EV.roofChanged(V) end
function F.northChanged(V) EV.northChanged(V) end
function F.heightChanged(V) EV.heightChanged(V) end
function F.levelNameChanged(V) EV.levelNameChanged(V) end
function F.levelElevChanged(V) EV.levelElevChanged(V) end
function F.levelDelete(V) EV.levelDelete(V) end
function F.bgChoose(V) EV.bgChoose(V) end                      -- l'image de fond (homedit_bg)
function F.bgRemove(V) EV.bgRemove(V) end
function F.bgScale(V) EV.bgScale(V) end
function F.bgMove(V) EV.bgMove(V) end
function F.bgTurn(V) EV.bgTurn(V) end
function F.bgLevel(V) EV.bgLevel(V) end
function F.bgAngle(V) EV.bgAngle(V) end
function F.bgChanged(V) EV.bgChanged(V) end

-- Les outils
function F.toolChanged(V) EV.toolChanged(V) end
function F.thickChanged(V) EV.thickChanged(V) end
function F.lockChanged(V) EV.lockChanged(V) end

-- L'élément choisi : mur, ouverture, pièce, objet (homedit_props)
function F.wallChanged(V, c) EV.wallChanged(V, c) end
function F.wallJoin(V) EV.wallJoin(V) end
function F.wallSplit(V) EV.wallSplit(V) end
function F.typeChanged(V, c) EV.typeChanged(V, c) end
function F.openingChanged(V, c) EV.openingChanged(V, c) end
function F.roomChanged(V) EV.roomChanged(V) end
function F.furnChanged(V, c) EV.furnChanged(V, c) end
function F.furnRotate(V) EV.furnRotate(V) end
function F.furnDuplicate(V) EV.furnDuplicate(V) end
function F.delete(V) EV.delete(V) end                            -- homedit_edit

-- Les menus du clic droit (homedit_edit) et des niveaux (homedit_levels)
function F.wallMenuClick(V, c, n, name, item) EV.wallMenuClick(V, c, n, name, item) end
function F.furnitureMenuClick(V, c, n, name, item) EV.furnitureMenuClick(V, c, n, name, item) end
function F.roomMenuClick(V, c, n, name, item) EV.roomMenuClick(V, c, n, name, item) end
function F.levelMenuClick(V, c, n, name, item) EV.levelMenuClick(V, c, n, name, item) end
function F.levelAddMenuClick(V, c, n, name, item) EV.levelAddMenuClick(V, c, n, name, item) end

-- ------------------------------------------------------------
-- Barres de défilement : la plage (cm) va du plan, avec une marge, à la
-- vue ; elle reste fixe pendant qu'on glisse le curseur.
-- ------------------------------------------------------------
local SB = 14                    -- épaisseur des barres (px)
local sbRange = {}
local function scrollBar(id, vertical, x1, y1, x2, y2)
  local pg = (vertical and (cv.y2 - cv.y1) or (cv.x2 - cv.x1)) / view.z   -- la part visible (cm)
  local o = vertical and view.oy or view.ox
  local key = vertical and "v" or "h"
  local r = sbRange[key]
  if not (r and ui.held(id .. "_th")) then
    local a, b, c, d = viewBounds()
    local lo, hi = vertical and b or a, vertical and d or c
    local mg = 300 + pg / 2
    r = { math.min(lo - mg, o), math.max(hi + mg, o + pg) }
    sbRange[key] = r
  end
  local pos = o - r[1]
  local np = ui.scrollbar(id, x1, y1, x2, y2, pos, pg, r[2] - r[1], { vertical = vertical, step = pg / 10 })
  if math.abs(np - pos) > 1e-6 then
    if vertical then
      view.oy = r[1] + np
    else
      view.ox = r[1] + np
    end
  end
end

-- ------------------------------------------------------------
-- La zone du plan (contrôle "custom" plan, onDraw = drawPlan)
-- ------------------------------------------------------------
-- Un objet posé est-il affiché ? Les fenêtres de toit ont leur case, les
-- autres objets la case « Objets ».
function S.shown(f, V)
  if f.obj == "divers/faitiere" then     -- (la toiture : toujours visible, pas un objet)
    return true
  end
  if f.obj == "divers/velux" then
    return V.roofwins ~= false
  end
  return V.furniture ~= false
end

-- La boussole : l'aiguille rouge montre le nord du plan.
local function drawCompass(x, y)
  local a = math.rad(S.home.north or 0)
  local ux, uy = math.sin(a), -math.cos(a)               -- vers le nord, à l'écran
  local function pt(u, v) return x + ux * u - uy * v, y + uy * u + ux * v end
  local function tri(u, c)
    local x1, y1 = pt(u, 0)
    local x2, y2 = pt(0, 5)
    local x3, y3 = pt(0, -5)
    ui.poly({ x1, y1, x2, y2, x3, y3 }, c)
  end
  ui.ellipse(x, y, 26, 26, PAPER)
  ui.ellipse(x, y, 26, 26, ui.P.border, 1)
  tri(15, { 192, 57, 43 })
  tri(-15, { 140, 148, 160 })
  local nx, ny = pt(20, 0)
  ui.text("N", nx, ny, ui.P.text, ui.F.s, "c")
end

function F.drawPlan(V, c, x1, y1, x2, y2, pid)
  S.VV = V
  -- les textes à ascenseur montrent leur début (un memo se place à la fin)
  S.textTop = S.textTop or {}
  for _, name in ipairs({ "planInfo", "houseInfo", "help" }) do
    local id = pid:sub(1, #pid - #c.id) .. name            -- (l'id du champ à l'écran : celui du plan, à son nom près)
    local t = ui.getText(id)
    if t ~= S.textTop[id] then
      S.textTop[id] = t
      ui.select(id, 0, 0)
    end
  end
  local ox2, oy2 = x2, y2                                -- (la place des barres de défilement)
  local ly1 = y1                                         -- (la barre des niveaux, en haut)
  x2, y2 = x2 - SB, y2 - SB
  y1 = y1 + LVH
  cv.x1, cv.y1, cv.x2, cv.y2 = x1, y1, x2, y2
  local id = pid .. ":zone"
  cv.id = id
  if view.fit then
    fitView()
    view.fit = false
  end
  local selObj = objOf(S.sel)
  -- pendant un glisser, et juste après un zoom molette : dessin rapide ;
  -- une image lissée suit dès que c'est fini
  -- (la souris qui bouge sur le plan aussi : lissé quand elle s'arrête)
  local now = ui.clock()
  local mx0, my0 = ui.mouse()
  if mx0 ~= view.lastMx or my0 ~= view.lastMy then
    if mx0 >= x1 and mx0 <= x2 and my0 >= y1 and my0 <= y2 then
      view.movedAt = now
    end
    view.lastMx, view.lastMy = mx0, my0
  end
  -- (et l'objet à poser qui suit la souris : tant qu'elle bouge)
  local zooming = now - view.wheelAt < 0.25
                  or ((V.tool == "object" or V.tool == "velux" or V.tool == "faitiere") and S.placeDef ~= nil and now - (view.movedAt or -10) < 0.2)
  -- pendant un glisser, un zoom ou la pose d'un objet : sans les cotes
  view.fast = S.drag ~= nil or zooming
  if zooming then
    ui.animate()
  end
  -- cotes et surfaces : masquées seulement pendant qu'on déplace un objet (ou
  -- qu'un objet à poser suit la souris) ; un zoom ou un glisser du plan les garde
  view.hideDims = (S.drag ~= nil and S.drag.kind == "move") or (zooming and now - view.wheelAt >= 0.25)
  view.waitDims = false

  ui.clip(x1, y1, x2, y2)
  ui.rect(x1, y1, x2, y2, PAPER)
  if V.grid then
    drawGrid(x1, y1, x2, y2)
  end
  S.drawBackground()
  if V.areas and not S.bgVisible() then                  -- (le fond des pièces cacherait l'image)
    drawZones(S.sel and S.sel.kind == "room" and H.zoneAt(zones(), selObj.x, selObj.y) or nil)
  end
  local g = ghostLevel()                                 -- le niveau voisin, en transparence
  if g then
    local gc = mix(WALL, PAPER, 0.8)
    for _, w in ipairs(g.walls) do band(w.x1, w.y1, w.x2, w.y2, w.thickness / 2, gc) end
  end
  for i, w in ipairs(S.home.walls) do
    band(w.x1, w.y1, w.x2, w.y2, w.thickness / 2,
         (S.sel and S.sel.kind == "wall" and S.sel.i == i) and ui.P.accent or wallColor(w))
  end
  for i, o in ipairs(S.home.openings) do drawOpening(o, S.sel and S.sel.kind == "opening" and S.sel.i == i) end
  S.drawUnderWalls()
  for pass = 1, 2 do                                     -- les objets : les velux en dernier, devant les meubles
    for i, f in ipairs(S.home.furniture) do
      if S.shown(f, V) and (f.obj == "divers/velux") == (pass == 2) then
        drawFurniture(f, S.sel and S.sel.kind == "furniture" and S.sel.i == i)
      end
    end
  end
  S.drawMinHeight()
  if V.areas or V.surfaces then
    drawRoomLabels()
  end
  if V.lengths and not view.hideDims then
    drawInteriorDims()
  end
  if V.extdims and not view.hideDims then
    drawExteriorDims()
  end

  if selObj and S.sel.kind == "wall" then                  -- les poignées du mur choisi
    handle(sx(selObj.x1), sy(selObj.y1))
    handle(sx(selObj.x2), sy(selObj.y2))
  elseif selObj and S.sel.kind == "opening" then           -- le cadre de l'ouverture choisie
    drawOpeningSel(selObj)
  elseif selObj and S.sel.kind == "furniture" then
    drawFurnitureSel(selObj)
  elseif selObj and S.sel.kind == "room" and V.areas then  -- (pièces masquées : pas de cadre)
    -- (une pièce en partie trop basse : une ligne de plus, la surface au sol en rouge)
    local z = zones()
    local id = H.zoneAt(z, selObj.x, selObj.y)
    local low = V.surfaces ~= false and not view.hideDims and id and z.low and (z.low[id] or 0) > 100
    ui.frame(sx(selObj.x) - 54, sy(selObj.y) - 18, sx(selObj.x) + 54, sy(selObj.y) + (low and 32 or 18), 6, ui.P.accent)
  end

  local mx, my = ui.mouse()
  local inside = mx >= x1 and mx <= x2 and my >= y1 and my <= y2
  local wxm, wym = wx(mx), wy(my)
  if (V.tool == "object" or V.tool == "velux" or V.tool == "faitiere") and S.placeDef and inside and not S.drag then   -- l'objet à poser, sous la souris
    local f = newFurniture(S.placeDef, wxm, wym, S.placeAngle)
    f.x, f.y = snapXY(wxm, wym)
    if V.snap and not shiftDown() then
      fitToWall(f)
    end
    drawFurniture(f, false, true)
  end
  if S.joinFrom and inside then                            -- joindre : le 2e mur, sous la souris
    local j = wallAt(wxm, wym)
    local w = j and j ~= S.joinFrom.i and S.home.walls[j]
    if w then
      band(w.x1, w.y1, w.x2, w.y2, w.thickness / 2, mix(ui.P.accent, PAPER, 0.45))
    end
  end
  if S.drag and S.drag.kind == "wall" then                   -- le mur en cours
    local d = S.drag
    band(d.x1, d.y1, d.x2, d.y2, (d.th or thickOf("wall")) / 2, mix(ui.P.accent, PAPER, 0.3))
    ui.text(lenText(math.sqrt((d.x2 - d.x1) ^ 2 + (d.y2 - d.y1) ^ 2)), mx + 14, my - 14, ui.P.accent, ui.F.b)
  end
  S.drawMeasure(V, wxm, wym, inside)
  S.drawBgLine(V)
  drawCompass(x2 - 36, y1 + 40)
  ui.noclip()
  ui.rect(x1, y1, x2, y2, ui.P.border, "STROKE")

  -- ---------- barres de défilement ----------
  scrollBar(id .. ":hs", false, x1, y2, x2, oy2)
  scrollBar(id .. ":vs", true, x2, y1, ox2, y2)
  ui.rect(x2, y2, ox2, oy2, mix(ui.P.border, PAPER, 0.6))
  levelBar(id, x1, ly1, ox2)

  -- ---------- entrées ----------
  -- motion : chaque mouvement de la souris redessine (les coordonnées,
  -- l'objet à poser), au lieu de redessiner sans cesse 25 fois par seconde
  ui.area(id, x1, y1, x2, y2, { wheel = true, focus = true, motion = true })
  if inside then
    V.coords = tr("status.coords", fld(wxm), fld(wym), U.unit)
  end
  local wh = ui.wheel(id)
  if wh then
    zoomAt(mx, my, 1.2 ^ wh)
    view.wheelAt = ui.clock()
  end
  local px, py = ui.pressed(id)
  if px then
    onPress(V, wx(px), wy(py), px, py)
  end
  local rc, rx, ry = ui.rightClicked(id)
  if rc then
    if S.joinFrom then                                    -- (joindre : annulé)
      S.joinFrom = nil
      ui.toast(tr("edit.joinCancel"))
    elseif (V.tool or "select") ~= "select" then        -- un autre outil : le clic droit revient à Sélection
      V.tool, S.drag = "select", nil
    else
      onRight(V, wx(rx), wy(ry))
    end
  end
  if S.drag then
    if ui.held(id) then   -- (puis une image lissée)
      onDrag(V, wxm, wym, mx, my)
    else
      endDrag()
      ui.animate()
    end
  end
  -- flèches : déplace la sélection d'une unité des champs (1 cm, 1 pouce)
  for _, k in ipairs(ui.keys(id)) do
    local dx, dy = 0, 0
    if k == iup.K_LEFT then
      dx = -U.k
    elseif k == iup.K_RIGHT then
      dx = U.k
    elseif k == iup.K_UP then
      dy = -U.k
    elseif k == iup.K_DOWN then
      dy = U.k
    end
    local o = objOf(S.sel)
    if V.tool == "bgmove" and (dx ~= 0 or dy ~= 0) then
      S.bgNudge(dx, dy)
    elseif o and (dx ~= 0 or dy ~= 0) then
      change("arrows:" .. S.home.current .. ":" .. S.sel.kind .. ":" .. S.sel.i)
      if S.sel.kind == "wall" then
        o.x1, o.y1, o.x2, o.y2 = o.x1 + dx, o.y1 + dy, o.x2 + dx, o.y2 + dy
      else
        o.x, o.y = o.x + dx, o.y + dy
      end
    end
  end

  -- la barre d'état
  V.status = tr("tool." .. (V.tool or "select"))
  if V.tool == "measure" then
    V.status = S.measureText() or V.status
  elseif V.tool == "bgscale" or V.tool == "bgmove" or V.tool == "bglevel" then
    V.status = tr("tool." .. V.tool)
  elseif V.tool == "object" and S.placeDef then
    V.status = tr("status.place", S.placeDef.name, sizeText(S.placeDef.width, S.placeDef.depth), tr("tool.object"))
  elseif inside and not S.drag then
    local h = hitTest(wxm, wym)
    local o = objOf(h)
    if h and h.kind == "furniture" then
      V.status = tr("status.furniture", o.name, sizeText(o.width, o.depth))
    elseif h and h.kind == "wall" then
      V.status = tr(o.partition and "status.partition" or "status.wall",
                    lenText(wallLen(o)), fieldText(o.thickness))
    elseif h and h.kind == "opening" then
      V.status = tr("status.opening", H.TYPE[o.type].name, sizeText(o.width, o.height), o.leaves, fieldText(o.elevation),
                    o.sidelight ~= "none" and tr("status.sidelight", fieldText(o.sidelightWidth)) or "")
    elseif h then
      local zid = H.zoneAt(zones(), o.x, o.y)
      V.status = tr("status.room", o.name, zid and (" : " .. H.m2(zones().area[zid])) or "")
    else
      local zid = H.zoneAt(zones(), wxm, wym)
      if zid then
        V.status = tr("status.unnamed", H.m2(zones().area[zid]))
      end
    end
  end
end

function F.drawObjects(V, c, x1, y1, x2, y2, pid)
  S.VV = V
  O.drawLibrary(V, x1, y1, x2, y2, pid)
end

-- ------------------------------------------------------------
-- Fichiers
-- ------------------------------------------------------------
local function fileExists(p)
  local f = io.open(p, "rb")
  if f then
    f:close()
    return true
  end
  return false
end

local function dirOf(p) return p:match("^(.*[/\\])") or "" end

-- Associe l'extension .homedit à cet exe (registre de l'utilisateur, HKCU :
-- sans droits d'administrateur) : au premier lancement, puis chaque fois
-- que l'exe a changé de place. Lancé en script (LuaToExeW -r) : rien.
-- (lib/fileassoc : un script .vbs lancé par wscript, sans fenêtre de console)
local function registerExtension()
  require("lib.fileassoc").register{
    ext = ".homedit", progId = "homedit.plan", description = "Plan homedit",
    config = ui.config,
  }
end

-- Les plans récents (réglages, section [recent.homedit]) : le menu de la
-- flèche du bouton « Ouvrir » (popupmenu recentMenu, V.recentItems).
local RECENT_MAX = 10

local function recentList()
  return ui.config and ui.config:list("recent.homedit") or {}
end

local function updateRecent()
  local items = {}
  for _, p in ipairs(recentList()) do
    items[#items + 1] = { name = p, path = p }
  end
  if #items == 0 then
    items[1] = { name = tr("recent.none"), off = true }
  else
    items[#items + 1] = { sep = true }
    items[#items + 1] = { name = tr("recent.clear"), clear = true }
  end
  S.VV.recentItems = items
end

local function saveRecent(list)
  local c = ui.config
  if c then
    c:setList("recent.homedit", list)
    pcall(c.save, c)
  end
  updateRecent()
end

-- La liste sans p (une copie).
local function recentWithout(p)
  local list = {}
  for _, x in ipairs(recentList()) do
    if x:lower() ~= p:lower() then
      list[#list + 1] = x
    end
  end
  return list
end

local function addRecent(p)
  local list = recentWithout(p)
  table.insert(list, 1, p)
  list[RECENT_MAX + 1] = nil
  saveRecent(list)
end

-- Le dernier plan ouvert / enregistré, gardé tout de suite dans les réglages.
local function rememberFile(p)
  local c = ui.config
  if not (c and p) then
    return
  end
  c:set("homedit", "lastFile", p)
  c:set("homedit", "lastDir", dirOf(p))
  pcall(c.save, c)
  addRecent(p)
end

local function setHome(p, newPath)
  S.home, S.path = p, newPath
  rememberFile(newPath)
  S.modified, S.sel, S.drag, S.lastKey = false, nil, nil, nil
  S.undo, S.redo = {}, {}
  view.fit = true
end

local function askDiscard(fn)
  if not S.modified then
    return fn()
  end
  ui.message("question", tr("file.modifiedTitle"), tr("file.modifiedAsk"),
             { tr("btn.discard"), tr("btn.cancel") }, function(n)
               if n == 1 then
                 fn()
               end
             end)
end

local function openFile(p)
  local isSh3d = p:lower():match("%.sh3d$") ~= nil
  local np, err
  if isSh3d then
    np, err = H.fromSh3d(p)
  else
    np, err = H.load(p)
  end
  if not np then
    return ui.message("error", tr("file.openTitle"), tr("file.cantRead", tostring(err)))
  end
  S.lastDir = dirOf(p)
  setHome(np, not isSh3d and p or nil)
  if isSh3d then
    addRecent(p)                          -- (un .homedit : ajouté par rememberFile)
    S.modified = true
    ui.toast(tr("file.imported", #np.walls, #np.openings, #np.rooms))
  end
end

-- Un choix du menu des plans récents.
function F.openRecent(V, c, n, name, item)
  if item.clear then
    saveRecent({})
    return
  end
  local p = item.path
  if not fileExists(p) then
    ui.confirm(tr("file.openTitle"), tr("recent.missing") .. "\n" .. p, tr("recent.remove"), function()
      saveRecent(recentWithout(p))
    end, "warn")
    return
  end
  askDiscard(function()
    openFile(p)
  end)
end

local function saveTo(p)
  local ok, err = H.save(S.home, p)
  if not ok then
    ui.message("error", tr("file.saveTitle"), tr("file.cantWrite", tostring(err)))
    return false
  end
  S.path, S.modified, S.lastDir = p, false, dirOf(p)
  rememberFile(p)
  ui.toast(tr("file.saved", p:match("[^/\\]+$") or p))
  return true
end

local function saveAs()
  local dlg = ui.control("dlgSave")
  dlg.dir = S.lastDir
  dlg.file = S.path and S.path:match("[^/\\]+$") or ((S.home.name ~= "" and S.home.name or tr("file.defaultName")) .. ".homedit")
  dlg.file = dlg.file:gsub("%.lua$", ".homedit")          -- un ancien plan .lua : enregistré en .homedit
  local p = ui.execute("dlgSave")
  if not p then
    return false
  end
  if not p:lower():match("%.homedit$") then
    p = p .. ".homedit"
  end
  return saveTo(p)
end

local function save()
  if S.path and not S.path:lower():match("%.lua$") then
    return saveTo(S.path)
  end
  return saveAs()                                         -- (un ancien plan .lua : proposé en .homedit)
end

local ACTIONS = {
  new = function() askDiscard(function() setHome(H.new(), nil) end) end,
  open = function()
    askDiscard(function()
      ui.control("dlgOpen").dir = S.lastDir
      local p = ui.execute("dlgOpen")
      if p then
        openFile(p)
      end
    end)
  end,
  import = function()
    askDiscard(function()
      ui.control("dlgImport").dir = S.lastDir
      local p = ui.execute("dlgImport")
      if p then
        openFile(p)
      end
    end)
  end,
  save = function() save() end,
  saveas = function() saveAs() end,
  pdf = exportPdf,
  print = printPlan,
  view3d = function() S.view3d() end,
  undo = doUndo,
  redo = doRedo,
  cut = function() EV.cut() end,
  copy = function() EV.copy() end,
  paste = function() EV.paste() end,
  dup = function() EV.duplicate() end,
  front = function() EV.toFront() end,
  back = function() EV.toBack() end,
  delete = function() F.delete(S.VV) end,
  zoomin = function() zoomAt((cv.x1 + cv.x2) / 2, (cv.y1 + cv.y2) / 2, 1.25) end,
  zoomout = function() zoomAt((cv.x1 + cv.x2) / 2, (cv.y1 + cv.y2) / 2, 1 / 1.25) end,
  fit = function() view.fit = true end,
}

function F.toolbar(V, c, id)
  local f = ACTIONS[id]
  if f then
    f()
  end
end

-- ------------------------------------------------------------
-- Ouverture, fermeture, clavier
-- ------------------------------------------------------------
-- Les réglages gardés (fichier appcfg du programme, section [homedit]) :
-- les cases d'affichage, le dernier dossier et le dernier plan ouvert.
local SETTINGS = { "grid", "snap", "lengths", "extdims", "opdims", "dimlines", "areas", "surfaces", "furniture", "roofwins", "ghost" }
local SPLITS = { "splitLeft", "splitRight" }          -- les séparateurs (déplacement en pixels)

local function loadSettings(V)
  local c = ui.config
  if not c then
    return nil
  end
  for _, k in ipairs(SETTINGS) do
    if c:has("homedit", k) then
      V[k] = c:get("homedit", k, true)
    end
  end
  for _, k in ipairs(SPLITS) do                        -- la largeur des panneaux
    local n = tonumber(c:get("homedit", k, ""))
    if n then
      V[k] = math.floor(n)
    end
  end
  local d = c:get("homedit", "lastDir", "")
  if d ~= "" and dirExists((d:gsub("[/\\]$", ""))) then   -- (sinon : le dossier de l'exe)
    S.lastDir = d
  end
  local f = c:get("homedit", "lastFile", "")
  return f ~= "" and f or nil
end

function ui.onSaveConfig(c)
  for _, k in ipairs(SETTINGS) do c:set("homedit", k, S.VV[k] ~= false) end
  for _, k in ipairs(SPLITS) do c:set("homedit", k, tostring(math.floor(tonumber(S.VV[k]) or 0))) end
  c:set("homedit", "lastDir", S.lastDir ~= "" and S.lastDir or nil)
  if S.path then
    c:set("homedit", "lastFile", S.path)
  end
end

-- ------------------------------------------------------------
-- Langue (combo « Langue et unités »), thème, à propos
-- ------------------------------------------------------------
local function trOr(key, default, ...)             -- (sans fichier de langue : le texte d'origine)
  local s = tr(key, ...)
  if s ~= key then
    return s
  end
  local args = { ... }
  return (default:gsub("{(%d)}", function(i) return tostring(args[tonumber(i)] or "") end))
end

-- Applique la langue en cours : unités, types d'ouvertures, noms d'un
-- nouveau plan, noms des objets, textes du formulaire.
local function applyLanguage(V)
  setUnits(S.lang:section("units"))
  for _, t in ipairs(H.TYPES) do
    t.name0 = t.name0 or t.name
    t.name = trOr("type." .. t.id, t.name0)
  end
  H.NAMES.plan = trOr("file.newPlan", "Nouveau plan")
  H.NAMES.ground = trOr("level.ground", "Rez-de-chaussée")
  O.setLanguage(S.lang)
  if V.form then
    S.lang:translateForm(V.form)
    pcall(ui.setTitle, V.form.title)
  end
  updateRecent()                     -- (les textes du menu, dans la langue)
  ui.redraw()
end

local function setLanguage(V, i, nosave)
  if not S.lang:use(i, nosave) then
    return
  end
  V.langIdx = S.lang:index()
  applyLanguage(V)
end

function F.langChanged(V, c, idx) setLanguage(V, idx) end
function F.themeChanged(V, c, idx) ui.setTheme(idx); V.themeIdx = ui.theme.index end
function F.about(V)
  ui.message("info", trOr("about.title", "À propos de homedit"),
             trOr("about.text", "homedit {1} — plan de maison\n\nNEUTS JL © 2008 - 2027", VERSION))
end

function F.onOpen(V, args, w)
  S.VV = V
  V.tool = V.tool or "select"
  -- la langue (fichiers du dossier langs ; la dernière choisie, sinon l'anglais)
  V.form = (w and w.form) or (type(form) == "table" and form) or nil
  S.lang = I18n.new{ dir = S.APPDIR .. "langs/", default = (args and args.lang) or "en", config = ui.config,
                   known = { "en.lua", "es.lua", "fr.lua" } }
  V.langNames = S.lang:names()
  if #V.langNames == 0 then
    V.langNames = { "Français" }
  end
  setLanguage(V, S.lang:index() or 1, true)
  S.home = H.new()                                    -- (le plan vide, avec les noms de la langue)
  -- les thèmes de lib/skin (le thème choisi est gardé dans [theme] des réglages)
  V.themeNames, V.themeIdx = ui.themeNames(), ui.theme.index
  local last = loadSettings(V)
  pcall(registerExtension)                          -- (.homedit : ouvert par cet exe)
  O.load()
  local start = arg and arg[1]
  if start and not start:match("^%-") and fileExists(start)
     and (start:lower():match("%.homedit$") or start:lower():match("%.lua$") or start:lower():match("%.sh3d$"))
     and not start:match("homedit%.lua$") then
    openFile(start)
  elseif last and fileExists(last) then              -- le dernier plan sur lequel on travaillait
    openFile(last)
  else
    local found
    for _, d in ipairs({ _APP_PATH or false, DIR }) do
      for _, f in ipairs({ "housedemo.homedit" }) do      -- (le plan de démonstration)
        if not found and d and fileExists(d .. f) then
          found = d .. f
        end
      end
    end
    if found then
      openFile(found)
    end
  end
  updateRecent()                                    -- (le menu, même sans plan ouvert)

  -- le délai des cotes passé : une image de plus pour les remontrer
  local update0 = ui.update
  ui.update = function(dt)
    if update0 then
      update0(dt)
    end
    if view.waitDims and ui.clock() - (view.busyAt or -1e9) >= HIDE_DIMS_DELAY then
      view.waitDims = false
      ui.redraw()
    end
  end

  ui.onKey = function(k)
    if k == iup.K_cZ then
      doUndo()
      return true
    end
    if k == iup.K_cY then
      doRedo()
      return true
    end
    if k == iup.K_cS then
      save()
      return true
    end
    if k == iup.K_cO then
      ACTIONS.open()
      return true
    end
    if k == iup.K_cN then
      ACTIONS.new()
      return true
    end
    if k == iup.K_cP then
      printPlan()
      return true
    end
    local f = ui.focus()
    if f ~= nil and f ~= cv.id then     -- (un champ a le clavier)
      return false
    end
    if k == iup.K_DEL then
      F.delete(S.VV)
      return true
    end
    if k == iup.K_cX then
      EV.cut()
      return true
    end
    if k == iup.K_cC then
      EV.copy()
      return true
    end
    if k == iup.K_cV then
      EV.paste()
      return true
    end
    if k == iup.K_cD then
      EV.duplicate()
      return true
    end
    if k == iup.K_ESC then
      if S.joinFrom then
        S.joinFrom = nil
      elseif S.measure then                                         -- (la mesure affichée, puis l'outil)
        S.measure, S.drag = nil, nil
      elseif S.drag then
        S.drag = nil
      elseif S.VV.tool ~= "select" then
        S.VV.tool = "select"
      else
        S.sel = nil
      end
      return true
    end
    if k >= 48 and k <= 57 then                                      -- 1..9, 0 : les outils
      local t = k == 48 and "partition" or TOOLS[k - 48]
      if locked() and CONSTRUCTION[t] then
        ui.toast(tr("edit.locked"))
        return true
      end
      S.VV.tool = t
      S.drag = nil
      return true
    end
    if k == 70 or k == 102 then      -- F
      view.fit = true
      return true
    end
    if (k == 74 or k == 106) and S.sel and S.sel.kind == "wall" then      -- J : joindre le mur choisi à un autre
      local p = S.selAt and S.selAt[3] == S.sel.i and S.selAt
      startJoin(S.sel.i, p and p[1], p and p[2])
      return true
    end
    if k == 77 or k == 109 then      -- M : mesurer
      S.VV.tool, S.drag = "measure", nil
      return true
    end
    if k == 82 or k == 114 then                                       -- R : pivoter l'objet de 90°
      if S.VV.tool == "object" or S.VV.tool == "velux" or S.VV.tool == "faitiere" then
        S.placeAngle = (S.placeAngle + 90) % 360
      else
        furnRotate()
      end
      return true
    end
    if k == iup.K_PGUP then   -- le niveau du dessus
      switchLevel(S.home.current + 1)
      return true
    end
    if k == iup.K_PGDN then   -- celui du dessous
      switchLevel(S.home.current - 1)
      return true
    end
    return false
  end
end

function F.canClose(result, V, w)
  if not S.modified then
    return true
  end
  ui.message("question", tr("file.quitTitle"), tr("file.quitAsk"),
    { tr("btn.save"), tr("btn.dontSave"), tr("btn.cancel") }, function(n)
      if n == 1 then
        if save() then
          ui.closeForm(w)
        end
      elseif n == 2 then
        S.modified = false
        ui.closeForm(w)
      end
    end)
  return false
end

return F
