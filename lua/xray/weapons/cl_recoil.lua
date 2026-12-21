-- Camera recoil: CWeaponShotEffector (EffectorShot.cpp).
-- The recoil is a temporary offset on top of the player's aim that relaxes
-- back to the base aim, matching X-Ray's camera effector behaviour.
--
-- Camera recoil state lives on the server (authoritative) and is replicated
-- through XrayRecoilP / XrayRecoilY, so the bullet direction built in
-- BuildBullet() and the visual camera offset in CalcView() always agree.
-- The viewmodel kick is purely local and driven by the shot events.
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
XRAY_WEAPONS.Recoil = Recoil

local function ensure(weapon)
    if not weapon.XrayRecoil then
        weapon.XrayRecoil = {
            vert = 0, horz = 0, active = false,
            lastShot = 0, burst = 0,
            viewPitch = 0, viewYaw = 0, viewBack = 0,
            viewBurst = 0, viewLastShot = 0,
        }
    end
    return weapon.XrayRecoil
end

function Recoil.Reset(weapon, owner, restore)
    local st = ensure(weapon)
    st.vert, st.horz = 0, 0
    st.active = false
    st.burst = 0
    st.viewPitch, st.viewYaw, st.viewBack = 0, 0, 0
    st.viewBurst = 0
    if SERVER and weapon.SetXrayRecoilP then
        weapon:SetXrayRecoilP(0)
        weapon:SetXrayRecoilY(0)
    end
end

local function cfgOf(weapon)
    local c = {}
    local r = weapon.Config and weapon.Config.recoil or {}
    for k, v in pairs(DEFAULTS) do c[k] = v end
    for k, v in pairs(r) do c[k] = v end
    local S = XRAY_WEAPONS.Client and XRAY_WEAPONS.Client.Settings
    if S then
        c.viewPitchDeg = S.Value('recoil_view_pitch', c.viewPitchDeg)
        c.viewPitchIncDeg = S.Value('recoil_view_pitch_inc', c.viewPitchIncDeg)
        c.viewYawDeg = S.Value('recoil_view_yaw', c.viewYawDeg)
        c.viewBack = S.Value('recoil_view_back', c.viewBack)
        c.viewRecover = S.Value('recoil_view_recover', c.viewRecover)
    end
    return c
end

-- Server: registers one fired round into the authoritative camera recoil.
-- `index` defaults to the current burst index (0-based), matching X-Ray's
-- cam_dispersion_inc * ShotsFired().
function Recoil.Shot(weapon, index)
    local c = cfgOf(weapon)
    local cfg = weapon.Config or {}
    local base = math.rad(cfg.camDispersionDeg or 0.15)
    local inc = math.rad(cfg.camDispersionIncDeg or 0.3)
    local st = ensure(weapon)
    local idx = index or st.burst or 0
    local angle = base + inc * idx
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
    st.burst = idx + 1
    st.lastShot = CurTime()
end

-- Client: visual viewmodel kick for one shot event.
function Recoil.ViewShot(weapon)
    local c = cfgOf(weapon)
    local st = ensure(weapon)
    local now = CurTime()
    if now - (st.viewLastShot or 0) > 0.35 then
        st.viewBurst = 0
        st.viewPitch, st.viewYaw, st.viewBack = 0, 0, 0
    end
    local idx = st.viewBurst or 0
    local vp = math.rad(c.viewPitchDeg + c.viewPitchIncDeg * idx)
    st.viewPitch = math.min(math.rad(c.viewPitchMaxDeg), (st.viewPitch or 0) + vp)
    st.viewYaw = XRAY_WEAPONS.Clamp(
        (st.viewYaw or 0) + math.rad(math.Rand(-c.viewYawDeg, c.viewYawDeg)),
        -math.rad(4), math.rad(4))
    st.viewBack = math.min(6.0, (st.viewBack or 0) + c.viewBack)
    st.viewBurst = idx + 1
    st.viewLastShot = now
end

-- Server: relaxes camera recoil and resets the burst counter.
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
end

-- Client: decays the visual viewmodel kick only.
function Recoil.UpdateView(weapon, dt)
    local st = weapon.XrayRecoil
    if not st then return end
    local c = cfgOf(weapon)
    local recover = c.viewRecover or 14.0
    local f = math.exp(-recover * dt)
    st.viewPitch = (st.viewPitch or 0) * f
    st.viewYaw = (st.viewYaw or 0) * f
    st.viewBack = (st.viewBack or 0) * f
    if CurTime() - (st.viewLastShot or 0) > 0.35 then
        st.viewPitch, st.viewYaw, st.viewBack = 0, 0, 0
        st.viewBurst = 0
    end
end

-- Current camera recoil offset in degrees (Source convention: positive pitch
-- looks down). Shared by BuildBullet() on the server and CalcView() on clients.
function Recoil.GetOffset(weapon)
    local st = weapon.XrayRecoil
    if not st or not st.active then return 0, 0 end
    return -math.deg(st.vert), -math.deg(st.horz)
end

-- Called every tick: server updates the authoritative state and replicates it;
-- client only decays the local viewmodel kick.
function Recoil.Apply(weapon, owner, dt)
    if SERVER then
        Recoil.Update(weapon, dt)
        local wantP, wantY = Recoil.GetOffset(weapon)
        local lastP = weapon.XrayRecoilNetP or 0
        local lastY = weapon.XrayRecoilNetY or 0
        if math.abs(wantP - lastP) > 1e-4 or math.abs(wantY - lastY) > 1e-4 then
            weapon.XrayRecoilNetP, weapon.XrayRecoilNetY = wantP, wantY
            if weapon.SetXrayRecoilP then
                weapon:SetXrayRecoilP(wantP)
                weapon:SetXrayRecoilY(wantY)
            end
        end
    else
        Recoil.UpdateView(weapon, dt)
    end
end

-- Current camera angles including the replicated recoil offset. Matches the
-- angles CalcView returns, so first-person effects and casings share the
-- rendered camera basis even while recoil is active.
function Recoil.GetCameraAngles(weapon, owner)
    local ang = owner:EyeAngles()
    if not weapon then return ang end
    local p = weapon.GetXrayRecoilP and weapon:GetXrayRecoilP() or 0
    local y = weapon.GetXrayRecoilY and weapon:GetXrayRecoilY() or 0
    return Angle(ang.p + p, ang.y + y, ang.r)
end

-- Returns visual viewmodel kick: pitchDeg (positive = muzzle up), yawDeg, backUnits.
function Recoil.GetViewKick(weapon)
    local st = weapon.XrayRecoil
    if not st then return 0, 0, 0 end
    return math.deg(st.viewPitch or 0), math.deg(st.viewYaw or 0), st.viewBack or 0
end

if CLIENT then
    hook.Add('CalcView', 'XrayWeapons.Recoil', function(ply, pos, ang, fov)
        if ply ~= LocalPlayer() then return end
        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) then return end
        local p = wep.GetXrayRecoilP and wep:GetXrayRecoilP() or 0
        local y = wep.GetXrayRecoilY and wep:GetXrayRecoilY() or 0
        if math.abs(p) < 1e-4 and math.abs(y) < 1e-4 then return end
        return {
            origin = pos,
            angles = Angle(ang.p + p, ang.y + y, ang.r),
            fov = fov,
        }
    end)
end
