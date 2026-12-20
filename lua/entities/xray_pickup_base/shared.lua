AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.PrintName = "X-Ray Pickup"
ENT.Category = "X-Ray Weapons"
ENT.AmmoKind = "bullet"
ENT.Amount = 30
ENT.MaxReserve = 300

local GRENADE_RESERVE_KEY = 'xray_vog25'

function ENT:Initialize()
    self:SetModel(self.Model)
    if SERVER then
        self:PhysicsInit(SOLID_VPHYSICS)
        self:SetMoveType(MOVETYPE_VPHYSICS)
        self:SetSolid(SOLID_VPHYSICS)
        self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
        local phys = self:GetPhysicsObject()
        if IsValid(phys) then
            phys:Wake()
        end
        self:SetUseType(SIMPLE_USE)
        self.XrayPickupCooldown = 0
    end
end

function ENT:GetPickupName()
    return self.PrintName or self:GetClass()
end

function ENT:CanPickup(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    if self.AmmoKind == 'grenade' then
        local cap = XRAY_WEAPONS.GrenadeReserveCap or 10
        return (ply:GetNWInt(GRENADE_RESERVE_KEY, 0) or 0) < cap
    end
    local maxReserve = self.MaxReserve or 300
    return ply:GetAmmoCount(self.AmmoType) < maxReserve
end

function ENT:GiveToPlayer(ply)
    if self.AmmoKind == 'grenade' then
        local added = XRAY_WEAPONS.AddGrenadeReserve(ply, self.Amount or 1)
        return added > 0, added
    end
    local have = ply:GetAmmoCount(self.AmmoType)
    local maxReserve = self.MaxReserve or 300
    local take = math.min(self.Amount or 30, maxReserve - have)
    if take <= 0 then return false, 0 end
    ply:GiveAmmo(take, self.AmmoType)
    return true, take
end

function ENT:TryPickup(ply)
    if not SERVER then return end
    if self.XrayPicked then return end
    if not self:CanPickup(ply) then return end
    local ok, amount = self:GiveToPlayer(ply)
    if not ok or amount <= 0 then return end
    self.XrayPicked = true
    ply:ChatPrint(string.format('[X-Ray] +%d %s', amount, self:GetPickupName()))
    ply:EmitSound('items/ammo_pickup.wav', 70, 100, 0.8)
    self:Remove()
end

function ENT:Use(activator, caller)
    self:TryPickup(activator)
end

function ENT:HandleTouch(ent)
    if not SERVER then return end
    if not IsValid(ent) or not ent:IsPlayer() then return end
    if CurTime() < (self.XrayPickupCooldown or 0) then return end
    self.XrayPickupCooldown = CurTime() + 0.25
    if self:CanPickup(ent) then
        self:TryPickup(ent)
    end
end

function ENT:Touch(ent)
    self:HandleTouch(ent)
end

function ENT:StartTouch(ent)
    self:HandleTouch(ent)
end

function ENT:Think()
    if not SERVER then return end
    local now = CurTime()
    if now < (self.XrayTouchScan or 0) then return true end
    self.XrayTouchScan = now + 0.15
    local center = self:WorldSpaceCenter()
    local maxDist = self.PickupDistance or 72
    local maxSqr = maxDist * maxDist
    for _, ply in ipairs(player.GetAll()) do
        if self:CanPickup(ply) and ply:GetPos():DistToSqr(center) <= maxSqr then
            self:TryPickup(ply)
            break
        end
    end
    return true
end
