AddCSLuaFile()

SWEP.PrintName = "X-Ray Grenade Launcher Base"
SWEP.Base = "xray_base_magazined"
SWEP.Spawnable = false

function SWEP:Initialize()
    XRAY_WEAPONS.MagazinedSWEP.Initialize(self)
end

function SWEP:GrenadeFire()
    if not SERVER then return end
    if not self:CanFire() then return end
    if not XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), 'launcher') then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or (owner.IsPlayer and not owner:Alive()) then return end
    if (self:GetXrayGrenades() or 0) <= 0 then
        self:EmitWeaponSound('empty', 0.5)
        return
    end
    local def = XRAY_WEAPONS.GrenadeDefs.vog25
    local interval = self.Config.grenadeFireDelay or 1.0
    self:SetNextPrimaryFire(CurTime() + interval)
    self:SetXrayGrenades(math.max(0, (self:GetXrayGrenades() or 1) - 1))
    self:EmitWeaponSound('grenshoot', 1.0)
    self:SetState('GrenadeFire', 0.55)
    XRAY_WEAPONS.Server.SpawnVogProjectile(self, owner, def)
end

function SWEP:GrenadeReload()
    if not SERVER then return end
    if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then return end
    if not XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), 'launcher') then return end
    local maxG = self.Config.maxGrenades or 1
    if (self:GetXrayGrenades() or 0) >= maxG then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or (owner.IsPlayer and (not owner:Alive() or owner:GetActiveWeapon() ~= self)) then
        return
    end
    if XRAY_WEAPONS.GetGrenadeReserve(owner) <= 0 then
        self:EmitWeaponSound('empty', 0.5)
        if IsValid(owner) then owner:ChatPrint('[X-Ray] Нет VOG-25 в запасе') end
        return
    end
    local seq = self:SelectAnim('reload')
    local dur = XRAY_WEAPONS.AnimDuration(self.Config.animProfile, seq, 1.8)
    self:SetState('GrenadeReload', dur)
    self:EmitWeaponSound('grenreload', 1.0)
end

function SWEP:FinishGrenadeReload()
    if not SERVER then return end
    local maxG = self.Config.maxGrenades or 1
    local owner = self:GetOwner()
    if IsValid(owner) and XRAY_WEAPONS.TakeGrenadeReserve(owner, 1) then
        if XRAY_INVENTORY and XRAY_INVENTORY.OnGrenadeReserveConsumed then
            XRAY_INVENTORY.OnGrenadeReserveConsumed(owner, 1)
        end
        self:SetXrayGrenades(math.min(maxG, (self:GetXrayGrenades() or 0) + 1))
    end
    self:SetState('Idle')
end
