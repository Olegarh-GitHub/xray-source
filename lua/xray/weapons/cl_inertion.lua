-- HUD inertion: CHudItem::UpdateHudInertion (HudItem.cpp).
-- Returns a camera-local offset vector (right, up, forward) in Source units.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local DEFAULTS = {
    enabled = true,
    pitchOffsetR = 0.017,
    pitchOffsetN = 0.012,
    pitchOffsetD = 0.02,
    originOffset = -0.05,
    tendToSpeed = 5.0,
    strength = 1.0,
    maxDiff = 0.35,
}

local Inertion = {}
XRAY_WEAPONS.Client.Inertion = Inertion

function Inertion.Reset(weapon)
    weapon.XrayInertionLastDir = nil
end

function Inertion.Update(weapon, owner, dt)
    local cfg = weapon.Config and weapon.Config.inertion or {}
    local c = {}
    for k, v in pairs(DEFAULTS) do c[k] = v end
    for k, v in pairs(cfg) do c[k] = v end
    if not c.enabled or not owner:IsPlayer() then return Vector(0, 0, 0) end

    local eyeAng = owner:EyeAngles()
    local forward = eyeAng:Forward()
    local last = weapon.XrayInertionLastDir
    if not last then
        weapon.XrayInertionLastDir = forward
        return Vector(0, 0, 0)
    end

    local diff = forward - last
    local lastNorm = last:GetNormalized()
    if lastNorm:Dot(forward) < 0.0001 then
        diff = forward - last
    end
    if diff:Length() > c.maxDiff then
        diff = diff:GetNormalized() * c.maxDiff
    end
    local step = math.min(1, c.tendToSpeed * dt)
    last = (last + diff * step):GetNormalized()
    weapon.XrayInertionLastDir = last

    local right = eyeAng:Right()
    local up = eyeAng:Up()
    local scale = XRAY_WEAPONS.UnitsPerMetre

    -- origin += diff * ORIGIN_OFFSET (diff in world -> camera basis)
    local ox = diff:Dot(right) * c.originOffset * scale
    local oy = diff:Dot(up) * c.originOffset * scale
    local oz = diff:Dot(forward) * c.originOffset * scale

    -- pitch compensation: origin += k*(-pitch*D) + i*(-pitch*R) + j*(-pitch*N)
    local pitch = math.asin(XRAY_WEAPONS.Clamp(forward.z, -1, 1))
    ox = ox + (-pitch * c.pitchOffsetR) * scale
    oy = oy + (-pitch * c.pitchOffsetN) * scale
    oz = oz + (-pitch * c.pitchOffsetD) * scale

    -- Aiming slightly tightens the lag, matching the calmer zoom feel.
    local aim = weapon.XrayAimFactor or 0
    local S = XRAY_WEAPONS.Client.Settings
    local userScale = S and S.Value('inertion_scale', 1) or 1
    local mult = (1 - 0.35 * aim) * (c.strength or 1.0) * userScale
    return Vector(ox * mult, oy * mult, oz * mult)
end
