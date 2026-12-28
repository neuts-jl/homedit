-- ============================================================
-- HOMEDIT_3D - la vue 3D : IUP ne fait pas de GL, la 3D est donc une page
-- WebGL (homedit3d.html, embarquée dans l'exe par --#include dans
-- homedit.lua ; un fichier à côté de l'exe passe avant) ouverte dans le
-- navigateur.
--   require("homedit_3d")(S)   -> S.view3d
-- Le plan en cours et la bibliothèque d'objets sont copiés dans une page
-- temporaire : les lignes « const DEMO = » et « const LIBSRC = » du modèle.
-- ============================================================
local H = require("homedit_file")

return function(S)
  local ui, tr = S.ui, S.tr

  local function readFile(p)
    local f = io.open(p, "rb")
    if not f then
      return nil
    end
    local s = f:read("a")
    f:close()
    return s
  end

  -- Une chaîne JavaScript ("<" échappé : pas de </script> dans la page).
  local function js(s)
    return '"' .. s:gsub('[%c"\\<]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
  end

  -- Les fichiers *.homeditobj du dossier objects : { "nom":"texte", ... }
  local function library()
    local lfs = require("lfs")
    local dir, t = S.APPDIR .. "objects/", {}
    if lfs.attributes(S.APPDIR .. "objects", "mode") == "directory" then
      for f in lfs.dir(S.APPDIR .. "objects") do
        local base = f:match("^(.*)%.[hH][oO][mM][eE][dD][iI][tT][oO][bB][jJ]$")
        local src = base and readFile(dir .. f)
        if src then
          t[#t + 1] = js(base) .. ":" .. js(src)
        end
      end
    end
    return "{" .. table.concat(t, ",") .. "}"
  end

  -- Remplace la ligne du modèle qui commence par start.
  local function setLine(page, start, value)
    local a = page:find("\n" .. start, 1, true)
    if not a then
      return nil
    end
    local b = page:find("\n", a + 1, true) or (#page + 1)
    return page:sub(1, a) .. start .. value .. ";" .. page:sub(b)
  end

  function S.view3d()
    local title = "3D"
    -- le modèle : à côté de l'exe, sinon celui embarqué (_DATA_PATH)
    local page = readFile(S.APPDIR .. "homedit3d.html")
                 or (_DATA_PATH and readFile(_DATA_PATH .. "homedit3d.html"))
    page = page and setLine(page, "const DEMO = ", js(H.text(S.home, { noBackground = true })))
    page = page and setLine(page, "const LIBSRC = ", library())
    if not page then
      ui.message("error", title, tr("view3d.noPage", S.APPDIR .. "homedit3d.html"))
      return
    end
    -- La page va dans le dossier temporaire où l'exe extrait ses fichiers
    -- (_DATA_PATH, un par instance) : deux homedit ne s'écrasent pas. Sans
    -- lui (script lancé), dans TEMP, sous un nom propre à cette instance.
    local tmp
    if _DATA_PATH then
      tmp = (_DATA_PATH:gsub("[/\\]$", "") .. "\\homedit_3d.html"):gsub("/", "\\")
    else
      S.tmp3d = S.tmp3d or (os.getenv("TEMP") or os.getenv("TMP") or S.DIR):gsub("[/\\]$", "")
                           .. "\\homedit_3d_" .. os.time() .. "_" .. math.random(100000) .. ".html"
      tmp = S.tmp3d
    end
    local f, err = io.open(tmp, "wb")
    if not f then
      ui.message("error", title, tr("file.cantWrite", tostring(err)))
      return
    end
    f:write(page)
    f:close()
    S.shellOpen(tmp)
  end
end
