-- ============================================================
-- HOMEDIT_BGROT - tourner l'image de fond.
--   require("homedit_bgrot")(S)   -> S.rotateImage(fichier, degrés) : une image IUP
-- IUP ne tourne pas une image : ses pixels sont recopiés. IM passe le
-- fichier en BMP (des octets, rapides à lire dans une chaîne) ; le
-- résultat, un BMP aussi, est relu par IUP. Les coins : le papier.
-- ============================================================
return function(S)
  local ui = S.ui
  local PAPER = S.PAPER
  local MAXPIX = 3e6                       -- (une très grande image est réduite)

  local function tmpBmp()
    local dir = os.getenv("TEMP") or os.getenv("TMP") or "."
    return string.format("%s/homedit_bg_%d_%d.bmp", dir, os.time(), math.random(1000000))
  end

  -- Le fichier en BMP 24 ou 32 bits non compressé, dans une chaîne.
  local function bmpData(file)
    local im = assert(ui.imLib(), "IM")
    local img, err = im.FileImageLoadBitmap(file)
    if not img then
      error("IM " .. tostring(err), 0)
    end
    if img:ColorSpace() ~= im.RGB or img:DataType() ~= im.BYTE then
      local rgb = im.ImageCreate(math.tointeger(img:Width()), math.tointeger(img:Height()), im.RGB, im.BYTE)
      im.ConvertColorSpace(img, rgb)
      img = rgb
    end
    local tmp = tmpBmp()
    im.FileImageSave(tmp, "BMP", img)
    local f = assert(io.open(tmp, "rb"))
    local s = f:read("a")
    f:close()
    os.remove(tmp)
    return s
  end

  -- angle : dans le sens des aiguilles d'une montre.
  function S.rotateImage(file, angle)
    local s = bmpData(file)
    local off = string.unpack("<I4", s, 11)
    local w, h = string.unpack("<i4i4", s, 19)
    local bits = string.unpack("<I2", s, 29)
    assert((bits == 24 or bits == 32) and h > 0, "BMP " .. bits)
    local bpp = bits // 8
    local stride = (w * bpp + 3) // 4 * 4
    local a = math.rad(angle)
    local ca, sa = math.cos(a), math.sin(a)
    local bw, bh = w * math.abs(ca) + h * math.abs(sa), w * math.abs(sa) + h * math.abs(ca)
    local k = math.max(1, math.sqrt(bw * bh / MAXPIX))        -- pixels lus par pixel écrit
    local W, HH = math.max(1, math.floor(bw / k + 0.5)), math.max(1, math.floor(bh / k + 0.5))
    local cx, cy, kc, ks = w / 2, h / 2, k * ca, k * sa
    local sub, byte, concat, floor = string.sub, string.byte, table.concat, math.floor
    local paper = string.char(PAPER[3], PAPER[2], PAPER[1])   -- (BMP : bleu, vert, rouge)
    local pad = string.rep("\0", (4 - W * 3 % 4) % 4)
    local rows, r = {}, {}
    for y = HH - 1, 0, -1 do                                   -- (BMP : la dernière ligne d'abord)
      local dy, dx0 = y + 0.5 - HH / 2, 0.5 - W / 2
      local px, py = dx0 * kc + dy * ks + cx, dy * kc - dx0 * ks + cy
      for x = 1, W do
        local ix, iy = floor(px), floor(py)
        local c = paper
        if ix >= 0 and iy >= 0 and ix < w and iy < h then
          local p = off + (h - 1 - iy) * stride + ix * bpp + 1
          if bpp == 3 or byte(s, p + 3) >= 128 then            -- (transparent : le papier)
            c = sub(s, p, p + 2)
          end
        end
        r[x] = c
        px, py = px + kc, py - ks
      end
      rows[#rows + 1] = concat(r) .. pad
    end
    local data = concat(rows)
    local tmp = tmpBmp()
    local f = assert(io.open(tmp, "wb"))
    f:write("BM", string.pack("<I4I4I4I4i4i4I2I2I4I4i4i4I4I4", 54 + #data, 0, 54, 40, W, HH, 1, 24, 0, #data, 2835, 2835, 0, 0), data)
    f:close()
    local img, err = ui.loadImage(tmp)
    os.remove(tmp)
    return assert(img, err)
  end
end
