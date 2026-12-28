-- ============================================================
-- HOMEDIT_UNITS - langues et unités, couleurs : textes, cotes, surfaces.
--   require("homedit_units")(S)
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
return function(S)
  local H = S.H
  local U = S.U

  -- L'épaisseur des nouveaux murs et des nouvelles cloisons (réglable à
  -- côté des outils, gardée dans le plan).
  local function thickOf(tool)
    if tool == "partition" then
      return S.home.partitionThickness or U.partition
    end
    return S.home.wallThickness or U.wall
  end

  local TOOLS = { "select", "wall", "door", "window", "entrance", "garage", "frenchdoor", "passage", "room",
                  "partition", "velux", "faitiere" }            -- (touches 1..9, puis 0 : cloison)
  -- (les textes de la barre d'état : tr("tool." .. outil), langs/*.lua)

  -- Couleurs du dessin (un papier clair, quel que soit le thème)
  local PAPER = { 252, 252, 249 }
  local GRID1 = { 236, 238, 242 }
  local GRID2 = { 218, 222, 230 }
  local WALL = { 0, 0, 0 }                           -- les murs porteurs (noir)
  local PARTITION = { 112, 118, 132 }              -- les cloisons, plus claires que les murs
  local function wallColor(w)
    if w.partition then
      return PARTITION
    end
    return WALL
  end
  local OCOL = { door = { 150, 95, 45 }, window = { 40, 120, 215 }, entrance = { 205, 60, 40 },
                 garage = { 105, 110, 122 }, frenchdoor = { 20, 150, 140 }, passage = { 140, 120, 100 } }
  local ROOMCOL = { { 255, 236, 204 }, { 214, 234, 255 }, { 222, 244, 214 }, { 248, 224, 236 },
                    { 234, 228, 255 }, { 255, 246, 206 }, { 212, 242, 238 }, { 242, 232, 220 } }
  local TEXT, DIM = { 40, 44, 54 }, { 110, 116, 130 }

  local function R(v) return math.floor(v + 0.5) end
  local function tr(s, ...)
    if S.lang then
      return S.lang:translate(s, ...)
    end
    return s
  end

  local INCH, FOOT = 2.54, 30.48
  local PAPERS = { A4 = { 842, 595 }, A3 = { 1191, 842 }, Letter = { 792, 612 }, Legal = { 1008, 612 } }
  -- (U : les unités de la langue en cours, déclaré en tête)
  local function setUnits(u)
    u = type(u) == "table" and u or {}
    local imp = u.length == "in"
    U.k = imp and INCH or 1                          -- cm par unité des champs
    U.unit = imp and "in" or "cm"
    U.dims = u.dims or (imp and "ftin" or "m")
    U.area = u.area or (imp and "ft2" or "m2")
    U.areaDec = tonumber(u.areaDecimals) or (imp and 0 or 2)
    U.dec = u.decimal or (imp and "." or ",")
    U.snap = (tonumber(u.snap) or (imp and 1 or 5)) * U.k
    U.grid = (tonumber(u.grid) or (imp and 12 or 50)) * U.k
    U.paper = PAPERS[u.paper] and u.paper or "A4"
    U.date = u.date or "%d/%m/%Y"
    U.bar = u.scaleBar == "ft" and "ft" or "m"
    U.scales = type(u.scales) == "table" and u.scales or
               { 10, 20, 25, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 750, 1000, 2000, 5000 }
    local function cm(v, d) return R((tonumber(v) or d / U.k) * U.k) end
    U.wall, U.partition = cm(u.wall, 20), cm(u.partition, 7)
    U.height, U.basement, U.cellar = cm(u.height, 250), cm(u.basement, 250), cm(u.cellar, 220)
    U.minHeight = cm(u.minHeight, 180)     -- sous le toit : la surface habitable commence à cette hauteur
    -- les ouvertures nouvelles (les valeurs de homedit_file si la langue n'en dit rien)
    U.H0 = U.H0 or {}
    for _, t in ipairs(H.TYPES) do
      local o0 = U.H0[t.id] or { width = t.width, height = t.height, elevation = t.elevation }
      U.H0[t.id] = o0
      local o = type(u.openings) == "table" and u.openings[t.id] or {}
      t.width = o.width and cm(o.width) or o0.width
      t.height = o.height and cm(o.height) or o0.height
      t.elevation = o.elevation and cm(o.elevation) or o0.elevation
    end
    H.HEIGHT = U.height
  end
  setUnits(nil)

  -- un nombre avec le séparateur décimal du pays
  local function num(v, d)
    local s = string.format("%." .. d .. "f", v)
    if U.dec ~= "." then
      s = s:gsub("%.", U.dec)
    end
    return s
  end
  -- pieds et pouces : 11'-9"
  local function ftin(cm)
    local n = R(math.abs(cm) / INCH)
    local s = cm < 0 and "-" or ""
    if n < 12 then
      return s .. n .. '"'
    end
    return s .. (n // 12) .. "'-" .. (n % 12) .. '"'
  end
  -- une cote du plan, sans unité en métrique : "3,59" ; 11'-9"
  local function m(v)
    if U.dims == "ftin" then
      return ftin(v)
    elseif U.dims == "cm" then
      return tostring(R(v))
    end
    return num(v / 100, 2)
  end
  -- une longueur avec son unité (textes) : "3,59 m" ; 11'-9"
  local function lenText(v)
    if U.dims == "ftin" then
      return ftin(v)
    elseif U.dims == "cm" then
      return R(v) .. " cm"
    end
    return num(v / 100, 2) .. " m"
  end
  -- les champs (spins) : cm -> unité ; unité -> cm (le cm d'avant gardé
  -- s'il donne la même valeur : pas de dérive en pouces)
  local function fld(cm) return R(cm / U.k) end
  local function unfld(v, cm)
    v = tonumber(v)
    if not v then
      return cm
    end
    if cm and R(cm / U.k) == v then
      return cm
    end
    return R(v * U.k)
  end
  local function fieldText(cm) return fld(cm) .. " " .. U.unit end
  local function sizeText(w, d) return fld(w) .. " × " .. fld(d) .. " " .. U.unit end
  -- une surface : "12,35 m²" ; "133 ft²" (homedit_file s'en sert aussi)
  function H.m2(cm2)
    if U.area == "ft2" then
      return num(cm2 / (FOOT * FOOT), U.areaDec) .. " ft²"
    end
    return num(cm2 / 10000, U.areaDec) .. " m²"
  end

  S.thickOf = thickOf
  S.TOOLS = TOOLS
  S.PAPER = PAPER
  S.GRID1 = GRID1
  S.GRID2 = GRID2
  S.WALL = WALL
  S.wallColor = wallColor
  S.OCOL = OCOL
  S.ROOMCOL = ROOMCOL
  S.TEXT = TEXT
  S.DIM = DIM
  S.R = R
  S.tr = tr
  S.FOOT = FOOT
  S.PAPERS = PAPERS
  S.setUnits = setUnits
  S.m = m
  S.lenText = lenText
  S.fld = fld
  S.unfld = unfld
  S.fieldText = fieldText
  S.sizeText = sizeText
end
