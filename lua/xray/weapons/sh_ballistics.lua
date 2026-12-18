-- Ballistics math adapted from X-Ray WeaponFire.cpp / WeaponDispersion.cpp.
XRAY_WEAPONS = XRAY_WEAPONS or {}

-- _nrand(sigma) from WeaponFire.cpp: half-normal-ish rejection sampling.
local function nrand(sigma)
    if sigma == 0 then return 0 end
    local one_over_sigma_exp = 1.0 / 0.7975
    local y
    local guard = 0
    repeat
        y = -math.log(math.max(1e-9, math.Rand(0, 1)))
        guard = guard + 1
    until math.Rand(0, 1) <= math.exp(-(y - 1.0) * (y - 1.0) * 0.5) or guard > 64
    if math.Rand(0, 1) < 0.5 then
        return y * sigma * one_over_sigma_exp
    end
    return -y * sigma * one_over_sigma_exp
end
XRAY_WEAPONS.NRand = nrand

-- random_dir() from WeaponFire.cpp: dispersion is a half-angle in radians.
function XRAY_WEAPONS.RandomDirection(srcDir, dispersion, right, up)
    local dir = srcDir:GetNormalized()
    local sigma = dispersion / 3.0
    local alpha = XRAY_WEAPONS.Clamp(nrand(sigma), -dispersion, dispersion)
    local theta = math.Rand(0, math.pi * 2)
    local r = math.tan(alpha)
    right = right or dir:Cross(Vector(0, 0, 1))
    if right:LengthSqr() < 1e-6 then right = Vector(1, 0, 0) end
    right = right:GetNormalized()
    up = up or right:Cross(dir):GetNormalized()
    local t = right * (r * math.sin(theta)) + up * (r * math.cos(theta))
    return (dir + t):GetNormalized()
end

-- CWeapon::GetConditionDispersionFactor
function XRAY_WEAPONS.ConditionDispersionFactor(config, condition)
    local f = config.dispersionConditionFactor or 0
    return 1.0 + f * (1.0 - (condition or 1.0))
end

-- CWeapon::GetFireDispersion: returns radians.
function XRAY_WEAPONS.FireDispersion(config, condition, ammoConfig, ownerDispersion)
    local base = math.rad(config.dispersionBaseDeg or 0.05)
    local cartridgeK = (ammoConfig and ammoConfig.k_disp) or 1.0
    local disp = base * cartridgeK * XRAY_WEAPONS.ConditionDispersionFactor(config, condition)
    disp = disp + (ownerDispersion or 0)
    return disp
end

-- CActor::GetWeaponAccuracy (Actor_Weapon.cpp + creatures/actor.ltx)
XRAY_WEAPONS.ActorDispersionCfg = {
    baseDeg = 0.8,
    aimDeg = 0.04,
    velFactor = 2.0,
    accelFactor = 2.0,
    crouchFactor = -0.2,
    crouchNoAccelFactor = -0.4,
    velMax = 10.0, -- m/s
    angVelMax = 10.0, -- rad/s
}

function XRAY_WEAPONS.ActorDispersion(owner, config, aiming, angVelRad)
    local A = XRAY_WEAPONS.ActorDispersionCfg
    if aiming then return math.rad(A.aimDeg) end
    local pdm = (config and config.pdm) or {}
    local disp = math.rad(A.baseDeg) * (pdm.dispBase or 1.0)
    local vel = 0
    if IsValid(owner) and owner.GetVelocity then
        local v = owner:GetVelocity()
        vel = Vector(v.x, v.y, 0):Length() / XRAY_WEAPONS.UnitsPerMetre
    end
    local accel = vel > 4.5 -- Source run speed ~250 u/s = 6.35 m/s
    local velK = (pdm.dispVelFactor or 1.3)
    local accelK = (pdm.dispAccelFactor or 1.3)
    local linear = math.Clamp(vel / A.velMax, 0, 1.5)
    local angular = math.Clamp((angVelRad or 0) / A.angVelMax, 0, 2.0)

    disp = disp * (1 + angular * A.velFactor * velK)
    if accel then
        disp = disp * (1 + linear * A.velFactor * velK * (1 + A.accelFactor * accelK))
    else
        disp = disp * (1 + linear * A.velFactor * velK)
    end
    if IsValid(owner) and owner.Crouching and owner:Crouching() then
        disp = disp * (1 + A.crouchFactor * (pdm.crouch or 1.0))
        if not accel then
            disp = disp * (1 + A.crouchNoAccelFactor * (pdm.crouchNoAcc or 1.0))
        end
    end
    return disp
end

-- CWeapon::GetConditionMisfireProbability
function XRAY_WEAPONS.MisfireProbability(config, condition)
    if condition > 0.95 then return 0.0 end
    local p = (config.misfireProbability or 0) +
        ((1.0 - condition) ^ 3) * (config.misfireConditionK or 0)
    return XRAY_WEAPONS.Clamp(p, 0.0, 0.99)
end
