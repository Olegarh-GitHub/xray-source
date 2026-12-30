AddCSLuaFile()

SWEP.PrintName = "X-Ray Base"
SWEP.Author = "xray_weapons"
SWEP.Category = "X-Ray Weapons"
SWEP.Spawnable = false
SWEP.AdminOnly = false

SWEP.ViewModel = ""
SWEP.WorldModel = ""
SWEP.UseHands = false
SWEP.ViewModelFOV = 90
SWEP.ViewModelFlip = false
SWEP.BobScale = 0
SWEP.SwayScale = 0
SWEP.DrawCrosshair = false
SWEP.Slot = 2
SWEP.SlotPos = 1

SWEP.Primary = {
    ClipSize = 30,
    DefaultClip = 30,
    Ammo = "none",
    Automatic = false,
}
SWEP.Secondary = {
    ClipSize = -1,
    DefaultClip = -1,
    Ammo = "none",
    Automatic = false,
}

-- Every gameplay value lives in Config of the concrete SWEP.
SWEP.Config = {
    profile = "base",
    animProfile = "",
    soundProfile = "ak74",
    holdType = "ar2",

    rpm = 600,
    clipSize = 30,
    dispersionBaseDeg = 0.05,
    dispersionConditionFactor = 5.0,
    conditionShotDec = 0.0001,
    misfireProbability = 0.003,
    misfireConditionK = 0.05,

    hitPower = 1.0,
    baseDamage = 24,
    hitImpulse = 140,
    bulletSpeed = 900,
    fireDistance = 500,

    camDispersionDeg = 0.15,
    camDispersionIncDeg = 0.3,
    recoil = {
        maxAngleDeg = 5.0,
        relaxSpeedDeg = 15.0,
        maxAngleHorzDeg = 20.0,
        stepAngleHorzDeg = 1.1,
        dispersionFrac = 0.9,
    },
    inertion = { enabled = true },
    bobbing = {},

    zoom = { enabled = true },
    baseFov = 65,
    scopeZoomFactor = 50,
    ironFov = 60,
    zoomRotateTime = 0.2,
    -- Camera-space aim pose. offset is {right, up, forward} in metres relative
    -- to Config.viewmodel.offset; pitch/yaw/roll are degrees applied around the
    -- camera axes (positive pitch raises the muzzle).
    zoomPose = {
        offset = { -0.1144, 0.0168, -0.115 },
        pitchDeg = 0,
        yawDeg = 0,
        rollDeg = 0,
    },

    viewmodel = {
        offset = { 0, 0, 0.1 }, -- camera-space {right, up, forward} in metres
        angles = { 0, 0, 0 }, -- extra camera-space pitch/yaw/roll in degrees
    },

    -- Third-person world model. On the OLR player skeleton the transform is
    -- computed each frame from the finger bones exactly like X-Ray
    -- CWeapon::UpdateXForm(): weapon_bone0 = bip01_r_finger1,
    -- weapon_bone1 = bip01_l_finger1, weapon_bone2 = bip01_r_finger11 (used
    -- while reloading/jammed or for a one-handed weapon). The attachment
    -- fallback is used for non-OLR player models. offset follows the OLR
    -- `position` vector in X-Ray model axes (X left, Y up, Z forward), metres.
    worldmodel = {
        handBone = "bip01_r_finger1",
        supportBone = "bip01_l_finger1",
        reloadBone = "bip01_r_finger11",
        attachment = "anim_attachment_RH",
        bone = "ValveBiped.Bip01_R_Hand",
        offset = { 0, 0, 0 },
        angles = { 0, 0, 0 },
    },

    defaultAttachments = 0,
    attachments = {
        scope = true,
        silencer = true,
        launcher = true,
    },
    silencer = {
        hitPower = 0.39,
        hitImpulse = 14,
        fireDistance = 250,
        bulletSpeed = 600,
    },
    silencerLight = { range = 0.01, color = { 0.6, 0.5, 0.3 }, time = 0.06 },
    light = { range = 5, color = { 0.6, 0.5, 0.3 }, time = 0.06 },

    modes = { "single", "auto" },
    defaultMode = 1,
    ammoTypes = { "5.45x39_fmj", "5.45x39_ap" },
    defaultAmmo = 1,
    startingReserveAmmo = 90,

    animations = {
        draw = "draw_wo_gl",
        drawGL = "draw_w_gl",
        drawGrenade = "draw_grenade_mode",
        holster = "holster_wo_gl",
        holsterGL = "holster_w_gl",
        holsterGrenade = "holster_grenade_mode",
        idle = "idle",
        idleAim = "idle_aim",
        idleGL = "idle_w_gl",
        idleGLAim = "idle_w_gl_aim",
        idleGrenade = "idle_grenade",
        idleGrenadeAim = "idle_g_aim",
        idleSprint = "idle_sprint",
        reload = "reload",
        reloadGL = "reload_w_gl",
        reloadGrenade = "reload_grenade",
        shoot = "shoot",
        shootGL = "shoot_w_gl",
        shootGrenade = "shoot_grenade",
        switchOn = "switch_grenade",
        switchOff = "switch_grenade_off",
    },

    sounds = {},
}

-- These indices are only fallbacks for models whose bodygroup names cannot be
-- queried; both compiled models number bodygroups from 0.
local BASE_BODYGROUPS = { scope = 0, silencer = 1, launcher = 2, grenade = 3 }
local WORLD_BODYGROUPS = { launcher = 0, scope = 1, silencer = 2, magazine = 3 }

function SWEP:SetupDataTables()
    self:NetworkVar("Int", 0, "XrayState")
    self:NetworkVar("Int", 1, "XrayAttach")
    self:NetworkVar("Int", 2, "XrayMode")
    self:NetworkVar("Int", 3, "XrayAmmoType")
    self:NetworkVar("Int", 4, "XrayGrenades")
    self:NetworkVar("Int", 5, "XrayShotSeq")
    self:NetworkVar("Int", 6, "XrayLoadedAmmo")
    self:NetworkVar("Float", 0, "XrayCondition")
    self:NetworkVar("Float", 1, "XrayRecoilP")
    self:NetworkVar("Float", 2, "XrayRecoilY")
    self:NetworkVar("Bool", 0, "XrayJammed")
end

function SWEP:GetCfg(key, default)
    local cfg = self.Config or {}
    local v = cfg[key]
    if v == nil then return default end
    return v
end

function SWEP:GetStateId()
    local id = self:GetXrayState()
    if not id or id == 0 then return XRAY_WEAPONS.State.Idle end
    return id
end

function SWEP:GetStateName()
    return XRAY_WEAPONS.StateById(self:GetStateId())
end

function SWEP:GetAttachmentMask()
    return self:GetXrayAttach() or 0
end

-- Selected ammo type: what the next reload (from an empty magazine) loads.
function SWEP:GetAmmoDef()
    local list = self.Config.ammoTypes or {}
    local idx = self:GetXrayAmmoType() or 1
    local key = list[idx] or list[1]
    return XRAY_WEAPONS.AmmoDefs[key], key
end

-- Loaded ammo type: what is actually chambered in the current magazine.
function SWEP:GetLoadedAmmoDef()
    local list = self.Config.ammoTypes or {}
    local idx = self:GetXrayLoadedAmmo() or self:GetXrayAmmoType() or 1
    local key = list[idx] or list[1]
    return XRAY_WEAPONS.AmmoDefs[key], key
end

function SWEP:GetSound(key)
    return XRAY_WEAPONS.ResolveSound(self.Config, key) or ""
end

function SWEP:EmitWeaponSound(key, volume, pitch)
    local path = self:GetSound(key)
    if not path or path == "" then return end
    self:EmitSound(path, 85, pitch or math.Rand(98, 102), volume or 1.0, CHAN_WEAPON)
end

function SWEP:Initialize()
    self:SetHoldType(self.Config.holdType or "ar2")
    self.XrayLocalState = nil
    self.XrayLastNetState = nil
    self.XrayCurrentSeq = nil
    self.XrayIdleResumeAt = 0
    if SERVER then
        self:SetXrayState(XRAY_WEAPONS.State.Idle)
        self:SetXrayAttach(self.Config.defaultAttachments or 0)
        self:SetXrayMode(self.Config.defaultMode or 1)
        self:SetXrayAmmoType(self.Config.defaultAmmo or 1)
        self:SetXrayLoadedAmmo(self.Config.defaultAmmo or 1)
        self:SetXrayGrenades(0)
        self.XrayServerAimFactor = 0
        self:SetXrayCondition(1.0)
        self:SetXrayJammed(false)
        self:SetXrayShotSeq(0)
        self.XrayTriggerDown = false
        self.XrayPressConsumed = false
        local clip = self.Primary.ClipSize or self.Config.clipSize or 30
        if self:Clip1() <= 0 then self:SetClip1(clip) end
    end
    if CLIENT then
        self.XrayAimFactor = 0
        self.XrayWantAim = false
        self.XrayInertionLastDir = nil
        self.XrayBobTime = 0
        self.XrayBobReminder = 0
        self.XrayLastAppliedFOV = nil
        self.XrayLastShotSeqSeen = 0
        self.XrayHintStart = CurTime()
        XRAY_WEAPONS.Client.Recoil.Reset(self)
    end
end

function SWEP:Equip(owner)
    if not SERVER or not IsValid(owner) then return end
    -- Starting supply is granted once per player entity and weapon class;
    -- dropping and picking the same weapon up again must not create ammo.
    owner.XraySupplyGiven = owner.XraySupplyGiven or {}
    local key = self:GetClass()
    if owner.XraySupplyGiven[key] then return end
    owner.XraySupplyGiven[key] = true
    if self.Primary.Ammo then
        local reserve = self.Config.startingReserveAmmo or 90
        if reserve > 0 and owner:GetAmmoCount(self.Primary.Ammo) == 0 then
            owner:GiveAmmo(reserve, self.Primary.Ammo)
        end
    end
    local extra = self.Config.startingAmmo
    if type(extra) == 'table' then
        for ammoType, amount in pairs(extra) do
            if (amount or 0) > 0 and owner:GetAmmoCount(ammoType) == 0 then
                owner:GiveAmmo(amount, ammoType)
            end
        end
    end
    local startG = self.Config.startingGrenades or 0
    if startG > 0 and XRAY_WEAPONS.GetGrenadeReserve(owner) == 0 then
        XRAY_WEAPONS.AddGrenadeReserve(owner, startG)
    end
    hook.Run('XrayWeaponEquipped', self, owner)
end

function SWEP:Deploy()
    if CLIENT then
        -- Keep the current FOV; Scope.Update applies baseFov in the same frame.
        XRAY_WEAPONS.Client.Scope.Reset(self, self:GetOwner(), false)
        self.XrayLastNetState = nil
        self.XrayHintStart = CurTime()
    end
    if SERVER then
        local seq = self:SelectAnim('draw')
        local dur = XRAY_WEAPONS.AnimDuration(self.Config.animProfile, seq, 0.4)
        self:SetState('Showing', dur)
    end
    return true
end

-- Cancel pending state timers and trigger latches. Used when the weapon stops
-- being the active held weapon (holster/drop/owner change/owner death/remove).
function SWEP:CancelStateTimers()
    self.XrayStateToken = (self.XrayStateToken or 0) + 1
    self.XrayStateEnd = nil
    self.XrayReloadAmmoType = nil
    self.XrayTriggerDown = false
    self.XrayPressConsumed = false
    self.XrayReloadConsumed = false
    self.XrayReloadSendLock = false
end

function SWEP:Holster(nextWep)
    if CLIENT then
        XRAY_WEAPONS.Client.Scope.Reset(self, self:GetOwner(), true)
        XRAY_WEAPONS.Client.Recoil.Reset(self, self:GetOwner(), true)
        self.XrayWantAim = false
    end
    if SERVER then
        hook.Run('XrayWeaponHolstered', self, self:GetOwner())
        self:CancelStateTimers()
        if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then
            self:SetState('Idle')
        end
        if XRAY_WEAPONS.Recoil then XRAY_WEAPONS.Recoil.Reset(self, self:GetOwner(), true) end
        self:EmitWeaponSound('holster', 0.8)
    end
    return true
end

function SWEP:OnRemove()
    if SERVER then
        self:CancelStateTimers()
        if XRAY_WEAPONS.Recoil then XRAY_WEAPONS.Recoil.Reset(self, self:GetOwner(), true) end
    end
    if CLIENT then
        XRAY_WEAPONS.Client.Scope.Reset(self, self:GetOwner(), true)
        XRAY_WEAPONS.Client.Recoil.Reset(self, self:GetOwner(), true)
    end
end

function SWEP:OnDrop()
    if SERVER then
        hook.Run('XrayWeaponDropped', self, self:GetOwner())
        self:CancelStateTimers()
    end
end

function SWEP:OwnerChanged()
    if SERVER then
        self:CancelStateTimers()
        if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then
            self:SetState('Idle')
        end
    end
end

function SWEP:OnXrayOwnerDied()
    if not SERVER then return end
    self:CancelStateTimers()
    if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then
        self:SetState('Idle')
    end
end

function SWEP:SetState(name, duration)
    local id = XRAY_WEAPONS.StateId(name)
    self.XrayLocalState = id
    if SERVER then
        local prev = self:GetXrayState()
        if prev ~= id then
            self:SetXrayState(id)
            hook.Run('XrayWeaponStateChanged', self, XRAY_WEAPONS.StateById(prev), name)
        end
        local animKey
        local St = XRAY_WEAPONS.State
        if id == St.Showing then animKey = 'draw'
        elseif id == St.Hiding then animKey = 'holster'
        elseif id == St.Reload or id == St.GrenadeReload then animKey = 'reload'
        elseif id == St.SwitchingMode then animKey = 'switch'
        elseif id == St.Fire or id == St.GrenadeFire then animKey = 'shoot'
        elseif id == St.Idle then animKey = 'idle'
        end
        if animKey then self:PlayAnimKey(animKey) end
        self.XrayStateToken = (self.XrayStateToken or 0) + 1
        local token = self.XrayStateToken
        self.XrayStateEnd = (duration and duration > 0) and (CurTime() + duration) or nil
        if duration and duration > 0 then
            timer.Simple(duration, function()
                if not IsValid(self) or self.XrayStateToken ~= token then return end
                if self:GetXrayState() ~= id then return end
                local owner = self:GetOwner()
                if not IsValid(owner) then return end
                if owner:IsPlayer() and not owner:Alive() then return end
                self:OnStateFinished(XRAY_WEAPONS.StateById(id))
            end)
        end
    end
    return id
end

function SWEP:OnStateFinished(stateName)
    if stateName == 'Showing' or stateName == 'Hiding' or stateName == 'SwitchingMode'
        or stateName == 'Fire' or stateName == 'Misfire' or stateName == 'Empty'
        or stateName == 'GrenadeFire' then
        if self:GetXrayJammed() and stateName == 'Misfire' then
            self:SetState('Idle')
        else
            self:SetState('Idle')
        end
    end
end

function SWEP:CanFire()
    if not IsValid(self:GetOwner()) then return false end
    if self:GetNextPrimaryFire() > CurTime() then return false end
    if self:GetXrayJammed() then return false end
    local id = self:GetStateId()
    if XRAY_WEAPONS.FireBlocked[id] then return false end
    return true
end

function SWEP:CanAim()
    local id = self:GetStateId()
    return self.Config.zoom and self.Config.zoom.enabled ~= false and
        (id == XRAY_WEAPONS.State.Idle or id == XRAY_WEAPONS.State.Fire)
end

function SWEP:IsGrenadeMode()
    local modes = self.Config.modes or {}
    return modes[self:GetXrayMode() or 1] == 'grenade'
end

function SWEP:IsAutomaticMode()
    local modes = self.Config.modes or {}
    local m = modes[self:GetXrayMode() or 1]
    return m == 'auto'
end

function SWEP:SelectAnim(key)
    local a = self.Config.animations or {}
    local gl = XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), 'launcher')
    local gmode = self:IsGrenadeMode()
    local aiming = (self.XrayAimFactor or 0) > 0.5
    if key == 'idle' then
        if gmode then
            if aiming then return a.idleGrenadeAim or a.idleGrenade or a.idle end
            return a.idleGrenade or a.idle
        end
        if gl then
            if aiming then return a.idleGLAim or a.idleGL or a.idle end
            return a.idleGL or a.idle
        end
        if aiming then return a.idleAim or a.idle end
        return a.idle
    elseif key == 'draw' then
        if gmode then return a.drawGrenade or a.draw end
        if gl then return a.drawGL or a.draw end
        return a.draw
    elseif key == 'holster' then
        if gmode then return a.holsterGrenade or a.holster end
        if gl then return a.holsterGL or a.holster end
        return a.holster
    elseif key == 'reload' then
        if gmode then return a.reloadGrenade or a.reload end
        if gl then return a.reloadGL or a.reload end
        return a.reload
    elseif key == 'shoot' then
        if gmode then return a.shootGrenade or a.shoot end
        if gl then return a.shootGL or a.shoot end
        return a.shoot
    elseif key == 'switch' then
        if gmode then return a.switchOn or a.switchOff else return a.switchOff or a.switchOn end
    end
    return a[key]
end

function SWEP:PlaySeq(seq, rateOverride)
    if not seq or seq == '' then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local vm = owner:GetViewModel()
    if not IsValid(vm) then return end
    local idx = vm:LookupSequence(seq)
    -- GMod returns -1 for a missing sequence; index 0 is valid
    -- (wpn_ak74_hud.mdl uses it for draw_grenade_mode).
    if idx == nil or idx < 0 then return end
    local info = XRAY_WEAPONS.Anim(self.Config.animProfile, seq)
    -- Server-driven: the engine only advances viewmodel animation timing when
    -- the sequence is sent from the server (same path as weapon_fists.lua).
    if SERVER then
        vm:SendViewModelMatchingSequence(idx)
        vm:SetPlaybackRate(rateOverride or (info and info.speed) or 1)
    end
    self.XrayCurrentSeq = seq
    self.XrayCurrentInfo = info
end

function SWEP:PlayAnimKey(key)
    local seq = self:SelectAnim(key)
    if not seq then return end
    self:PlaySeq(seq)
    local info = self.XrayCurrentInfo
    if info and not info.loop then
        self.XrayIdleResumeAt = CurTime() + info.duration
    end
end

function SWEP:OnNetStateChanged(id)
    if not CLIENT then return end
    local S = XRAY_WEAPONS.State
    if id == S.Idle then
        self.XrayLocalState = S.Idle
    elseif id == S.Showing then
        self.XrayLocalState = S.Showing
    elseif id == S.Hiding then
        self.XrayLocalState = S.Hiding
    elseif id == S.Reload then
        self.XrayLocalState = S.Reload
    elseif id == S.GrenadeReload then
        self.XrayLocalState = S.GrenadeReload
    elseif id == S.SwitchingMode then
        self.XrayLocalState = S.SwitchingMode
    elseif id == S.Fire then
        -- Each shot is driven by the XrayShotSeq counter, not by the state
        -- transition (auto fire stays in Fire across multiple rounds).
        self.XrayLocalState = S.Fire
    elseif id == S.Misfire then
        self.XrayLocalState = S.Misfire
    elseif id == S.Empty then
        self.XrayLocalState = S.Empty
    elseif id == S.GrenadeFire then
        self.XrayLocalState = S.GrenadeFire
    end
end

local function findBodygroup(ent, name, fallback)
    if not IsValid(ent) then return nil end
    ent.XrayBodygroupCache = ent.XrayBodygroupCache or {}
    if ent.XrayBodygroupCache[name] then return ent.XrayBodygroupCache[name] end
    local idx
    local ok, n = pcall(function() return ent:GetNumBodyGroups() end)
    if ok and type(n) == 'number' and n > 0 then
        for i = 0, n - 1 do
            local ok2, nm = pcall(function() return ent:GetBodygroupName(i) end)
            if ok2 and nm and string.lower(nm) == name then
                idx = i
                -- Do not cache an unresolved name: the model may not be ready
                -- yet during the first Think/DrawWorldModel after a weapon swap.
                ent.XrayBodygroupCache[name] = idx
                return idx
            end
        end
    end
    return fallback
end

function SWEP:SetModelBodygroup(ent, table_, name, value)
    local idx = findBodygroup(ent, name, table_[name])
    if not idx then return false end
    local ok = pcall(function() ent:SetBodygroup(idx, value) end)
    return ok
end

function SWEP:UpdateClientBodygroups()
    if not CLIENT then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local mask = self:GetAttachmentMask()
    local grenades = self:GetXrayGrenades() or 0
    local stateId = self:GetStateId()
    -- OLR CWeaponMagazinedWGrenade::OnStateSwitch:
    -- UpdateGrenadeVisibility(!!iAmmoElapsed || S == eReload) — the VOG
    -- geometry is also shown while the launcher (or magazine) is being
    -- reloaded, so the reload_grenade animation has a grenade to insert.
    local showGrenade = grenades > 0
        or stateId == XRAY_WEAPONS.State.GrenadeReload
        or stateId == XRAY_WEAPONS.State.Reload
    local vm = owner:GetViewModel()
    if not IsValid(vm) then return end
    if self.XrayLastBodygroupMask == mask
        and self.XrayLastBodygroupGrenades == grenades
        and self.XrayLastBodygroupGrenadeShown == showGrenade
        and self.XrayLastBodygroupViewModel == vm then
        return
    end

    local bgs = XRAY_WEAPONS.HudBodygroups(mask, showGrenade)
    local allOk = true
    for name, val in pairs(bgs) do
        if not self:SetModelBodygroup(vm, BASE_BODYGROUPS, name, val) then
            allOk = false
        end
    end
    if allOk then
        self.XrayLastBodygroupMask = mask
        self.XrayLastBodygroupGrenades = grenades
        self.XrayLastBodygroupGrenadeShown = showGrenade
        self.XrayLastBodygroupViewModel = vm
    end
end

function SWEP:UpdateWorldBodygroups(force)
    local mask = self:GetAttachmentMask()
    local model = self:GetModel()
    if not force and self.XrayLastWorldMask == mask
        and self.XrayLastWorldModel == model then
        return
    end
    local wb = {
        scope = XRAY_WEAPONS.HasAttachment(mask, 'scope') and 1 or 0,
        silencer = XRAY_WEAPONS.HasAttachment(mask, 'silencer') and 1 or 0,
        launcher = XRAY_WEAPONS.HasAttachment(mask, 'launcher') and 1 or 0,
        magazine = 0,
    }
    local allOk = true
    for name, val in pairs(wb) do
        if not self:SetModelBodygroup(self, WORLD_BODYGROUPS, name, val) then
            allOk = false
        end
    end
    if allOk then
        self.XrayLastWorldMask = mask
        self.XrayLastWorldModel = model
    end
end

-- Build the viewmodel entity angle from rotations around the camera axes.
-- The compiled HUD model's local axes are +X right, +Y forward, +Z up, while
-- the entity transform maps local +X to Forward, local +Y to Left (-Right) and
-- local +Z to Up. Converting a camera-space rotation into those entity axes
-- avoids the roll that plain `eyeAngles + Angle(...)` produces when the
-- camera pitches (Euler order is Rz*Ry*Rx, so adding to pitch after a -90 yaw
-- rotates the model around the camera forward axis instead of the right axis).
local function viewAnglesFromCamera(camAng, pitchDeg, yawDeg, rollDeg)
    local p, y, r = math.rad(pitchDeg or 0), math.rad(yawDeg or 0), math.rad(rollDeg or 0)
    local cp, sp = math.cos(p), math.sin(p)
    local cy, sy = math.cos(y), math.sin(y)
    local cr, sr = math.cos(r), math.sin(r)
    -- Q = Rz(yaw) * Rx(pitch) * Ry(roll) in the camera basis (right, forward, up).
    local q11 = cy * cr - sy * sp * sr
    local q21 = sy * cr + cy * sp * sr
    local q31 = -cp * sr
    local q12 = -sy * cp
    local q22 = cy * cp
    local q32 = sp
    local q13 = cy * sr + sy * sp * cr
    local q23 = sy * sr - cy * sp * cr
    local q33 = cp * cr

    local R, F, U = camAng:Right(), camAng:Forward(), camAng:Up()
    -- Images of the model local axes in world space.
    local wx = R * q11 + F * q21 + U * q31 -- local +X (right)
    local wy = R * q12 + F * q22 + U * q32 -- local +Y (forward)
    local wz = R * q13 + F * q23 + U * q33 -- local +Z (up)

    -- Extract Source entity angles: Forward=wx, Left=wy (-Right), Up=wz.
    local pitch = math.deg(math.asin(XRAY_WEAPONS.Clamp(-wx.z, -1, 1)))
    local yaw = math.deg(math.atan2(wx.y, wx.x))
    local roll = math.deg(math.atan2(wy.z, wz.z))
    return Angle(pitch, yaw, roll)
end
XRAY_WEAPONS.ViewAnglesFromCamera = XRAY_WEAPONS.ViewAnglesFromCamera or viewAnglesFromCamera

function SWEP:ComputeViewModelTransform(basePos, baseAng, dt)
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return basePos, baseAng end
    dt = dt or 0
    local R, F, U = baseAng:Right(), baseAng:Forward(), baseAng:Up()

    local iner = Vector(0, 0, 0)
    local bobPos, bobAng = Vector(0, 0, 0), Angle(0, 0, 0)
    if dt > 0 then
        iner = XRAY_WEAPONS.Client.Inertion.Update(self, owner, dt)
        bobPos, bobAng = XRAY_WEAPONS.Client.Bobbing.Update(self, owner, dt)
    end
    local zoomPos, zoomAng = XRAY_WEAPONS.Client.Scope.GetViewPose(self)
    local kickPitch, kickYaw, kickBack = XRAY_WEAPONS.Client.Recoil.GetViewKick(self)

    local vmcfg = self.Config.viewmodel or {}
    local base = vmcfg.offset or { 0, 0, 0.1 }
    local ba = vmcfg.angles or { 0, 0, 0 }
    local units = XRAY_WEAPONS.UnitsPerMetre
    local S = XRAY_WEAPONS.Client.Settings
    local offsetR = S and S.Value('vm_offset_r', base[1] or 0) or (base[1] or 0)
    local offsetU = S and S.Value('vm_offset_u', base[2] or 0) or (base[2] or 0)
    local offsetF = S and S.Value('vm_offset_f', base[3] or 0) or (base[3] or 0)
    local angleP = S and S.Value('vm_angle_p', ba[1] or 0) or (ba[1] or 0)
    local angleY = S and S.Value('vm_angle_y', ba[2] or 0) or (ba[2] or 0)
    local angleR = S and S.Value('vm_angle_r', ba[3] or 0) or (ba[3] or 0)

    local offR = offsetR * units + iner.x + bobPos.x + zoomPos.x
    local offU = offsetU * units + iner.y + bobPos.y + zoomPos.y
    local offF = offsetF * units + iner.z + bobPos.z + zoomPos.z - kickBack
    local outPos = basePos + R * offR + U * offU + F * offF

    local pitch = angleP + (bobAng.p or 0) + (zoomAng.p or 0) + kickPitch
    local yaw = angleY + (bobAng.y or 0) + (zoomAng.y or 0) + kickYaw
    local roll = angleR + (bobAng.r or 0) + (zoomAng.r or 0)
    local outAng = viewAnglesFromCamera(baseAng, pitch, yaw, roll)
    return outPos, outAng
end

function SWEP:GetViewModelPosition(pos, ang)
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return pos, ang end
    local outPos, outAng = self:ComputeViewModelTransform(pos, ang, FrameTime())
    self.XrayVMPos, self.XrayVMAng = outPos, outAng
    return outPos, outAng
end

-- World transform of the rendered first-person viewmodel. In singleplayer
-- owner:GetViewModel() stays at the map origin and its bones are in model
-- space, so effects must apply this transform themselves.
function SWEP:GetViewmodelWorldTransform()
    local owner = self:GetOwner()
    if IsValid(owner) and owner:IsPlayer() then
        -- Recompute with the current eye angles and recoil state. The cached
        -- render pose lags by a frame and, mid-burst, misses the shot's view
        -- kick, which visibly displaces world-space muzzle effects.
        local ang = owner:EyeAngles()
        local R = XRAY_WEAPONS.Recoil
        if CLIENT and R and R.GetCameraAngles then
            ang = R.GetCameraAngles(self, owner)
        end
        return self:ComputeViewModelTransform(owner:EyePos(), ang, 0)
    end
    return self.XrayVMPos, self.XrayVMAng
end

-- Scoped viewmodel suppression is handled in cl_scope.lua via SetNoDraw on
-- the player's viewmodel entity.

-- Visual bullet tracer origin for the local viewmodel. Source normally starts
-- tracers from the entity's first attachment (wrong for a HUD viewmodel), so
-- override it with the rendered barrel muzzle.
function SWEP:GetTracerOrigin()
    local owner = self:GetOwner()
    if not IsValid(owner) then return Vector(0, 0, 0) end
    if not CLIENT or not owner:IsPlayer() then return owner:GetShootPos() end
    local vpos, vang = self:GetViewmodelWorldTransform()
    if not vpos or not vang then return owner:GetShootPos() end
    local ammoDef = self:GetLoadedAmmoDef()
    local stats = XRAY_WEAPONS.EffectiveStats(self.Config, self:GetAttachmentMask(), ammoDef)
    local lx, ly, lz = XRAY_WEAPONS.GetRifleMuzzleLocal(self, stats, self.XrayAimFactor or 0)
    local R, F, U = vang:Right(), vang:Forward(), vang:Up()
    -- Same local->world mapping as cl_effects.localToWorld.
    return vpos + F * lx - R * ly + U * lz
end

local function cross3(a, b)
    return Vector(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x)
end

local function normalize3(v, fallback)
    local len = v:Length()
    if len <= 1e-6 then return fallback end
    return v / len
end

-- Rotate a Source-axis basis (forward, left, up) by a local pitch/yaw/roll.
-- This is used for both the X-Ray finger-bone frame and the legacy attachment
-- fallback. The local axes follow Source: +X forward, +Y left, +Z up.
local function rotateBasis(F, L, U, pitchDeg, yawDeg, rollDeg)
    local p, y, r = math.rad(pitchDeg or 0), math.rad(yawDeg or 0), math.rad(rollDeg or 0)
    local cp, sp = math.cos(p), math.sin(p)
    local cy, sy = math.cos(y), math.sin(y)
    local cr, sr = math.cos(r), math.sin(r)

    local function rotateLocal(x, y0, z)
        -- Source QAngle order: Rz(yaw) * Ry(pitch) * Rx(roll).
        local y1 = y0 * cr - z * sr
        local z1 = y0 * sr + z * cr
        local x2 = x * cp + z1 * sp
        local z2 = -x * sp + z1 * cp
        local x3 = x2 * cy - y1 * sy
        local y3 = x2 * sy + y1 * cy
        return x3, y3, z2
    end

    local fx, fy, fz = rotateLocal(1, 0, 0)
    local lx, ly, lz = rotateLocal(0, 1, 0)
    local ux, uy, uz = rotateLocal(0, 0, 1)
    return F * fx + L * fy + U * fz,
        F * lx + L * ly + U * lz,
        F * ux + L * uy + U * uz
end

local function basisAngles(F, L, U)
    local pitch = math.deg(math.asin(math.Clamp(-F.z, -1, 1)))
    local yaw = math.deg(math.atan2(F.y, F.x))
    local roll = math.deg(math.atan2(L.z, U.z))
    return Angle(pitch, yaw, roll)
end

local function basisWithLocalAngles(F, L, U, pitchDeg, yawDeg, rollDeg)
    local oF, oL, oU = rotateBasis(F, L, U, pitchDeg, yawDeg, rollDeg)
    return basisAngles(oF, oL, oU)
end

-- Legacy attachment-frame conversion (used for non-OLR player models).
local function worldAnglesFromAttachment(attAng, pitchDeg, yawDeg, rollDeg)
    local F = attAng:Forward()
    local R = attAng:Right()
    local L = Vector(-R.x, -R.y, -R.z)
    local U = attAng:Up()
    return basisWithLocalAngles(F, L, U, pitchDeg, yawDeg, rollDeg)
end
XRAY_WEAPONS.WorldAnglesFromAttachment = worldAnglesFromAttachment

local function boneTransform(owner, boneName)
    if not boneName or not owner.LookupBone or not owner.GetBonePosition then return nil end
    local idx = owner:LookupBone(boneName)
    if not idx then return nil end
    local pos, ang = owner:GetBonePosition(idx)
    if not pos then return nil end
    return pos, ang
end

local function supportBoneFor(weapon, owner, cfg)
    local state = weapon.GetStateName and weapon:GetStateName() or ''
    local oneHand = cfg.handDependence == '1hand'
    local dead = owner.Alive and owner:IsPlayer() and not owner:Alive()
    if oneHand or dead or state == 'Reload' or state == 'GrenadeReload'
        or state == 'Misfire' then
        return cfg.reloadBone or 'bip01_r_finger11'
    end
    return cfg.supportBone or 'bip01_l_finger1'
end

-- World-space transform of the held world model.
--
-- For the OLR actor skeleton this mirrors X-Ray CWeapon::UpdateXForm():
--   D = normalize(left_finger1 - right_finger1)
--   R = normalize(right_finger1.localY x D)
--   N = normalize(D x R)
--   XFORM = basis(R, N, D, right_finger1) * offset
-- The right finger1 bone is actor.ltx weapon_bone0; the support bone is
-- weapon_bone1 (reload/jam/one-hand fallback is weapon_bone2). This computes
-- the frame from the current animation instead of a baked attachment, so the
-- weapon follows hands in standing, running and crouch and cannot turn right
-- because of a hand roll. Config.worldmodel.offset is the OLR `position`
-- vector in X-Ray model axes (X left, Y up, Z forward), in metres.
-- For other player models the legacy anim_attachment_RH path remains.
function SWEP:GetWorldModelTransform(owner)
    if not IsValid(owner) then return nil end
    local cfg = self.Config.worldmodel or {}
    local baseOff = cfg.offset or { 0, 0, 0 }
    local baseAng = cfg.angles or { 0, 0, 0 }
    local S = CLIENT and XRAY_WEAPONS.Client and XRAY_WEAPONS.Client.Settings or nil
    local offX = S and S.Value('wm_offset_r', baseOff[1] or 0) or (baseOff[1] or 0)
    local offY = S and S.Value('wm_offset_u', baseOff[2] or 0) or (baseOff[2] or 0)
    local offZ = S and S.Value('wm_offset_f', baseOff[3] or 0) or (baseOff[3] or 0)
    local angP = S and S.Value('wm_angle_p', baseAng[1] or 0) or (baseAng[1] or 0)
    local angY = S and S.Value('wm_angle_y', baseAng[2] or 0) or (baseAng[2] or 0)
    local angR = S and S.Value('wm_angle_r', baseAng[3] or 0) or (baseAng[3] or 0)
    local units = XRAY_WEAPONS.UnitsPerMetre

    local handBone = cfg.handBone or 'bip01_r_finger1'
    local rPos, rAng = boneTransform(owner, handBone)
    if rPos and rAng then
        local stateName = self.GetStateName and self:GetStateName() or ''
        local oneHand = cfg.handDependence == '1hand'
        local dead = owner.Alive and owner:IsPlayer() and not owner:Alive()
        if oneHand or dead or stateName == 'Reload' or stateName == 'GrenadeReload'
            or stateName == 'Misfire' then
            -- During reload/jam X-Ray falls back to weapon_bone2; in our
            -- skeleton bip01_r_finger11 is on the same hand as weapon_bone0,
            -- so the two-bone direction becomes extremely short and flips as
            -- the fingers move. Use the entity frame as X-Ray does when the
            -- finger vector degenerates, keeping the weapon upright in hand.
            local eAng = owner.GetAngles and owner:GetAngles() or Angle(0, 0, 0)
            local F = eAng:Forward()
            local L = -eAng:Right()
            local U = eAng:Up()
            local outAng = basisWithLocalAngles(F, L, U, angP, angY, angR)
            local outPos = rPos
                + L * (offX * units)
                + U * (offY * units)
                + F * (offZ * units)
            return outPos, outAng
        end
        local supportPos = boneTransform(owner, supportBoneFor(self, owner, cfg))
        if not supportPos then
            supportPos = boneTransform(owner, cfg.reloadBone or 'bip01_r_finger11')
        end
        if supportPos then
            local D = normalize3(supportPos - rPos, nil)
            if D then
                local right = rAng:Right() or Vector(0, -1, 0)
                -- X-Ray mR.j is the right-hand bone's local +Y (Source left).
                local boneLeft = Vector(-right.x, -right.y, -right.z)
                local R = normalize3(cross3(boneLeft, D), nil)
                if R then
                    local N = normalize3(cross3(D, R), Vector(0, 0, 1))
                    local outAng = basisWithLocalAngles(D, R, N, angP, angY, angR)
                    -- position uses the attached weapon axes, as in m_Offset.
                    local outPos = rPos
                        + R * (offX * units)
                        + N * (offY * units)
                        + D * (offZ * units)
                    return outPos, outAng
                end
            end
        end
    end

    -- Legacy fallback for non-stalker player models or before bones exist.
    local pos, attAng
    local att = owner:LookupAttachment(cfg.attachment or "anim_attachment_RH")
    if att and att > 0 then
        local data = owner:GetAttachment(att)
        if data then
            pos, attAng = data.Pos, data.Ang
        end
    end
    if not pos then
        pos, attAng = boneTransform(owner, cfg.bone or "ValveBiped.Bip01_R_Hand")
    end
    if not pos or not attAng then return nil end

    local outPos = pos
        + attAng:Right() * (offX * units)
        + attAng:Up() * (offY * units)
        + attAng:Forward() * (offZ * units)
    local outAng = worldAnglesFromAttachment(attAng, angP, angY, angR)
    return outPos, outAng
end

function SWEP:DrawWorldModel(flags)
    local owner = self:GetOwner()
    -- For the local player the hand-attached world model sits at the camera
    -- and fills the view (especially with the scope FOV); let the engine's
    -- normal first-person rules hide it unless third person is active, and
    -- always hide it while the optical overlay is active.
    if CLIENT and IsValid(owner) and owner == LocalPlayer()
        and (self.XrayScopeActive or not owner:ShouldDrawLocalPlayer()) then
        return
    end
    local pos, ang
    if IsValid(owner) then
        pos, ang = self:GetWorldModelTransform(owner)
    end
    -- Keep world bodygroups synchronized even when the weapon is drawn before
    -- its first Think (for example immediately after equip or model change).
    if CLIENT then self:UpdateWorldBodygroups() end
    if pos then
        self:SetRenderOrigin(pos)
        self:SetRenderAngles(ang)
    else
        -- Dropped / world pickup: clear the override left by the held state so
        -- the model renders at the entity's own origin.
        self:SetRenderOrigin()
        self:SetRenderAngles()
    end
    self:DrawModel(flags)
end

function SWEP:DrawWorldModelTranslucent(flags)
    self:DrawWorldModel(flags)
end

function SWEP:DrawHUD()
    if not CLIENT then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    -- Scope overlay / iron-sight crosshair. Ammo and fire mode use the
    -- gamemode's standard HUD (no duplicate custom panel).
    XRAY_WEAPONS.Client.Scope.DrawHUD(self, owner)
    local S = XRAY_WEAPONS.Client.Settings
    local hintTime = S and S.Value('hud_hint_time', 9) or 9
    local hintStart = self.XrayHintStart or 0
    if hintTime > 0 and CurTime() - hintStart < hintTime and self.Config.hint then
        draw.SimpleText(self.Config.hint, 'DermaDefault', 24, ScrH() - 28,
            Color(255, 255, 255, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end
end

function SWEP:Think()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    local S = XRAY_WEAPONS.State
    local dt = FrameTime()

    if CLIENT then
        if owner:IsPlayer() then
            self.XrayWantAim = self:CanAim() and owner:KeyDown(IN_ATTACK2) or false
            self.XrayDebugState = self:GetStateName()
            XRAY_WEAPONS.Client.Scope.Update(self, owner, dt)
            XRAY_WEAPONS.Client.Recoil.Apply(self, owner, dt)
        end
        local netState = self:GetStateId()
        if self.XrayLastNetState ~= netState then
            self.XrayLastNetState = netState
            self:OnNetStateChanged(netState)
        end
        local shotSeq = self:GetXrayShotSeq() or 0
        if self.XrayLastShotSeqSeen == nil then
            self.XrayLastShotSeqSeen = shotSeq
        elseif shotSeq ~= self.XrayLastShotSeqSeen then
            local delta = shotSeq - self.XrayLastShotSeqSeen
            self.XrayLastShotSeqSeen = shotSeq
            self:OnShotClient(delta)
        end
        self:UpdateClientBodygroups()
    elseif SERVER and owner:IsPlayer() then
        -- Mirror the client's zoom transition on the server so the muzzle
        -- origin used for tracers follows the rendered aim pose.
        local wantAim = (owner:KeyDown(IN_ATTACK2) and self:CanAim()) and 1 or 0
        local zoomTime = self.Config.zoomRotateTime or 0.2
        self.XrayServerAimFactor = XRAY_WEAPONS.Approach(
            self.XrayServerAimFactor or 0, wantAim,
            1 / math.max(0.01, zoomTime), dt)
        -- Idle/aim animation selection is driven from the server so the engine
        -- starts the viewmodel animation clock.
        if self:GetStateId() == S.Idle then
            local aiming = wantAim
            self.XrayAimFactor = aiming
            local idleSeq = self:SelectAnim('idle')
            if idleSeq and self.XrayCurrentSeq ~= idleSeq then
                self:PlaySeq(idleSeq)
            end
        end
        -- Angular velocity of the view, used by actor dispersion (CActor::GetWeaponAccuracy).
        local ea = owner:EyeAngles()
        local prev = self.XrayLastEyeAng
        if prev then
            local dp = ea.p - prev.p
            while dp > 180 do dp = dp - 360 end
            while dp < -180 do dp = dp + 360 end
            local dy = ea.y - prev.y
            while dy > 180 do dy = dy - 360 end
            while dy < -180 do dy = dy + 360 end
            local mag = math.rad(math.sqrt(dp * dp + dy * dy))
            self.XrayAngVel = mag / math.max(dt, 0.001)
        end
        self.XrayLastEyeAng = ea
        if XRAY_WEAPONS.Recoil then XRAY_WEAPONS.Recoil.Apply(self, owner, dt) end
    end
    self:UpdateWorldBodygroups()

    if SERVER and IsValid(owner) and owner:IsPlayer() then
        -- Reload is edge-triggered like the trigger: holding R must not repeat
        -- empty clicks/chat messages or reload attempts every tick.
        if not owner:KeyDown(IN_RELOAD) then
            self.XrayReloadConsumed = false
        end
    end
    if CLIENT and IsValid(owner) and owner:IsPlayer() then
        if not owner:KeyDown(IN_RELOAD) then
            self.XrayReloadSendLock = false
        end
    end
    if SERVER and IsValid(owner) and owner:IsPlayer() and self.TryTriggerFire then
        -- Single server-side source of truth for the trigger. The engine's
        -- PrimaryAttack callback and client net messages cannot fire directly;
        -- they only feed the same press/hold semantics.
        local down = owner:KeyDown(IN_ATTACK) and true or false
        if not down then
            self.XrayTriggerDown = false
            self.XrayPressConsumed = false
        elseif not self.XrayTriggerDown then
            if not self.XrayPressConsumed then
                self.XrayPressConsumed = true
                self:TryTriggerFire(true)
            end
            self.XrayTriggerDown = true
        elseif self:IsAutomaticMode() and not self:IsGrenadeMode() then
            self:TryTriggerFire(false)
        end
    end
end

function SWEP:OnShotClient(delta)
    if not CLIENT then return end
    local S = XRAY_WEAPONS.State
    local cfg = self.Config or {}
    self.XrayLocalState = S.Fire
    local ammoDef = self:GetLoadedAmmoDef()
    local stats = XRAY_WEAPONS.EffectiveStats(cfg, self:GetAttachmentMask(), ammoDef)
    -- If several shots happened between network updates, replay every event
    -- for the recoil/view kick instead of collapsing them into one.
    local steps = math.Clamp(delta or 1, 1, 8)
    for _ = 1, steps do
        XRAY_WEAPONS.Client.Recoil.ViewShot(self)
        XRAY_WEAPONS.Client.Effects.Shot(self, stats)
    end
end

function SWEP:Reload()
end

function SWEP:SecondaryAttack()
end

function SWEP:GetNPCAdapter()
    local weapon = self
    return {
        CanFire = function() return weapon:CanFire() end,
        FireOnce = function()
            if weapon.TryTriggerFire then return weapon:TryTriggerFire(true) end
            if weapon.PrimaryAttack then weapon:PrimaryAttack() end
        end,
        Reload = function() if weapon.Reload then weapon:Reload() end end,
        GetState = function() return weapon:GetStateName() end,
    }
end

function SWEP:GetWeaponState()
    return {
        class = self:GetClass(),
        uid = self:EntIndex(),
        state = self:GetStateName(),
        stateRemaining = self.XrayStateEnd and math.max(0, self.XrayStateEnd - CurTime()) or nil,
        ammo = self:Clip1(),
        ammoType = self:GetXrayAmmoType(),
        loadedAmmo = self:GetXrayLoadedAmmo(),
        attachments = self:GetXrayAttach(),
        fireMode = self:GetXrayMode(),
        grenades = self:GetXrayGrenades(),
        condition = self:GetXrayCondition(),
        jammed = self:GetXrayJammed(),
    }
end

function SWEP:RestoreWeaponState(tbl)
    if not SERVER or type(tbl) ~= 'table' then return false end
    if tbl.state then
        local remaining = tonumber(tbl.stateRemaining) or 0
        local stateName = tbl.state
        -- A saved transition without its remaining time cannot finish: the
        -- state timer was a one-shot callback tied to the old SWEP token.
        -- Fall back to Idle instead of leaving Reload/Hiding permanently stuck.
        if stateName ~= 'Idle' and remaining <= 0 then stateName = 'Idle' end
        self:SetState(stateName, remaining > 0 and remaining or nil)
    end
    if tbl.ammo then self:SetClip1(tbl.ammo) end
    if tbl.ammoType then self:SetXrayAmmoType(tbl.ammoType) end
    if tbl.loadedAmmo then
        self:SetXrayLoadedAmmo(tbl.loadedAmmo)
    elseif tbl.ammoType then
        self:SetXrayLoadedAmmo(tbl.ammoType)
    end
    if tbl.attachments then self:SetXrayAttach(tbl.attachments) end
    if tbl.fireMode then self:SetXrayMode(tbl.fireMode) end
    if tbl.grenades then self:SetXrayGrenades(tbl.grenades) end
    if tbl.condition then self:SetXrayCondition(tbl.condition) end
    if tbl.jammed ~= nil then self:SetXrayJammed(tbl.jammed and true or false) end
    return true
end

function SWEP:HandleXrayCommand(cmd, a, b)
    if not SERVER then return end
    if cmd == 'cycle_mode' and self.CycleMode then
        self:CycleMode()
    elseif cmd == 'cycle_ammo' and self.CycleAmmoType then
        self:CycleAmmoType()
    elseif cmd == 'attach' and self.SetXrayAttachment then
        local flag = XRAY_WEAPONS.AttachNames[a]
        if flag then
            local on
            if b == 'toggle' then
                on = not XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), a)
            else
                on = (b == '1' or b == 'true' or b == 'on')
            end
            self:SetXrayAttachment(a, on)
        end
    elseif cmd == 'attack' then
        -- Network trigger request: accepted only on a real held trigger and
        -- only once per press; rate/state/mode limits still apply.
        local owner = self:GetOwner()
        if IsValid(owner) and owner:KeyDown(IN_ATTACK) and self.TryTriggerFire
            and not self.XrayPressConsumed then
            self.XrayPressConsumed = true
            self:TryTriggerFire(true)
        end
    elseif cmd == 'reload' then
        self:Reload()
    elseif cmd == 'reset' then
        -- Debug-only escape hatch: admins only, and only while the debug
        -- convar is explicitly enabled on the server.
        local owner = self:GetOwner()
        local dbg = GetConVar('xray_weapons_debug')
        if not IsValid(owner) or not owner:IsAdmin() or not (dbg and dbg:GetBool()) then
            return
        end
        local defaultAmmo = self.Config.defaultAmmo or 1
        self:RestoreWeaponState({
            state = 'Idle',
            ammo = self.Primary.ClipSize or self.Config.clipSize or 30,
            attachments = self.Config.defaultAttachments or 0,
            fireMode = self.Config.defaultMode or 1,
            ammoType = defaultAmmo,
            loadedAmmo = defaultAmmo,
            condition = 1,
            jammed = false,
        })
        self:SetXrayGrenades(0)
    end
end

XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.BaseSWEP = SWEP
