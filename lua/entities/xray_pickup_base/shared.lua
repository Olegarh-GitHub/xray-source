AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.PrintName = "X-Ray Pickup"
ENT.Category = "X-Ray Weapons"
ENT.Author = "xray_weapons"
ENT.XrayPickup = true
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
    end
end

function ENT:GetPickupName()
    return self.PickupName or self.PrintName or self:GetClass()
end

function ENT:CanPickup(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    -- Inventory-managed pickups (ammo, VOG, attachments, weapons) validate
    -- capacity in XRAY_INVENTORY.Pickup on the server.
    if XRAY_INVENTORY and XRAY_INVENTORY.PickupToItem
        and XRAY_INVENTORY.PickupToItem[self:GetClass()] then
        return true
    end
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
    if XRAY_INVENTORY and XRAY_INVENTORY.Pickup then
        local ok, amount = XRAY_INVENTORY.Pickup(ply, self)
        if not ok then return end
        self.XrayPicked = true
        ply:ChatPrint(string.format('[Инвентарь] +%s %s',
            amount and tostring(amount) or '', self:GetPickupName()))
        ply:EmitSound('items/ammo_pickup.wav', 70, 100, 0.8)
        self:Remove()
        return
    end
    if not self:CanPickup(ply) then return end
    local ok, amount = self:GiveToPlayer(ply)
    if not ok or amount <= 0 then return end
    self.XrayPicked = true
    ply:ChatPrint(string.format('[X-Ray] +%d %s', amount, self:GetPickupName()))
    ply:EmitSound('items/ammo_pickup.wav', 70, 100, 0.8)
    self:Remove()
end

-- Direct use (E) is kept as an alternative; the primary OLR-style pickup is
-- the F key handled by cl_pickup.lua + the server `pickup` command.
function ENT:Use(activator, caller)
    self:TryPickup(activator)
end
