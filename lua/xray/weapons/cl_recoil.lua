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
    -- Camera kick stays at its peak briefly after a burst and then relaxes;
    -- decaying immediately made each 600 RPM shot a short sharp twitch.
    recoveryDelay = 0.12,
    -- Client-side display smoothing hides network snapshot steps and takes
    -- the hard edge off the instantaneous per-shot impulses.
    camSmooth = 30.0,
    viewSmooth = 30.0,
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
            viewPitchDisp = 0, viewYawDisp = 0, viewBackDisp = 0,
            dispP = 0, dispY = 0,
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
    st.viewPitchDisp, st.viewYawDisp, st.viewBackDisp = 0, 0, 0
    st.dispP, st.dispY = 0, 0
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
    local delay = c.recoveryDelay or 0.12

    if st.active and CurTime() - (st.lastShot or 0) >= delay then
        local step = relax * dt
        local vAbs, hAbs = math.abs(st.vert), math.abs(st.horz)
        if vAbs > 0 then
            st.vert = st.vert - (st.vert >= 0 and 1 or -1) * math.min(vAbs, step)
        end
        if hAbs > 0 then
            local hStep = (vAbs > 1e-6) and (step * hAbs / vAbs) or step
            st.horz = st.horz - (st.horz >= 0 and 1 or -1) * math.min(hAbs, hStep)
        end
        if math.abs(st.vert) <= 1e-6 and math.abs(st.horz) <= 1e-6 then
            st.vert, st.horz = 0, 0
            st.active = false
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

    local dtClamped = math.max(dt, 0)
    local viewRate = c.viewSmooth or 30.0
    local kv = 1 - math.exp(-viewRate * dtClamped)
    st.viewPitchDisp = (st.viewPitchDisp or 0) + ((st.viewPitch or 0) - (st.viewPitchDisp or 0)) * kv
    st.viewYawDisp = (st.viewYawDisp or 0) + ((st.viewYaw or 0) - (st.viewYawDisp or 0)) * kv
    st.viewBackDisp = (st.viewBackDisp or 0) + ((st.viewBack or 0) - (st.viewBackDisp or 0)) * kv

    -- Smooth the replicated camera offset; the server state itself is still
    -- authoritative and used for bullet direction.
    local p = weapon.GetXrayRecoilP and weapon:GetXrayRecoilP() or 0
    local y = weapon.GetXrayRecoilY and weapon:GetXrayRecoilY() or 0
    local camRate = c.camSmooth or 30.0
    local kc = 1 - math.exp(-camRate * dtClamped)
    st.dispP = (st.dispP or 0) + (p - (st.dispP or 0)) * kc
    st.dispY = (st.dispY or 0) + (y - (st.dispY or 0)) * kc
    if math.abs(p) < 1e-4 and math.abs(st.dispP or 0) < 0.01 then st.dispP = 0 end
    if math.abs(y) < 1e-4 and math.abs(st.dispY or 0) < 0.01 then st.dispY = 0 end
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

-- Camera offset that is actually rendered this frame (smoothed on clients).
function Recoil.GetDisplayOffset(weapon)
    if not weapon then return 0, 0 end
    local st = weapon.XrayRecoil
    if CLIENT and st and st.dispP ~= nil then
        return st.dispP or 0, st.dispY or 0
    end
    local p = weapon.GetXrayRecoilP and weapon:GetXrayRecoilP() or 0
    local y = weapon.GetXrayRecoilY and weapon:GetXrayRecoilY() or 0
    return p, y
end

-- Current camera angles including the rendered recoil offset. Matches the
-- angles CalcView returns, so first-person effects and casings share the
-- rendered camera basis even while recoil is active.
function Recoil.GetCameraAngles(weapon, owner)
    local ang = owner:EyeAngles()
    if not weapon then return ang end
    local p, y = Recoil.GetDisplayOffset(weapon)
    return Angle(ang.p + p, ang.y + y, ang.r)
end

-- Returns visual viewmodel kick: pitchDeg (positive = muzzle up), yawDeg, backUnits.
function Recoil.GetViewKick(weapon)
    local st = weapon.XrayRecoil
    if not st then return 0, 0, 0 end
    return math.deg(st.viewPitchDisp or st.viewPitch or 0),
        math.deg(st.viewYawDisp or st.viewYaw or 0),
        st.viewBackDisp or st.viewBack or 0
end

if CLIENT then
    hook.Add('CalcView', 'XrayWeapons.Recoil', function(ply, pos, ang, fov)
        if ply ~= LocalPlayer() then return end
        local wep = ply:GetActiveWeapon()
        if not IsValid(wep) then return end
        local p, y = Recoil.GetDisplayOffset(wep)
        if math.abs(p) < 1e-4 and math.abs(y) < 1e-4 then return end
        return {
            origin = pos,
            angles = Angle(ang.p + p, ang.y + y, ang.r),
            fov = fov,
        }
    end)
end
