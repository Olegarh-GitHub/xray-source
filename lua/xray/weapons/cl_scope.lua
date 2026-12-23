-- Zoom / scope: CWeapon::UpdateHudAdditonal + CEffectorZoomInertion.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Scope = {}
XRAY_WEAPONS.Client.Scope = Scope
local scopeMaterial

local DEFAULT_ZOOM_TIME = 0.2 -- X-Ray ROTATION_TIME
local DEFAULT_BASE_FOV = 65
local DEFAULT_IRON_FOV = 60
local FOV_EPSILON = 0.01

local function settings()
    return XRAY_WEAPONS.Client.Settings
end

local function cfgValue(weapon, id, fallback)
    local S = settings()
    if S then return S.Value(id, fallback) end
    return fallback
end

function Scope.DebugLog(weapon, msg)
    local cv = GetConVar('xray_wpn_fov_debug')
    if cv and cv:GetBool() then
        local owner = weapon:GetOwner()
        print(string.format('[xray_weapons][fov] %s state=%s fov=%.2f',
            msg, tostring(weapon.XrayDebugState or '?'),
            IsValid(owner) and owner.GetFOV and owner:GetFOV() or -1))
    end
end

-- restoreFov = true only when the weapon stops being active (Holster/OnRemove):
-- then the player's FOV from before this weapon applied baseFov is restored.
-- On Deploy restoreFov is false, otherwise the FOV would jump to the engine
-- default for one frame before Think re-applies baseFov.
function Scope.Reset(weapon, owner, restoreFov)
    weapon.XrayAimFactor = 0
    weapon.XrayScopeActive = false
    weapon.XrayCurrentZoomFov = nil
    weapon.XrayLastAppliedFOV = nil
    if IsValid(owner) and owner:IsPlayer() then
        local vm = owner:GetViewModel()
        if IsValid(vm) and weapon.XrayVMHidden then vm:SetNoDraw(false) end
    end
    weapon.XrayVMHidden = nil
    if restoreFov and IsValid(owner) and owner:IsPlayer() then
        local prev = weapon.XrayPrevFOV
        weapon.XrayPrevFOV = nil
        if prev then
            owner:SetFOV(prev, 0)
            Scope.DebugLog(weapon, 'restore prev FOV ' .. tostring(prev))
        end
    end
end

function Scope.GetFOV(weapon)
    local cfg = weapon.Config or {}
    -- OLR CWeaponMagazinedWGrenade::CurrentZoomFactor uses the iron-sight
    -- zoom in grenade mode even when an optical scope is attached.
    if weapon.IsGrenadeMode and weapon:IsGrenadeMode() then
        return cfgValue(weapon, 'grenadeFov', cfg.grenadeFov or cfg.ironFov or DEFAULT_IRON_FOV)
    end
    if XRAY_WEAPONS.HasAttachment(weapon:GetXrayAttach(), 'scope') then
        return cfgValue(weapon, 'scopeZoomFactor', cfg.scopeZoomFactor or 50)
    end
    return cfgValue(weapon, 'ironFov', cfg.ironFov or DEFAULT_IRON_FOV)
end

function Scope.Update(weapon, owner, dt)
    local cfg = weapon.Config or {}
    local time = cfgValue(weapon, 'zoomRotateTime', cfg.zoomRotateTime or DEFAULT_ZOOM_TIME)
    local want = weapon.XrayWantAim and 1 or 0
    local cur = weapon.XrayAimFactor or 0
    local rate = 1 / math.max(0.01, time)
    cur = XRAY_WEAPONS.Approach(cur, want, rate, dt)
    weapon.XrayAimFactor = cur
    -- OLR UseScopeTexture: the optical reticle is not used in grenade mode.
    local scoped = XRAY_WEAPONS.HasAttachment(weapon:GetXrayAttach(), 'scope')
        and not (weapon.IsGrenadeMode and weapon:IsGrenadeMode())
    weapon.XrayScopeActive = scoped and cur > 0.01 or false

    if IsValid(owner) and owner:IsPlayer() then
        -- WEAPON:PreDrawViewModel is unreliable in some gamemode/addon stacks
        -- (it relies on GM:PreDrawViewModel), so suppress the viewmodel entity
        -- directly with EF_NODRAW while the optical overlay is active.
        local vm = owner:GetViewModel()
        if IsValid(vm) then
            if weapon.XrayScopeActive then
                if weapon.XrayVMHidden ~= true then
                    weapon.XrayVMHidden = true
                    vm:SetNoDraw(true)
                end
            elseif weapon.XrayVMHidden then
                weapon.XrayVMHidden = nil
                vm:SetNoDraw(false)
            end
        end
        local baseFov = cfgValue(weapon, 'baseFov', cfg.baseFov or DEFAULT_BASE_FOV)
        local zoomFovTarget = Scope.GetFOV(weapon)
        -- Smoothly move the zoom FOV itself so toggling the scope while aiming
        -- does not snap from ironFov to scopeZoomFactor in one frame.
        local curZoom = weapon.XrayCurrentZoomFov or zoomFovTarget
        if curZoom ~= zoomFovTarget then
            curZoom = XRAY_WEAPONS.Approach(curZoom, zoomFovTarget, baseFov / math.max(0.05, time), dt)
        end
        weapon.XrayCurrentZoomFov = curZoom

        local target = XRAY_WEAPONS.Lerp(baseFov, curZoom, cur)
        if weapon.XrayPrevFOV == nil then
            -- Remember the player's own FOV to restore on Holster/OnRemove.
            weapon.XrayPrevFOV = owner:GetFOV()
        end
        if weapon.XrayLastAppliedFOV ~= target then
            Scope.DebugLog(weapon, string.format('apply %.2f -> %.2f', weapon.XrayLastAppliedFOV or -1, target))
            weapon.XrayLastAppliedFOV = target
            owner:SetFOV(target, 0)
        elseif math.abs(owner:GetFOV() - target) > FOV_EPSILON then
            -- Another addon or the engine changed the FOV underneath us; keep
            -- our target authoritative while this weapon is deployed.
            Scope.DebugLog(weapon, string.format('re-apply %.2f (owner had %.2f)', target, owner:GetFOV()))
            owner:SetFOV(target, 0)
        end
    end
    return cur
end

-- Returns camera-space offset (right, up, forward; Source units) and rotation
-- (pitch, yaw, roll; degrees around the camera axes) for the zoom pose.
function Scope.GetViewPose(weapon)
    local f = weapon.XrayAimFactor or 0
    if f <= 0.0001 then return Vector(0, 0, 0), Angle(0, 0, 0) end
    local cfg = weapon.Config or {}
    local gmode = weapon.IsGrenadeMode and weapon:IsGrenadeMode()
    local z = (gmode and cfg.grenadeZoomPose) or cfg.zoomPose or {}
    local prefix = (gmode and cfg.grenadeZoomPose) and 'grenade_zoom_' or 'zoom_'
    local off = z.offset or { -0.1144, 0.0168, -0.115 }
    local units = XRAY_WEAPONS.UnitsPerMetre
    local r = cfgValue(weapon, prefix .. 'offset_r', off[1] or 0)
    local u = cfgValue(weapon, prefix .. 'offset_u', off[2] or 0)
    local fw = cfgValue(weapon, prefix .. 'offset_f', off[3] or 0)
    local pos = Vector(r * f * units, u * f * units, fw * f * units)
    local ang = Angle(
        cfgValue(weapon, prefix .. 'pitch', z.pitchDeg or 0) * f,
        cfgValue(weapon, prefix .. 'yaw', z.yawDeg or 0) * f,
        cfgValue(weapon, prefix .. 'roll', z.rollDeg or 0) * f)
    return pos, ang
end

if CLIENT then
    hook.Add('PlayerDeath', 'XrayWeapons.ScopeVMReset', function(ply)
        if not IsValid(ply) then return end
        local vm = ply:GetViewModel()
        if IsValid(vm) then vm:SetNoDraw(false) end
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) then wep.XrayVMHidden = nil end
    end)
end

function Scope.DrawHUD(weapon, owner)
    local w, h = ScrW(), ScrH()
    local cx, cy = w / 2, h / 2
    local f = weapon.XrayAimFactor or 0
    if f <= 0.01 then return false end

    if weapon.XrayScopeActive then
        -- OLR wpn_crosshair.dds: black vignette + reticle, transparent centre.
        scopeMaterial = scopeMaterial or Material('xray_weapons/scope_ak74')
        local opacity = cfgValue(weapon, 'hud_scope_opacity', 1)
        surface.SetDrawColor(255, 255, 255, math.Clamp(f * opacity * 255, 0, 255))
        surface.SetMaterial(scopeMaterial)
        -- OLR/X-Ray draws the scope reticle across the whole viewport (the
        -- 1024x1024 texture is stretched to the screen aspect).
        surface.DrawTexturedRect(0, 0, w, h)
        surface.SetDrawColor(255, 255, 255, 255)
        return true
    end

    -- Iron sights: a modest X-Ray style crosshair (4 ticks + center dot).
    local a = math.Clamp((1 - f) * cfgValue(weapon, 'hud_iron_opacity', 1) * 255, 0, 255)
    surface.SetDrawColor(255, 255, 255, a)
    local gap, len = 6, 10
    surface.DrawRect(cx - gap - len, cy - 1, len, 2)
    surface.DrawRect(cx + gap, cy - 1, len, 2)
    surface.DrawRect(cx - 1, cy - gap - len, 2, len)
    surface.DrawRect(cx - 1, cy + gap, 2, len)
    surface.DrawRect(cx - 1, cy - 1, 2, 2)
    return false
end
