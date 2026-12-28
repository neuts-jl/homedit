-- ============================================================
-- HOMEDIT_PDF - l'export PDF et l'impression du plan de homedit.
--   require("homedit_pdf")(S)   -> S.planPdf, S.exportPdf, S.printPlan
-- S : la table que homedit et ses modules partagent (état et fonctions).
-- ============================================================
local H = require("homedit_file")

return function(S)
  local ui, tr, U = S.ui, S.tr, S.U
  local PAPERS, FOOT, DIM = S.PAPERS, S.FOOT, S.DIM
  local bounds, zones, lenText = S.bounds, S.zones, S.lenText

  -- ------------------------------------------------------------
  -- PDF (A4 paysage, à une échelle normalisée) et impression
  -- Le plan est dessiné par les mêmes fonctions qu'à l'écran (S.renderTo).
  -- ------------------------------------------------------------
  local PT_CM = 2.54 / 72          -- 1 point = 0,0353 cm sur le papier
  -- (les échelles : U.scales, celles de la langue ; N, ou { N, "texte" })

  -- Le texte s coupé pour tenir dans la largeur w (points).
  local function fitPdf(d, s, font, w)
    if d.textW(s, font) <= w then
      return s
    end
    local n = utf8.len(s) or #s
    while n > 0 do
      n = n - 1
      local t = s:sub(1, (utf8.offset(s, n + 1) or #s + 1) - 1) .. "…"
      if d.textW(t, font) <= w then
        return t
      end
    end
    return ""
  end

  -- Le plan dans un PDF d'une page -> le document (pdfdoc), l'échelle (N de 1/N).
  local function planPdf()
    local VV, home, path = S.VV, S.home, S.path
    local PDF = require("lib.pdfdoc")
    local W, Hp = PAPERS[U.paper][1], PAPERS[U.paper][2]   -- le papier de la langue, en paysage
    local M = 28                                       -- marges de 1 cm
    local cartH = 62                                   -- le cartouche, en bas
    local d = PDF.new(W, Hp)
    local ax1, ay1, ax2, ay2 = M + 6, M + 6, W - M - 6, Hp - M - cartH - 6   -- la place du plan
    -- l'échelle : la plus grande des échelles normalisées où le plan tient
    local a, b, c, e = bounds()
    -- autour : une petite marge (cm, bounds compte déjà les épaisseurs et les
    -- débattements), et les cotes extérieures (points)
    local pad, P = 15, 0
    if VV.extdims ~= false then
      P = VV.opdims and 78 or 56
    end
    a, b, c, e = a - pad, b - pad, c + pad, e + pad
    local fitZ = math.min((ax2 - ax1 - 2 * P) / math.max(1, c - a), (ay2 - ay1 - 2 * P) / math.max(1, e - b))
    local N = 1 / (fitZ * PT_CM)
    local scale, scaleLabel
    for _, s in ipairs(U.scales) do
      local n = type(s) == "table" and tonumber(s[1]) or tonumber(s)
      if n and n >= N then
        scale, scaleLabel = n, type(s) == "table" and s[2] or nil
        break
      end
    end
    scale = scale or math.ceil(N)
    scaleLabel = scaleLabel or ("1/" .. scale)
    local z = 1 / (scale * PT_CM)                      -- points par cm du plan

    S.renderTo(d, ax1, ay1, ax2, ay2, z, (a + c) / 2, (b + e) / 2)   -- (le plan centré)

    -- le cadre et le cartouche
    local INK = { 40, 44, 54 }
    local cy1, cy2 = Hp - M - cartH, Hp - M
    d.rect(M, M, W - M, cy2, INK, "STROKE")
    d.line(M, cy1, W - M, cy1, INK, 1.5)
    local c1, c2 = M + 330, M + 560
    d.line(c1, cy1, c1, cy2, INK, 1)
    d.line(c2, cy1, c2, cy2, INK, 1)
    local x = M + 10
    d.text(fitPdf(d, home.name ~= "" and home.name or tr("pdf.plan"), "Helvetica, Bold 15", c1 - x - 10), x, cy1 + 17, INK, "Helvetica, Bold 15")
    d.text(fitPdf(d, tr("pdf.subtitle", home.levels[home.current].name), "Helvetica, 9", c1 - x - 10),
           x, cy1 + 36, DIM, "Helvetica, 9")
    local info = {}                                    -- propriétaire, adresse, cadastre (sinon : le fichier)
    if home.owner then
      info[#info + 1] = home.owner
    end
    if home.address then
      info[#info + 1] = home.address
    end
    if home.cadastre then
      info[#info + 1] = tr("pdf.cadastre", home.cadastre)
    end
    local line3 = #info > 0 and table.concat(info, " — ") or (path and path:match("[^/\\]+$") or tr("status.unsaved"))
    d.text(fitPdf(d, line3, "Helvetica, Italic 8", c1 - x - 10), x, cy1 + 50, DIM, "Helvetica, Italic 8")
    -- échelle, date, barre d'échelle
    x = c1 + 10
    d.text(tr("pdf.scale", scaleLabel), x, cy1 + 14, INK, "Helvetica, Bold 11")
    d.text(tr("pdf.paper", U.paper, os.date(U.date)), x, cy1 + 29, DIM, "Helvetica, 8")
    local unitCm = U.bar == "ft" and FOOT or 100       -- la barre d'échelle : en mètres ou en pieds
    local mlen = 1
    for _, v in ipairs({ 1, 2, 5, 10, 20, 50, 100 }) do
      if v * unitCm * z <= 150 then
        mlen = v
      end
    end
    local nseg = mlen <= 5 and mlen or 5
    local segW = mlen * unitCm * z / nseg
    local by1, by2 = cy1 + 42, cy1 + 48
    for k = 0, nseg - 1 do
      d.rect(x + k * segW, by1, x + (k + 1) * segW, by2, k % 2 == 0 and INK or { 255, 255, 255 })
    end
    d.rect(x, by1, x + nseg * segW, by2, INK, "STROKE")
    d.text("0", x, by2 + 7, DIM, "Helvetica, 7", "c")
    d.text(mlen .. " " .. U.bar, x + nseg * segW, by2 + 7, DIM, "Helvetica, 7", "c")
    -- surfaces
    local zz = zones()
    local areas, named = H.roomAreas(home, zz)
    local count = 0
    for i in ipairs(home.rooms) do
      if areas[i] then
        count = count + 1
      end
    end
    for id = 1, zz.count do
      if not named[id] and zz.area[id] >= H.MIN_AREA then
        count = count + 1
      end
    end
    x = c2 + 10
    local wcol = W - M - x - 10
    -- en haut : toute la maison (tous les niveaux) et son nombre de pièces
    H.syncLevel(home)
    local hab, tot, rooms = 0, 0, 0
    for _, L in ipairs(home.levels) do
      local s = S.levelStats(L)
      hab, tot, rooms = hab + s.hab, tot + s.total, rooms + s.count
    end
    d.text(fitPdf(d, tr("pdf.house", H.m2(hab), H.m2(tot)), "Helvetica, Bold 10", wcol), x, cy1 + 14, INK, "Helvetica, Bold 10")
    d.text(fitPdf(d, tr("pdf.houseRooms", #home.levels, rooms), "Helvetica, 9", wcol), x, cy1 + 30, INK, "Helvetica, 9")
    -- en dessous : le niveau imprimé (habitable, au sol)
    d.text(fitPdf(d, tr("pdf.level", home.levels[home.current].name, H.m2(H.habitableArea(home, zz)), H.m2(zz.total or 0), count),
                  "Helvetica, 8", wcol), x, cy1 + 45, DIM, "Helvetica, 8")
    return d, scaleLabel
  end

  -- Ouvre un fichier avec son programme (verb "print" : l'imprime, sinon
  -- l'ouvre si le programme ne sait pas imprimer).
  local function shellOpen(p, verb)
    local run = "Invoke-Item -LiteralPath $p"
    if verb == "print" then
      run = "try { Start-Process -FilePath $p -Verb Print -ErrorAction Stop } catch { Invoke-Item -LiteralPath $p }"
    end
    os.execute('start "" /min powershell -NoProfile -WindowStyle Hidden -Command "$p = ' .. H.psString(p) ..
               '; ' .. run .. '"')
  end

  local function makePdf(p)
    local home = S.home
    local ok, d, scale = pcall(planPdf)
    if not ok then
      ui.message("error", "PDF", tr("pdf.cantDraw", tostring(d)))
      return nil
    end
    local okS, err = d.save(p, home.name)
    if not okS then
      ui.message("error", "PDF", tr("file.cantWrite", tostring(err)))
      return nil
    end
    return scale
  end

  local function exportPdf()
    local home, path, lastDir = S.home, S.path, S.lastDir
    local dlg = ui.control("dlgPdf")
    dlg.dir = lastDir
    local lvl = #home.levels > 1 and (" - " .. home.levels[home.current].name) or ""
    dlg.file = (((path and path:match("([^/\\]+)%.%w+$")) or (home.name ~= "" and home.name) or tr("pdf.defaultName")) .. lvl)
               :gsub('[\\/:*?"<>|]', "_") .. ".pdf"
    local p = ui.execute("dlgPdf")
    if not p then
      return
    end
    if not p:lower():match("%.pdf$") then
      p = p .. ".pdf"
    end
    local scale = makePdf(p)
    if not scale then
      return
    end
    ui.message("question", tr("pdf.exportTitle"), tr("pdf.saved", scale, p:match("[^/\\]+$") or p),
               { tr("btn.open"), tr("btn.close") },
               function(n)
                 if n == 1 then
                   shellOpen(p)
                 end
               end)
  end

  local function printPlan()
    local tmp = (os.getenv("TEMP") or os.getenv("TMP") or S.DIR):gsub("[/\\]$", "") .. "\\homedit_impression.pdf"
    local scale = makePdf(tmp)
    if not scale then
      return
    end
    shellOpen(tmp, "print")
    ui.toast(tr("pdf.printing", scale))
  end

  S.planPdf, S.exportPdf, S.printPlan, S.shellOpen = planPdf, exportPdf, printPlan, shellOpen
end
