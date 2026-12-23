AddCSLuaFile()

SWEP.PrintName = "X-Ray Magazined Base"
SWEP.Base = "xray_base"
SWEP.Spawnable = false

function SWEP:Initialize()
    XRAY_WEAPONS.BaseSWEP.Initialize(self)
end

function SWEP:OnStateFinished(stateName)
    local S = XRAY_WEAPONS.State
    if stateName == 'Reload' then
        self:FinishReload()
        return
    elseif stateName == 'GrenadeReload' then
        if self.FinishGrenadeReload then self:FinishGrenadeReload() end
        return
    elseif stateName == 'Fire' or stateName == 'GrenadeFire' then
        if SERVER and stateName == 'Fire' and self:Clip1() <= 0 and not self:GetXrayJammed() then
            local owner = self:GetOwner()
            if IsValid(owner) and (not owner.IsPlayer or owner:Alive()) and self:HasReserveAmmo() then
                self:StartReload()
                return
            end
        end
        self:SetState('Idle')
        return
    elseif stateName == 'Showing' or stateName == 'Hiding' or stateName == 'SwitchingMode'
        or stateName == 'Misfire' or stateName == 'Empty' then
        self:SetState('Idle')
        return
    end
    XRAY_WEAPONS.BaseSWEP.OnStateFinished(self, stateName)
end

-- Picks which ammo type a reload will use:
--  * partial magazine -> top up with the type already loaded (no mixing);
--  * empty magazine -> selected type if its reserve exists, otherwise the
--    loaded type; the stored reload type keeps N presses during the animation
--    from changing what is actually pulled from the reserve.
function SWEP:ChooseReloadAmmo(owner)
    local list = self.Config.ammoTypes or {}
    if #list < 2 then return self:GetXrayAmmoType() or 1 end
    local selected = self:GetXrayAmmoType() or 1
    local loaded = self:GetXrayLoadedAmmo() or selected
    local function hasReserve(idx)
        local key = list[idx]
        local def = key and XRAY_WEAPONS.AmmoDefs[key]
        return def ~= nil and owner:GetAmmoCount(def.ammoType) > 0
    end
    if self:Clip1() > 0 then return loaded end
    if hasReserve(selected) then return selected end
    if hasReserve(loaded) then return loaded end
    return selected
end

function SWEP:HasReserveAmmo()
    local owner = self:GetOwner()
    if not IsValid(owner) then return false end
    local list = self.Config.ammoTypes or {}
    local idx = self:ChooseReloadAmmo(owner)
    local key = list[idx] or list[1]
    local def = key and XRAY_WEAPONS.AmmoDefs[key]
    if not def then return false end
    return owner:GetAmmoCount(def.ammoType) > 0
end

function SWEP:HandleEmptyAttack()
    self:EmitWeaponSound('empty', 0.5)
    if SERVER then
        if self:GetStateId() == XRAY_WEAPONS.State.Idle and not self:GetXrayJammed() and self:HasReserveAmmo() then
            self:StartReload()
        elseif self:GetStateId() == XRAY_WEAPONS.State.Idle then
            self:SetState('Empty', 0.25)
        end
    end
end

-- Server-side fire decision. `isPress` is true only on the frame the trigger
-- went down; repeated calls while held are auto fire and never repeat dry-fire
-- or single/grenade shots.
function SWEP:TryTriggerFire(isPress)
    if not SERVER then return false end
    if not isPress and (not self:IsAutomaticMode() or self:IsGrenadeMode()) then return false end
    if not self:CanFire() then return false end
    if self:IsGrenadeMode() and self.GrenadeFire then
        if not isPress then return false end
        self:GrenadeFire()
        return true
    end
    local owner = self:GetOwner()
    if not IsValid(owner) then return false end
    local cfg = self.Config
    local interval = 60 / (cfg.rpm or 600)

    if self:Clip1() <= 0 then
        if isPress then self:HandleEmptyAttack() end
        return false
    end

    self:SetNextPrimaryFire(CurTime() + interval)
    self:TakePrimaryAmmo(1)

    local ammoDef = self:GetLoadedAmmoDef()
    local stats = XRAY_WEAPONS.EffectiveStats(cfg, self:GetAttachmentMask(), ammoDef)

    XRAY_WEAPONS.Server.ApplyCondition(self)
    if math.Rand(0, 1) < XRAY_WEAPONS.MisfireProbability(cfg, self:GetXrayCondition()) then
        self:SetXrayJammed(true)
        self:SetState('Misfire', 0.25)
        self:EmitWeaponSound('empty', 0.5)
        return true
    end

    local sndPath = stats.sound or self:GetSound('shoot')
    if sndPath and sndPath ~= '' then
        self:EmitSound(sndPath, stats.silenced and 70 or 100, math.Rand(98, 102), 1.0, CHAN_WEAPON)
    end

    self:SetState('Fire', interval + 0.12)
    local bullet = XRAY_WEAPONS.Server.BuildBullet(self, owner, stats, ammoDef)
    owner:FireBullets(bullet)
    if XRAY_WEAPONS.Recoil then XRAY_WEAPONS.Recoil.Shot(self) end
    self:SetXrayShotSeq((self:GetXrayShotSeq() or 0) + 1)
    hook.Run('XrayWeaponFired', self, owner, bullet, stats)
    return true
end

-- Engine callback. Firing is decided only in the server Think trigger
-- handler, which realises single/auto/grenade semantics from real input.
function SWEP:PrimaryAttack()
    return
end

function SWEP:StartReload()
    if not SERVER then return end
    local S = XRAY_WEAPONS.State
    local id = self:GetStateId()
    if id == S.Reload or id == S.Showing or id == S.GrenadeReload or id == S.SwitchingMode then return end
    local cap = self.Primary.ClipSize or self.Config.clipSize or 30
    local jammed = self:GetXrayJammed()
    if self:Clip1() >= cap and not jammed then return end
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    if owner:IsPlayer() and (not owner:Alive() or owner:GetActiveWeapon() ~= self) then return end
    local reloadIdx = self:ChooseReloadAmmo(owner)
    local list = self.Config.ammoTypes or {}
    local key = list[reloadIdx] or list[1]
    local def = key and XRAY_WEAPONS.AmmoDefs[key]
    if not def then return end
    if not jammed and owner:GetAmmoCount(def.ammoType) <= 0 then return end

    local seq = self:SelectAnim('reload')
    local dur = XRAY_WEAPONS.AnimDuration(self.Config.animProfile, seq, 1.8)
    self.XrayReloadAmmoType = reloadIdx
    self:SetState('Reload', dur)
    self:EmitWeaponSound('reload', 0.7)
    hook.Run('XrayWeaponReloadStarted', self, owner)
end

function SWEP:FinishReload()
    if not SERVER then return end
    if self:GetXrayJammed() then self:SetXrayJammed(false) end
    local owner = self:GetOwner()
    local reloadIdx = self.XrayReloadAmmoType or self:GetXrayAmmoType() or 1
    self.XrayReloadAmmoType = nil
    if IsValid(owner) then
        local list = self.Config.ammoTypes or {}
        local key = list[reloadIdx] or list[1]
        local def = key and XRAY_WEAPONS.AmmoDefs[key]
        local cap = self.Primary.ClipSize or self.Config.clipSize or 30
        local cur = self:Clip1()
        local need = cap - cur
        if def and need > 0 then
            local have = owner:GetAmmoCount(def.ammoType)
            local take = math.min(need, have)
            if take > 0 then
                owner:RemoveAmmo(take, def.ammoType)
                if XRAY_INVENTORY and XRAY_INVENTORY.OnReserveConsumed then
                    XRAY_INVENTORY.OnReserveConsumed(owner, def.ammoType, take)
                end
                self:SetClip1(cur + take)
                self:SetXrayLoadedAmmo(reloadIdx)
            end
        end
    end
    self:SetState('Idle')
    hook.Run('XrayWeaponReloaded', self, owner)
end

function SWEP:Reload()
    local owner = self:GetOwner()
    if not IsValid(owner) then return end
    if CLIENT then
        -- Engine calls Reload every tick while R is held; send one command per
        -- press. The lock is cleared in Think when the key is released.
        if self.XrayReloadSendLock then return end
        self.XrayReloadSendLock = true
        net.Start('xray_weapons_cmd')
        net.WriteString('reload')
        net.WriteString('')
        net.WriteString('')
        net.SendToServer()
        return
    end
    if not SERVER then return end
    -- One reload attempt per key press regardless of how many sources call
    -- Reload (engine callback, net command). Cleared when IN_RELOAD is up.
    if self.XrayReloadConsumed then return end
    self.XrayReloadConsumed = true
    if self:IsGrenadeMode() and self.GrenadeReload then
        self:GrenadeReload()
        return
    end
    self:StartReload()
end

function SWEP:HasModePermission(modeName)
    if modeName == 'grenade' then
        return XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), 'launcher')
    end
    return true
end

-- Single key (T) cycles fire modes. The grenade mode is only available when
-- the underbarrel launcher is actually installed (through inventory); T no
-- longer installs or removes the launcher itself.
function SWEP:CycleMode()
    if not SERVER then return end
    local S = XRAY_WEAPONS.State
    if self:GetStateId() ~= S.Idle then return end
    local modes = self.Config.modes or { 'single', 'auto' }
    local curIdx = self:GetXrayMode() or 1
    local mask = self:GetAttachmentMask() or 0
    local launcherAttached = XRAY_WEAPONS.HasAttachment(mask, 'launcher')
    local nextIdx = curIdx
    for _ = 1, #modes do
        nextIdx = (nextIdx % #modes) + 1
        local candidate = modes[nextIdx] or modes[1]
        if candidate ~= 'grenade' or launcherAttached then break end
    end
    if nextIdx == curIdx then return end
    local curName = modes[curIdx] or modes[1]
    local nextName = modes[nextIdx] or modes[1]

    self:SetXrayMode(nextIdx)

    if curName == 'grenade' or nextName == 'grenade' then
        self:EmitWeaponSound('switch', 1.0)
        local seq = self:SelectAnim('switch')
        local dur = XRAY_WEAPONS.AnimDuration(self.Config.animProfile, seq, 0.7)
        self:SetState('SwitchingMode', dur)
    else
        -- X-Ray CWeaponMagazined::SwitchMode plays the empty-click sound.
        self:EmitWeaponSound('empty', 0.5)
    end
end

function SWEP:CycleAmmoType()
    if not SERVER then return end
    if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then return end
    local list = self.Config.ammoTypes or {}
    if #list < 2 then return end
    -- Only the selected (next reload) type changes; rounds already in the
    -- magazine keep their loaded type until the magazine is reloaded.
    local idx = self:GetXrayAmmoType() or 1
    local nextIdx = (idx % #list) + 1
    self:SetXrayAmmoType(nextIdx)
    hook.Run('XrayWeaponAmmoChanged', self, list[nextIdx])
end

function SWEP:SetXrayAttachment(name, on)
    if not SERVER then return end
    local bitv = XRAY_WEAPONS.AttachNames[name]
    if not bitv then return end
    local allowed = self.Config.attachments or {}
    if allowed[name] == false then return end
    local mask = self:GetXrayAttach() or 0
    local newMask
    if on then
        newMask = bit.bor(mask, bitv)
    else
        newMask = bit.band(mask, bit.bnot(bitv))
    end
    if newMask == mask then return end
    self:SetXrayAttach(newMask)

    if name == 'launcher' then
        if not on and self:IsGrenadeMode() then
            local modes = self.Config.modes or {}
            for i, m in ipairs(modes) do
                if m ~= 'grenade' then
                    self:SetXrayMode(i)
                    break
                end
            end
        end
    end
    self:EmitWeaponSound('switch', 1.0)
    hook.Run('XrayWeaponAttachmentsChanged', self, newMask)
end

function SWEP:Think()
    XRAY_WEAPONS.BaseSWEP.Think(self)
end

XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.MagazinedSWEP = SWEP
