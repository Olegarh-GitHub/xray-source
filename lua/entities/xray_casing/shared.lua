AddCSLuaFile()

-- Client-side casing prop. SENTs do not emit the prop_physics material impact
-- sound; PhysicsCollide supplies a quiet, rate-limited tick instead.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "X-Ray Casing"
ENT.Spawnable = false
ENT.AdminSpawnable = false

function ENT:Initialize()
    if not CLIENT then return end
    self:SetModel("models/olr/weapons/shell_545.mdl")
    self:PhysicsInit(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:Activate()
end

function ENT:PhysicsCollide(data, phys)
    if not CLIENT then return end
    local Effects = XRAY_WEAPONS and XRAY_WEAPONS.Client and XRAY_WEAPONS.Client.Effects
    if Effects and Effects.CasingImpact then
        Effects.CasingImpact(self, data)
    end
end
