AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.PrintName = "VOG-25 projectile"

local VOG_MODEL = "models/olr/weapons/ammo/ammo_vog-25.mdl"

-- The ported OLR VOG-25 model points along its local +Y axis (Source model
-- left), so plain Vector:Angle() would fly it sideways. Build an entity angle
-- whose Left vector matches the velocity direction.
local function noseAngles(dir)
    local d = dir:GetNormalized()
    local ref = math.abs(d.z) > 0.98 and Vector(1, 0, 0) or Vector(0, 0, 1)
    local f = d:Cross(ref)
    if f:LengthSqr() < 1e-6 then f = Vector(1, 0, 0) end
    f:Normalize()
    local u = f:Cross(d)
    u:Normalize()
    return f:AngleEx(u)
end

function ENT:Initialize()
    self:SetModel(VOG_MODEL)
    if SERVER then
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_NONE)
        self:SetNotSolid(true)
        self.XraySpawnTime = CurTime()
        self.XrayLife = (self.XrayDef and self.XrayDef.fuse) or 6
        local v = self.XrayVelocity
        if v and v:LengthSqr() > 1 then
            self:SetAngles(noseAngles(v))
        end
        self:NextThink(CurTime())
    end
end

function ENT:Think()
    if not SERVER then return end
    self:NextThink(CurTime())
    local dt = math.min(FrameTime(), 0.05)
    if dt <= 0 then return true end
    local vel = self.XrayVelocity
    if not vel then return false end
    vel = Vector(vel.x, vel.y, vel.z)

    local def = self.XrayDef or {}
    local gravity = def.gravity or (9.8 * (XRAY_WEAPONS.UnitsPerMetre or 39.37))
    vel.z = vel.z - gravity * dt

    local pos = self:GetPos()
    local newPos = pos + vel * dt
    local tr = util.TraceLine({
        start = pos,
        endpos = newPos,
        mask = MASK_SHOT,
        filter = { self },
    })
    self.XrayVelocity = vel
    if tr.Hit and not tr.HitSky then
        self:Explode(tr.HitPos + tr.HitNormal * 2)
        return false
    end

    self:SetPos(newPos)
    self:SetAngles(noseAngles(vel))

    if CurTime() - (self.XraySpawnTime or CurTime()) > (self.XrayLife or 6) then
        self:Explode(newPos)
        return false
    end
    return true
end

function ENT:Explode(pos)
    if not SERVER or self.XrayExploded then return end
    self.XrayExploded = true
    local weapon = self.XrayWeapon
    if not IsValid(weapon) then weapon = self end
    XRAY_WEAPONS.Server.ExplodeGrenade(weapon, self.XrayOwner, pos or self:GetPos(),
        self.XrayDef or {})
    self:Remove()
end
