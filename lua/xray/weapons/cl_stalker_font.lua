-- STALKER Letterica 16 bitmap font renderer for HUD text.
-- Atlas texture and glyph rectangles come from tools/build_stalker_font.py.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

-- The glyph atlas is loaded from cl_stalker_font_data.lua, whose filename
-- sorts after this file. Capture the table lazily instead of at load time.
local fontMaterial

local function fontData()
    return XRAY_WEAPONS.StalkerFont
end

local function symbolFor(cp)
    if cp >= 32 and cp <= 126 then return cp end
    -- Cyrillic А-Я and а-я map to Windows-1251 (same single-byte numbering as
    -- the STALKER .ini glyph table).
    if cp >= 0x410 and cp <= 0x44F then return 192 + (cp - 0x410) end
    if cp == 0x401 then return 168 end -- Ё
    if cp == 0x451 then return 184 end -- ё
    return nil
end

local function getMaterial()
    if fontMaterial then return fontMaterial end
    local data = fontData()
    if not data or not data.texture then return nil end
    fontMaterial = Material(data.texture)
    if fontMaterial and fontMaterial:IsError() then
        fontMaterial = nil
    end
    return fontMaterial
end

local function measure(text, scale)
    local data = fontData()
    if not data or not text then return 0 end
    local width = 0
    for _, cp in utf8.codes(text) do
        local sym = symbolFor(cp)
        local glyph = sym and data.glyphs and data.glyphs[sym]
        if glyph then
            width = width + (glyph[3] - glyph[1]) * scale + scale * 0.5
        elseif cp == 32 then
            width = width + data.cellHeight * 0.5 * scale
        end
    end
    return width
end

function XRAY_WEAPONS.MeasureStalkerText(text, size)
    local data = fontData()
    if not data then return 0 end
    local scale = (size or 18) / data.cellHeight
    return measure(text, scale)
end

-- Draw UTF-8 text with the STALKER Letterica 16 bitmap atlas.
-- size = target glyph height in pixels; align uses TEXT_ALIGN_* constants.
function XRAY_WEAPONS.DrawStalkerText(text, x, y, color, size, align)
    local data = fontData()
    if not data or not text or text == '' then return end
    local mat = getMaterial()
    if not mat then return end
    local scale = (size or 18) / data.cellHeight
    local total = measure(text, scale)
    local pen = x
    if align == TEXT_ALIGN_CENTER then
        pen = x - total * 0.5
    elseif align == TEXT_ALIGN_RIGHT then
        pen = x - total
    end

    surface.SetMaterial(mat)
    local col = color or Color(221, 221, 221, 255)
    surface.SetDrawColor(col.r, col.g, col.b, col.a)
    local fw, fh = data.width, data.height
    for _, cp in utf8.codes(text) do
        local sym = symbolFor(cp)
        local glyph = sym and data.glyphs and data.glyphs[sym]
        if glyph then
            local w = (glyph[3] - glyph[1]) * scale
            local h = (glyph[4] - glyph[2]) * scale
            if w > 0 and h > 0 then
                surface.DrawTexturedRectUV(pen, y, w, h,
                    glyph[1] / fw, glyph[2] / fh, glyph[3] / fw, glyph[4] / fh)
            end
            pen = pen + w + scale * 0.5
        elseif cp == 32 then
            pen = pen + data.cellHeight * 0.5 * scale
        end
    end
    surface.SetDrawColor(255, 255, 255, 255)
end
