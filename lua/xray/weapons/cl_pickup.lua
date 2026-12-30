-- OLR-style pickup interaction:
--  * looking at a pickup shows its inventory icon and name near the crosshair;
--  * holding F shows spatial item names (STALKER Letterica 16) above nearby
--    visible pickups; pressing F picks up the focused item (server-validated).
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Pickup = {}
XRAY_WEAPONS.Client.Pickup = Pickup

local PICKUP_CLASSES = XRAY_WEAPONS.PickupClasses or {
    'xray_ammo_545_fmj',
    'xray_ammo_545_ap',
    'xray_vog25',
}
-- OLR constants:
--   PickupModeUpdate_COD (hover icon / F pickup): item within 2 m of the
--   actor and at most 1 m perpendicular to the view ray.
--   actor.ltx pickup_info_radius = 5 m (spatial names while holding F).
local UNITS = XRAY_WEAPONS.UnitsPerMetre or 39.37
local HOVER_RADIUS = 2 * UNITS
local HOVER_MAX_PERP = 1 * UNITS
local INFO_RADIUS = 5 * UNITS
local ICON_SIZE = 64
-- Hover name appears a moment after the pickup icon (OLR-like).
local HOVER_NAME_DELAY = 0.35

local state = {
    focus = nil,
    focusAt = 0,
    fDown = false,
    blocked = false,
}
local chatOpen = false
local iconMaterials = {}

local function isBlocked()
    if chatOpen or gui.IsConsoleVisible() then return true end
    if IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() then return true end
    if XRAY_INVENTORY and XRAY_INVENTORY.Client and XRAY_INVENTORY.Client.UI
        and XRAY_INVENTORY.Client.UI.IsVisible and XRAY_INVENTORY.Client.UI.IsVisible() then
        return true
    end
    return false
end

local function canSee(ply, ent)
    local eye = ply:GetShootPos()
    local center = ent:WorldSpaceCenter()
    local tr = util.TraceLine({
        start = eye,
        endpos = center,
        filter = ply,
        mask = MASK_SOLID,
    })
    return (not tr.Hit) or tr.Entity == ent
end

local function classOf(ent)
    return IsValid(ent) and ent.GetClass and ent:GetClass() or nil
end

local function pickupInfoFor(class)
    local info = XRAY_WEAPONS.PickupInfo and XRAY_WEAPONS.PickupInfo[class]
    if info then return info end
    if XRAY_INVENTORY and XRAY_INVENTORY.PickupInfo then
        return XRAY_INVENTORY.PickupInfo[class]
    end
    return nil
end

local function pickupClasses()
    local out, seen = {}, {}
    for _, class in ipairs(PICKUP_CLASSES) do
        if not seen[class] then seen[class] = true; out[#out + 1] = class end
    end
    if XRAY_INVENTORY and XRAY_INVENTORY.PickupToItem then
        for class in pairs(XRAY_INVENTORY.PickupToItem) do
            if not seen[class] then seen[class] = true; out[#out + 1] = class end
        end
    end
    return out
end

local function iconMaterial(ent)
    local class = classOf(ent)
    if not class then return nil end
    if iconMaterials[class] ~= nil then
        return iconMaterials[class] or nil
    end
    local info = pickupInfoFor(class)
    local path = (info and info.icon) or ent.IconOverride
    if not path or path == '' then
        iconMaterials[class] = false
        return nil
    end
    local mat = Material(path)
    if not mat or mat:IsError() then
        iconMaterials[class] = false
        return nil
    end
    iconMaterials[class] = mat
    return mat
end

local function pickupName(ent)
    if IsValid(ent) and ent.GetPickupName then
        return ent:GetPickupName()
    end
    local info = pickupInfoFor(classOf(ent))
    return info and info.name or 'Item'
end

local function getFocus(ply)
    local eye = ply:GetShootPos()
    local dir = ply:GetAimVector()
    local ppos = ply:GetPos()
    local best, bestPerp
    for _, class in ipairs(pickupClasses()) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if IsValid(ent) and ent.CanPickup and ent:CanPickup(ply) then
                local center = ent:WorldSpaceCenter()
                if (center - ppos):LengthSqr() <= HOVER_RADIUS * HOVER_RADIUS then
                    local delta = center - eye
                    local dist = delta:Length()
                    if dist > 1 then
                        local norm = delta / dist
                        local dot = dir:Dot(norm)
                        if dot > 0 then
                            local perp = math.sqrt(math.max(0, dist * dist - (dist * dot) ^ 2))
                            if perp <= HOVER_MAX_PERP and canSee(ply, ent) then
                                if not bestPerp or perp < bestPerp then
                                    best = ent
                                    bestPerp = perp
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local stalkerFontMat
local function stalkerFontReady()
    if stalkerFontMat ~= nil then return stalkerFontMat and true or false end
    local mat = Material('xray_ui/font_letterica16')
    if not mat or mat:IsError() then
        stalkerFontMat = false
        return false
    end
    stalkerFontMat = mat
    return true
end

local function drawLabel(ent, cx, y, size, align)
    local name = pickupName(ent)
    local ok = stalkerFontReady()
        and XRAY_WEAPONS.DrawStalkerText
        and XRAY_WEAPONS.MeasureStalkerText
        and XRAY_WEAPONS.MeasureStalkerText(name, size) > 0
    if ok then
        XRAY_WEAPONS.DrawStalkerText(name, cx, y, Color(235, 230, 210, 255), size, align)
    else
        draw.SimpleText(name, 'DermaDefault', cx, y, Color(235, 230, 210, 255),
            align == TEXT_ALIGN_CENTER and TEXT_ALIGN_CENTER or TEXT_ALIGN_LEFT,
            TEXT_ALIGN_TOP)
    end
end

local function collectHighlightEntities(ply)
    local out = {}
    if not IsValid(ply) or not ply:Alive() or state.blocked then return out end
    local eye = ply:GetShootPos()
    local dir = ply:GetAimVector()
    local ppos = ply:GetPos()
    for _, class in ipairs(pickupClasses()) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if IsValid(ent) and ent.CanPickup and ent:CanPickup(ply) then
                local center = ent:WorldSpaceCenter()
                local delta = center - eye
                local dist = delta:Length()
                if dist > 1 and (center - ppos):LengthSqr() <= INFO_RADIUS * INFO_RADIUS
                    and dir:Dot(delta / dist) > 0 and canSee(ply, ent) then
                    out[#out + 1] = ent
                end
            end
        end
    end
    return out
end

local function screenPos(vec)
    local a, b = vec:ToScreen()
    if type(a) == 'table' then
        if a.visible == false then return nil end
        return a.x, a.y
    end
    return a, b
end

hook.Add('StartChat', 'XrayWeapons.PickupKeys', function() chatOpen = true end)
hook.Add('FinishChat', 'XrayWeapons.PickupKeys', function() chatOpen = false end)

hook.Add('Think', 'XrayWeapons.Pickup', function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then
        state.focus = nil
        state.focusAt = CurTime()
        state.fDown = false
        state.blocked = true
        return
    end
    state.blocked = isBlocked()
    if state.blocked then
        state.focus = nil
        state.focusAt = CurTime()
        -- Remember the physical key state so closing chat/console while F is
        -- still held does not synthesize a fresh pickup press.
        state.fDown = input.IsKeyDown(KEY_F)
        return
    end

    local prevDown = state.fDown
    local down = input.IsKeyDown(KEY_F)
    state.fDown = down
    local focus = getFocus(ply)
    if focus ~= state.focus then
        state.focus = focus
        state.focusAt = CurTime()
    end

    if down and not prevDown and IsValid(state.focus) and XRAY_WEAPONS.SendCommand then
        XRAY_WEAPONS.SendCommand('pickup', tostring(state.focus:EntIndex()), '')
    end
end)

hook.Add('HUDPaint', 'XrayWeapons.PickupHUD', function()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() or state.blocked then return end
    local cx = ScrW() * 0.5

    -- Icon + name of the pickup under the crosshair.
    local focus = state.focus
    if IsValid(focus) then
        local cy = ScrH() * 0.5
        local mat = iconMaterial(focus)
        local iconY = cy + 54
        if mat then
            surface.SetDrawColor(255, 255, 255, 235)
            surface.SetMaterial(mat)
            surface.DrawTexturedRect(cx - ICON_SIZE * 0.5, iconY, ICON_SIZE, ICON_SIZE)
            surface.SetDrawColor(255, 255, 255, 255)
        end
        if CurTime() - (state.focusAt or 0) >= HOVER_NAME_DELAY then
            local textY = iconY + (mat and (ICON_SIZE + 4) or 8)
            drawLabel(focus, cx, textY, 20, TEXT_ALIGN_CENTER)
        end
    end

    -- While F is held, draw spatial names above all visible pickups in radius.
    if state.fDown then
        for _, ent in ipairs(collectHighlightEntities(ply)) do
            local center = ent:WorldSpaceCenter()
            local sx, sy = screenPos(center + Vector(0, 0, 2))
            if sx and sy and sx >= 0 and sx <= ScrW() and sy >= 0 and sy <= ScrH() then
                drawLabel(ent, sx, sy - 9, 18, TEXT_ALIGN_CENTER)
            end
        end
    end
end)

hook.Add('PostDrawTranslucentRenderables', 'XrayWeapons.PickupHighlight', function(bDrawingDepth, bDrawingSkybox)
    if bDrawingSkybox or not state.fDown or state.blocked then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local list = collectHighlightEntities(ply)
    if #list == 0 then return end
    -- OLR highlights items in reach while F is held; names alone were easy to
    -- miss after the font module moved. Keep a soft halo on the same entities.
    -- Signature is (ents, color, blurX, blurY, passes, additive, ignoreZ);
    -- passing `true` as passes caused halo.lua to error every render frame.
    halo.Add(list, Color(255, 215, 130, 190), 2, 2, 2, true, false)
end)
