-- Server-side damage helpers. Actual bullet traces are fired by the SWEP via
-- Player:FireBullets so prediction/replication stays consistent; this module
-- centralises the damage/impulse math and condition/ammo authority.
XRAY_WEAPONS = XRAY_WEAPONS or {}

local Server = {}
XRAY_WEAPONS.Server = Server

function Server.BuildBullet(weapon, owner, stats, ammoDef)
    local cfg = weapon.Config or {}
    local eyeAng = owner:EyeAngles()
    local forward = eyeAng:Forward()
    if owner.GetAimVector then
        forward = owner:GetAimVector()
    end
    local right = eyeAng:Right()
    local up = eyeAng:Up()

    local condition = weapon.GetXrayCondition and weapon:GetXrayCondition() or 1
    local aiming = false
    if owner.KeyDown and weapon.CanAim and weapon:CanAim() then
        aiming = owner:KeyDown(IN_ATTACK2) and true or false
    end
    local ownerDisp = XRAY_WEAPONS.ActorDispersion(owner, cfg, aiming, weapon.XrayAngVel or 0)
    local dispersion = XRAY_WEAPONS.FireDispersion(cfg, condition, ammoDef, ownerDisp)
    local dir = XRAY_WEAPONS.RandomDirection(forward, dispersion, right, up)

    local bullet = {
        Num = stats.buckShot or 1,
        Src = owner:GetShootPos(),
        Dir = dir,
        Spread = Vector(0, 0, 0),
        Tracer = 1,
        TracerName = 'Tracer',
        Distance = (stats.fireDistance or 500) * XRAY_WEAPONS.UnitsPerMetre,
        Damage = stats.damage,
        DmgType = (ammoDef and ammoDef.damageType) or DMG_BULLET,
        Force = stats.impulse or 10,
        Attacker = owner,
        Inflictor = weapon,
    }
    return bullet, dir, dispersion
end

function Server.ApplyCondition(weapon)
    local cfg = weapon.Config or {}
    if not SERVER then return end
    local cond = weapon:GetXrayCondition()
    cond = math.max(0, cond - (cfg.conditionShotDec or 0))
    weapon:SetXrayCondition(cond)
    return cond
end

function Server.FireBullet(weapon, owner, stats, ammoDef)
    if not SERVER then return end
    local bullet = Server.BuildBullet(weapon, owner, stats, ammoDef)
    owner:FireBullets(bullet)
end

function Server.ExplodeGrenade(weapon, owner, pos, def)
    if not SERVER then return end
    local dmg = def.damage or 120
    local radius = def.radius or 220
    util.BlastDamage(weapon, owner, pos, radius, dmg)
    local eff = EffectData()
    eff:SetOrigin(pos)
    eff:SetScale(1.0)
    util.Effect('Explosion', eff)
    if owner and IsValid(owner) then
        owner:EmitSound('BaseExplosionEffect.Sound', 120, math.Rand(95, 105))
    end
end
