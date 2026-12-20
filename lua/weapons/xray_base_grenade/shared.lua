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
    if not IsValid(owner) then return end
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

    local src = owner:GetShootPos()
    local dir = owner:GetAimVector()
    local speed = def.speed or 2200
    local tr = util.TraceLine({
        start = src,
        endpos = src + dir * 12000,
        filter = owner,
        mask = MASK_SHOT,
    })
    local dist = src:Distance(tr.HitPos)
    local travel = math.Clamp(dist / speed, 0.04, 3.0)
    local hitPos = tr.HitPos
    local weapon = self
    timer.Simple(travel, function()
        if not IsValid(owner) then return end
        XRAY_WEAPONS.Server.ExplodeGrenade(weapon, owner, hitPos, def)
    end)
end

function SWEP:GrenadeReload()
    if not SERVER then return end
    if self:GetStateId() ~= XRAY_WEAPONS.State.Idle then return end
    if not XRAY_WEAPONS.HasAttachment(self:GetAttachmentMask(), 'launcher') then return end
    local maxG = self.Config.maxGrenades or 2
    if (self:GetXrayGrenades() or 0) >= maxG then return end
    local owner = self:GetOwner()
    if not IsValid(owner) or XRAY_WEAPONS.GetGrenadeReserve(owner) <= 0 then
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
    local maxG = self.Config.maxGrenades or 2
    local owner = self:GetOwner()
    if IsValid(owner) and XRAY_WEAPONS.TakeGrenadeReserve(owner, 1) then
        self:SetXrayGrenades(math.min(maxG, (self:GetXrayGrenades() or 0) + 1))
    end
    self:SetState('Idle')
end
