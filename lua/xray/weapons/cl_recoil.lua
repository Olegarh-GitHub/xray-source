-- Camera recoil: CWeaponShotEffector (EffectorShot.cpp).
-- The recoil is a temporary offset on the player's view angles that relaxes back
-- to the player's own aim, matching X-Ray's camera effector behaviour.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local DEFAULTS = {
    maxAngleDeg = 5.0,
    relaxSpeedDeg = 15.0,
    maxAngleHorzDeg = 20.0,
    stepAngleHorzDeg = 1.1,
    dispersionFrac = 0.9,
    -- Visual viewmodel kick (Source-side addition; X-Ray only had camera kick).
    viewPitchDeg = 0.9,
    viewPitchIncDeg = 0.25,
    viewYawDeg = 0.25,
    viewBack = 1.2,
    viewRecover = 14.0,
    viewPitchMaxDeg = 7.0,
}

local Recoil = {}
XRAY_WEAPONS.Client.Recoil = Recoil

local function ensure(weapon)
    if not weapon.XrayRecoil then
        weapon.XrayRecoil = {
            vert = 0, horz = 0, active = false,
            appliedPitchDeg = 0, appliedYawDeg = 0,
            lastShot = 0, burst = 0,
            viewPitch = 0, viewYaw = 0, viewBack = 0,
        }
    end
    return weapon.XrayRecoil
end

function Recoil.Reset(weapon, owner, restore)
    local st = ensure(weapon)
    if restore and IsValid(owner) and (st.appliedPitchDeg ~= 0 or st.appliedYawDeg ~= 0) then
        local ang = owner:EyeAngles()
        owner:SetEyeAngles(Angle(
            ang.p - st.appliedPitchDeg,
            ang.y - st.appliedYawDeg,
            ang.r))
    end
    st.vert, st.horz = 0, 0
    st.active = false
    st.appliedPitchDeg, st.appliedYawDeg = 0, 0
    st.burst = 0
    st.viewPitch, st.viewYaw, st.viewBack = 0, 0, 0
end

local function cfgOf(weapon)
    local c = {}
    local r = weapon.Config and weapon.Config.recoil or {}
    for k, v in pairs(DEFAULTS) do c[k] = v end
    for k, v in pairs(r) do c[k] = v end
    local S = XRAY_WEAPONS.Client.Settings
    if S then
        c.viewPitchDeg = S.Value('recoil_view_pitch', c.viewPitchDeg)
        c.viewPitchIncDeg = S.Value('recoil_view_pitch_inc', c.viewPitchIncDeg)
        c.viewYawDeg = S.Value('recoil_view_yaw', c.viewYawDeg)
        c.viewBack = S.Value('recoil_view_back', c.viewBack)
        c.viewRecover = S.Value('recoil_view_recover', c.viewRecover)
    end
    return c
end

-- Shot(angleRad): called for every fired round.
-- `index` is the burst index (0-based); X-Ray adds cam_dispersion_inc * ShotsFired().
function Recoil.Shot(weapon, index)
    local c = cfgOf(weapon)
    local cfg = weapon.Config or {}
    local base = math.rad(cfg.camDispersionDeg or 0.15)
    local inc = math.rad(cfg.camDispersionIncDeg or 0.3)
    local angle = base + inc * (index or 0)
    local st = ensure(weapon)
    local frac = c.dispersionFrac
    local rand = math.Rand(-1, 1)

    st.vert = st.vert + (angle * frac + rand * angle * (1 - frac))
    local maxV = math.rad(c.maxAngleDeg)
    st.vert = XRAY_WEAPONS.Clamp(st.vert, -maxV, maxV)
    if math.abs(st.vert - maxV) < 1e-5 then
        st.vert = st.vert * math.Rand(0.9, 1.1)
    end
    st.horz = st.horz + (st.vert / maxV) * math.Rand(-1, 1) * math.rad(c.stepAngleHorzDeg)
    local maxH = math.rad(c.maxAngleHorzDeg)
    st.horz = XRAY_WEAPONS.Clamp(st.horz, -maxH, maxH)
    st.active = true
    st.burst = (st.burst or 0) + 1
    st.lastShot = CurTime()

    local idx = index or 0
    local vp = math.rad(c.viewPitchDeg + c.viewPitchIncDeg * idx)
    st.viewPitch = math.min(math.rad(c.viewPitchMaxDeg), (st.viewPitch or 0) + vp)
    st.viewYaw = XRAY_WEAPONS.Clamp(
        (st.viewYaw or 0) + math.rad(math.Rand(-c.viewYawDeg, c.viewYawDeg)),
        -math.rad(4), math.rad(4))
    st.viewBack = math.min(6.0, (st.viewBack or 0) + c.viewBack)
end

function Recoil.Update(weapon, dt)
    local st = weapon.XrayRecoil
    if not st then return end
    local c = cfgOf(weapon)
    local relax = math.rad(c.relaxSpeedDeg)

    if st.active then
        local timeToRelax = math.abs(st.vert) / relax
        local horzRelax = (timeToRelax > 0) and (math.abs(st.horz) / timeToRelax) or 0
        if st.horz >= 0 then
            st.horz = st.horz - horzRelax * dt
        else
            st.horz = st.horz + horzRelax * dt
        end
        if st.vert >= 0 then
            st.vert = st.vert - relax * dt
            if st.vert < 0 then st.vert = 0; st.active = false end
        else
            st.vert = st.vert + relax * dt
            if st.vert > 0 then st.vert = 0; st.active = false end
        end
        if not st.active then
            st.vert, st.horz = 0, 0
        end
    end
    if (st.burst or 0) > 0 and CurTime() - (st.lastShot or 0) > 0.35 then
        st.burst = 0
    end
    local recover = c.viewRecover or 14.0
    local f = math.exp(-recover * dt)
    st.viewPitch = (st.viewPitch or 0) * f
    st.viewYaw = (st.viewYaw or 0) * f
    st.viewBack = (st.viewBack or 0) * f
end

-- Applies the difference between the current recoil and the already-applied
-- recoil to the player's eye angles. Returns the current recoil offset in degrees.
function Recoil.Apply(weapon, owner, dt)
    Recoil.Update(weapon, dt)
    local st = ensure(weapon)
    local wantPitch, wantYaw
    if st.active then
        -- Source pitch is positive downwards; X-Ray applies -fAngleVert / -fAngleHorz.
        wantPitch = -math.deg(st.vert)
        wantYaw = -math.deg(st.horz)
    else
        wantPitch, wantYaw = 0, 0
    end
    local dP = wantPitch - st.appliedPitchDeg
    local dY = wantYaw - st.appliedYawDeg
    if math.abs(dP) > 1e-4 or math.abs(dY) > 1e-4 then
        if IsValid(owner) then
            local ang = owner:EyeAngles()
            owner:SetEyeAngles(Angle(ang.p + dP, ang.y + dY, ang.r))
        end
        st.appliedPitchDeg = wantPitch
        st.appliedYawDeg = wantYaw
    end
    return wantPitch, wantYaw
end

function Recoil.GetOffset(weapon)
    local st = weapon.XrayRecoil
    if not st or not st.active then return 0, 0 end
    return -math.deg(st.vert), -math.deg(st.horz)
end

-- Returns visual viewmodel kick: pitchDeg (positive = muzzle up), yawDeg, backUnits.
function Recoil.GetViewKick(weapon)
    local st = weapon.XrayRecoil
    if not st then return 0, 0, 0 end
    return math.deg(st.viewPitch or 0), math.deg(st.viewYaw or 0), st.viewBack or 0
end
