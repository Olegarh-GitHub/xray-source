-- Server-side damage helpers. Actual bullet traces are fired by the SWEP via
-- Player:FireBullets so prediction/replication stays consistent; this module
-- centralises the damage/impulse math and condition/ammo authority.
XRAY_WEAPONS = XRAY_WEAPONS or {}

local Server = {}
XRAY_WEAPONS.Server = Server

function Server.BuildBullet(weapon, owner, stats, ammoDef)
    local cfg = weapon.Config or {}
    local eyeAng = owner:EyeAngles()
    -- Apply the server-authoritative camera recoil offset so the shot matches
    -- the camera pose shown by CalcView on the client.
    local recoilP, recoilY = 0, 0
    local R = XRAY_WEAPONS.Recoil
    if R and R.GetOffset then recoilP, recoilY = R.GetOffset(weapon) end
    local aimAng = Angle(eyeAng.p + recoilP, eyeAng.y + recoilY, eyeAng.r)
    local forward = aimAng:Forward()
    local right = aimAng:Right()
    local up = aimAng:Up()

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

function Server.GetLauncherMuzzle(weapon, owner)
    if not IsValid(owner) then return nil end
    local eyeAng = owner:EyeAngles()
    local recoilP, recoilY = 0, 0
    local R = XRAY_WEAPONS.Recoil
    if R and R.GetOffset then recoilP, recoilY = R.GetOffset(weapon) end
    local ang = Angle(eyeAng.p + recoilP, eyeAng.y + recoilY, eyeAng.r)
    return XRAY_WEAPONS.GetMuzzleWorldPos(weapon, owner, nil,
        weapon.XrayServerAimFactor or 0, ang, true) or owner:GetShootPos()
end

function Server.SpawnVogProjectile(weapon, owner, def)
    if not SERVER or not IsValid(owner) then return nil end
    local ent = ents.Create('xray_vog_projectile')
    if not IsValid(ent) then return nil end
    local eyeAng = owner:EyeAngles()
    local recoilP, recoilY = 0, 0
    local R = XRAY_WEAPONS.Recoil
    if R and R.GetOffset then recoilP, recoilY = R.GetOffset(weapon) end
    local ang = Angle(eyeAng.p + recoilP, eyeAng.y + recoilY, eyeAng.r)
    local pos = Server.GetLauncherMuzzle(weapon, owner)
    local dir = ang:Forward()
    ent.XrayOwner = owner
    ent.XrayWeapon = weapon
    ent.XrayDef = def
    ent.XraySpawnPos = pos
    ent.XrayVelocity = dir * (def.speed or (76 * 39.37))
    ent:SetPos(pos)
    ent:SetAngles(dir:Angle())
    ent:Spawn()
    return ent
end

function Server.ExplodeGrenade(weapon, owner, pos, def)
    if not SERVER then return end
    local dmg = def.damage or 120
    local radius = def.radius or 200
    util.BlastDamage(weapon, owner, pos, radius, dmg)
    local eff = EffectData()
    eff:SetOrigin(pos)
    eff:SetScale(1.0)
    util.Effect('Explosion', eff)
    sound.Play('BaseExplosionEffect.Sound', pos, 120, math.Rand(95, 105), 1)
end
