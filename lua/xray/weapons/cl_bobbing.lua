-- Viewmodel bobbing: CEffectorBobbing (EffectorBobbing.cpp) + effectors.ltx.
-- Returns camera-local position offset (units) and angle offset (radians converted to deg).
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local DEFAULTS = {
    runAmplitude = 0.0075,
    walkAmplitude = 0.005,
    limpAmplitude = 0.011,
    runSpeed = 10.0,
    walkSpeed = 7.0,
    limpSpeed = 6.0,
    crouchFactor = 0.75,
    speedReminder = 5.0,
    aimScale = 0.35,
    scale = 1.0,
}

local Bobbing = {}
XRAY_WEAPONS.Client.Bobbing = Bobbing

function Bobbing.Reset(weapon)
    weapon.XrayBobTime = 0
    weapon.XrayBobReminder = 0
    weapon.XrayBobLimping = false
end

function Bobbing.Update(weapon, owner, dt)
    local cfg = weapon.Config and weapon.Config.bobbing or {}
    local c = {}
    for k, v in pairs(DEFAULTS) do c[k] = v end
    for k, v in pairs(cfg) do c[k] = v end

    if weapon.XrayBobTime == nil then Bobbing.Reset(weapon) end
    local aim = weapon.XrayAimFactor or 0
    local moving = owner:OnGround() and owner:GetVelocity():Length2D() > 30
    local reminderTarget = moving and 1 or 0
    weapon.XrayBobReminder = XRAY_WEAPONS.Approach(
        weapon.XrayBobReminder, reminderTarget, c.speedReminder, dt)
    local reminder = weapon.XrayBobReminder

    if reminder <= 0.0001 and not moving then
        Bobbing.Reset(weapon)
        return Vector(0, 0, 0), Angle(0, 0, 0)
    end

    weapon.XrayBobTime = weapon.XrayBobTime + dt
    local k = owner:Crouching() and c.crouchFactor or 1.0
    local speed2d = owner:GetVelocity():Length2D()
    local running = owner:KeyDown(IN_SPEED) and speed2d > 160 or speed2d > 240
    local A, ST
    if running then
        A = c.runAmplitude * k
        ST = c.runSpeed * weapon.XrayBobTime * k
    else
        A = c.walkAmplitude * k
        ST = c.walkSpeed * weapon.XrayBobTime * k
    end
    local S = XRAY_WEAPONS.Client.Settings
    local userScale = S and S.Value('bobbing_scale', 1) or 1
    A = A * c.scale * userScale * (1 - c.aimScale * aim)

    local sinA = math.abs(math.sin(ST) * A) * reminder
    local cosA = math.cos(ST) * A * reminder
    local units = XRAY_WEAPONS.UnitsPerMetre

    -- X-Ray: p.y += _sinA; view rotation dangle = (_cosA, _sinA, _cosA) HPB.
    local pos = Vector(0, sinA * units, 0)
    local ang = Angle(math.deg(sinA), math.deg(cosA), math.deg(cosA))
    return pos, ang
end
