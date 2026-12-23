-- Shared constants and small helpers for xray_weapons.
XRAY_WEAPONS = XRAY_WEAPONS or {}

XRAY_WEAPONS.UnitsPerMetre = 39.37
-- OLR/X-Ray assets were exported 1 m = 39.37 Source units.

XRAY_WEAPONS.AttachScopes = {
    SCOPE = 1,
    SILENCER = 2,
    LAUNCHER = 4,
}
XRAY_WEAPONS.AttachNames = {
    scope = 1,
    silencer = 2,
    launcher = 4,
    gl = 4,
}

function XRAY_WEAPONS.MetreToUnits(m)
    return m * XRAY_WEAPONS.UnitsPerMetre
end

function XRAY_WEAPONS.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function XRAY_WEAPONS.Lerp(a, b, t)
    return a + (b - a) * t
end

function XRAY_WEAPONS.Approach(cur, target, rate, dt)
    local d = target - cur
    local step = rate * dt
    if math.abs(d) <= step then return target end
    if d > 0 then return cur + step end
    return cur - step
end

function XRAY_WEAPONS.AttachmentList(mask)
    local out = {}
    for name, bit in pairs({
        scope = 1, silencer = 2, launcher = 4,
    }) do
        if bit.band(mask or 0, bit) ~= 0 then out[name] = true end
    end
    return out
end

-- Rotate a model-local vector (right, forward, up) by the camera-space
-- pitch/yaw/roll used by viewAnglesFromCamera (Q = Rz(yaw) * Rx(pitch) * Ry(roll)).
function XRAY_WEAPONS.RotateCameraLocal(lx, ly, lz, pitchDeg, yawDeg, rollDeg)
    local p, y, r = math.rad(pitchDeg or 0), math.rad(yawDeg or 0), math.rad(rollDeg or 0)
    local cp, sp = math.cos(p), math.sin(p)
    local cy, sy = math.cos(y), math.sin(y)
    local cr, sr = math.cos(r), math.sin(r)
    local q11 = cy * cr - sy * sp * sr
    local q21 = sy * cr + cy * sp * sr
    local q31 = -cp * sr
    local q12 = -sy * cp
    local q22 = cy * cp
    local q32 = sp
    local q13 = cy * sr + sy * sp * cr
    local q23 = sy * sr - cy * sp * cr
    local q33 = cp * cr
    return lx * q11 + ly * q12 + lz * q13, -- camera right
        lx * q21 + ly * q22 + lz * q23, -- camera forward
        lx * q31 + ly * q32 + lz * q33 -- camera up
end

-- Rifle muzzle point in compiled HUD model space (right, forward, up).
function XRAY_WEAPONS.GetRifleMuzzleLocal(weapon, stats, aimFactor)
    local mcfg = (weapon and weapon.Config or {}).muzzle or {}
    local idle = mcfg.idle or { 3.36, 47.49, -3.46 }
    local aim = mcfg.aim or { 3.65, 46.89, -3.24 }
    local f = XRAY_WEAPONS.Clamp(aimFactor or 0, 0, 1)
    local lx = XRAY_WEAPONS.Lerp(idle[1], aim[1], f)
    local ly = XRAY_WEAPONS.Lerp(idle[2], aim[2], f)
    local lz = XRAY_WEAPONS.Lerp(idle[3], aim[3], f)
    if stats and stats.silenced then
        ly = ly + (mcfg.silencedExtra or 4.4)
    end
    return lx, ly, lz
end

-- Camera-space muzzle offset in Source units for the current aim pose.
-- Mirrors ComputeViewModelTransform + localToWorld in cl_effects (without
-- bobbing/inertion/settings, so it is safe on the server).
function XRAY_WEAPONS.GetCameraMuzzleOffset(weapon, stats, aimFactor, launcher)
    local cfg = weapon and weapon.Config or {}
    local vm = cfg.viewmodel or {}
    local base = vm.offset or { 0, 0, 0.1 }
    local ba = vm.angles or { 0, 0, 0 }
    local isGrenade = launcher
    if isGrenade == nil and weapon and weapon.IsGrenadeMode then
        isGrenade = weapon:IsGrenadeMode()
    end
    local pose
    if isGrenade and cfg.grenadeZoomPose then
        pose = cfg.grenadeZoomPose
    else
        pose = cfg.zoomPose or {}
    end
    local po = pose.offset or { 0, 0, 0 }
    local f = XRAY_WEAPONS.Clamp(aimFactor or 0, 0, 1)
    local units = XRAY_WEAPONS.UnitsPerMetre
    local offR = (base[1] or 0) * units + (po[1] or 0) * f * units
    local offU = (base[2] or 0) * units + (po[2] or 0) * f * units
    local offF = (base[3] or 0) * units + (po[3] or 0) * f * units
    local pitch = (ba[1] or 0) + (pose.pitchDeg or 0) * f
    local yaw = (ba[2] or 0) + (pose.yawDeg or 0) * f
    local roll = (ba[3] or 0) + (pose.rollDeg or 0) * f

    local mcfg = cfg.muzzle or {}
    local lx, ly, lz
    if isGrenade then
        local mp = mcfg.launcher or { 3.74, 40.0, -4.8 }
        lx, ly, lz = mp[1], mp[2], mp[3]
    else
        lx, ly, lz = XRAY_WEAPONS.GetRifleMuzzleLocal(weapon, stats, f)
    end
    local mr, mf, mu = XRAY_WEAPONS.RotateCameraLocal(lx, ly, lz, pitch, yaw, roll)
    return offR + mr, offU + mu, offF + mf
end

-- World-space muzzle origin for server-side bullet traces/tracers.
function XRAY_WEAPONS.GetMuzzleWorldPos(weapon, owner, stats, aimFactor, aimAng, launcher)
    if not IsValid(owner) then return nil end
    local eye = owner.GetShootPos and owner:GetShootPos() or owner:EyePos()
    aimAng = aimAng or owner:EyeAngles()
    local r, u, f = XRAY_WEAPONS.GetCameraMuzzleOffset(weapon, stats, aimFactor, launcher)
    return eye + aimAng:Right() * r + aimAng:Up() * u + aimAng:Forward() * f
end
