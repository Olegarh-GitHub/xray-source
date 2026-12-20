-- Zoom / scope: CWeapon::UpdateHudAdditonal + CEffectorZoomInertion.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Scope = {}
XRAY_WEAPONS.Client.Scope = Scope
local scopeMaterial

local DEFAULT_ZOOM_TIME = 0.2 -- X-Ray ROTATION_TIME
local DEFAULT_BASE_FOV = 65
local DEFAULT_IRON_FOV = 60

function Scope.Reset(weapon, owner)
    weapon.XrayAimFactor = 0
    weapon.XrayScopeActive = false
    weapon.XrayLastAppliedFOV = nil
    if IsValid(owner) and owner:IsPlayer() then
        -- Restore the player's default FOV; Update re-applies baseFov while
        -- this weapon is deployed.
        owner:SetFOV(0, 0)
    end
end

function Scope.GetFOV(weapon)
    local cfg = weapon.Config or {}
    if XRAY_WEAPONS.HasAttachment(weapon:GetXrayAttach(), 'scope') then
        return cfg.scopeZoomFactor or 50
    end
    return cfg.ironFov or DEFAULT_IRON_FOV
end

function Scope.Update(weapon, owner, dt)
    local cfg = weapon.Config or {}
    local zoom = cfg.zoom or {}
    local time = cfg.zoomRotateTime or DEFAULT_ZOOM_TIME
    local want = weapon.XrayWantAim and 1 or 0
    local cur = weapon.XrayAimFactor or 0
    local rate = 1 / math.max(0.01, time)
    cur = XRAY_WEAPONS.Approach(cur, want, rate, dt)
    weapon.XrayAimFactor = cur
    local scoped = XRAY_WEAPONS.HasAttachment(weapon:GetXrayAttach(), 'scope')
    weapon.XrayScopeActive = scoped and cur > 0.01 or false

    if IsValid(owner) and owner:IsPlayer() then
        local cfg = weapon.Config or {}
        local baseFov = cfg.baseFov or DEFAULT_BASE_FOV
        local zoomFov = Scope.GetFOV(weapon)
        local target = XRAY_WEAPONS.Lerp(baseFov, zoomFov, cur)
        if weapon.XrayLastAppliedFOV ~= target then
            weapon.XrayLastAppliedFOV = target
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
    local z = cfg.zoomPose or {}
    local off = z.offset or { -0.1144, 0.0168, -0.115 }
    local units = XRAY_WEAPONS.UnitsPerMetre
    local pos = Vector(off[1] * f * units, off[2] * f * units, off[3] * f * units)
    local ang = Angle((z.pitchDeg or 0) * f, (z.yawDeg or 0) * f, (z.rollDeg or 0) * f)
    return pos, ang
end

function Scope.DrawHUD(weapon, owner)
    local w, h = ScrW(), ScrH()
    local cx, cy = w / 2, h / 2
    local f = weapon.XrayAimFactor or 0
    if f <= 0.01 then return false end

    if weapon.XrayScopeActive then
        -- OLR wpn_crosshair.dds: black vignette + reticle, transparent centre.
        scopeMaterial = scopeMaterial or Material('xray_weapons/scope_ak74')
        surface.SetDrawColor(255, 255, 255, math.Clamp(f * 255, 0, 255))
        surface.SetMaterial(scopeMaterial)
        -- OLR/X-Ray draws the scope reticle across the whole viewport (the
        -- 1024x1024 texture is stretched to the screen aspect).
        surface.DrawTexturedRect(0, 0, w, h)
        surface.SetDrawColor(255, 255, 255, 255)
        return true
    end

    -- Iron sights: a modest X-Ray style crosshair (4 ticks + center dot).
    local a = math.Clamp((1 - f) * 255, 0, 255)
    surface.SetDrawColor(255, 255, 255, a)
    local gap, len = 6, 10
    surface.DrawRect(cx - gap - len, cy - 1, len, 2)
    surface.DrawRect(cx + gap, cy - 1, len, 2)
    surface.DrawRect(cx - 1, cy - gap - len, 2, len)
    surface.DrawRect(cx - 1, cy + gap, 2, len)
    surface.DrawRect(cx - 1, cy - 1, 2, 2)
    return false
end
