-- ============================================================
-- SH3D2LUA - convertit un fichier Sweet Home 3D en plan Lua simplifié
--   LuaToExe -r sh3d2lua.lua maison.sh3d [maison.homedit]
-- (murs, portes, fenêtres, porte d'entrée, porte de garage,
-- porte-fenêtre, et le nom des pièces ; les surfaces sont calculées
-- d'après les murs)
-- ============================================================
local HERE = (arg and arg[0] or ""):match("^(.*[/\\])") or ""
package.path = HERE .. "?.lua;" .. package.path
local H = require("homedit_file")

local src = arg[1]
if not src then
  print("Usage : LuaToExe -r sh3d2lua.lua maison.sh3d [maison.homedit]")
  os.exit(1)
end
local dst = arg[2] or src:gsub("%.sh3d$", "") .. ".homedit"
local home, err = H.fromSh3d(src)
if not home then
  print("Erreur : " .. tostring(err))
  os.exit(1)
end
local ok, err2 = H.save(home, dst)
if not ok then
  print("Erreur d'écriture : " .. tostring(err2))
  os.exit(1)
end
local n = {}
for _, o in ipairs(home.openings) do n[o.type] = (n[o.type] or 0) + 1 end
print(string.format("%s -> %s : %d murs", src, dst, #home.walls))
for _, t in ipairs(H.TYPES) do
  if n[t.id] then
    print(string.format("  %-16s %d", t.name, n[t.id]))
  end
end
local Z = H.zones(home)
local areas, named = H.roomAreas(home, Z)
print("Pièces (zones fermées par les murs) :")
for i, rm in ipairs(home.rooms) do
  print(string.format("  %-24s %s", rm.name, areas[i] and H.m2(areas[i]) or "(étiquette)"))
end
for id = 1, Z.count do
  if not named[id] and Z.area[id] >= H.MIN_AREA then
    print(string.format("  %-24s %s", "(sans nom)", H.m2(Z.area[id])))
  end
end
print("  Total : " .. H.m2(Z.total))
print("  Habitable : " .. H.m2(H.habitableArea(home, Z)))
