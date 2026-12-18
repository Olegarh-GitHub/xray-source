-- Client visual effects: muzzle light, casings with a hard lifetime cap.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Effects = {}
XRAY_WEAPONS.Client.Effects = Effects

local CASING_MODEL = 'models/olr/weapons/shell_545.mdl'
local CASING_LIFETIME = 6.0
local CASING_GLOBAL_CAP = 24
XRAY_WEAPONS.Client.Casings = XRAY_WEAPONS.Client.Casings or {}
local Flashes = {}
local flashMaterial

hook.Add('PostDrawTranslucentRenderables', 'XrayWeapons.MuzzleFlashes', function()
    if #Flashes == 0 then return end
    local now = CurTime()
    flashMaterial = flashMaterial or Material('xray_weapons/muzzle_flash')
    render.SetMaterial(flashMaterial)
    for i = #Flashes, 1, -1 do
        local f = Flashes[i]
        local age = (now - f.start) / f.dur
        if age >= 1 then
            table.remove(Flashes, i)
        else
            local size = f.size * (1 + age * 0.8)
            local alpha = math.floor(255 * (1 - age))
            render.DrawSprite(f.pos, size, size, Color(255, 238, 190, alpha))
        end
    end
end)

local function pruneCasings()
    local now = CurTime()
    for c, exp in pairs(XRAY_WEAPONS.Client.Casings) do
        if not IsValid(c) or exp <= now then
            if IsValid(c) then c:Remove() end
            XRAY_WEAPONS.Client.Casings[c] = nil
        end
    end
    local count = 0
    for _ in pairs(XRAY_WEAPONS.Client.Casings) do count = count + 1 end
    if count > CASING_GLOBAL_CAP then
        for c, _ in pairs(XRAY_WEAPONS.Client.Casings) do
            if IsValid(c) then c:Remove() end
            XRAY_WEAPONS.Client.Casings[c] = nil
            count = count - 1
            if count <= CASING_GLOBAL_CAP then break end
        end
    end
end

function Effects.GetViewBonePos(weapon, boneName, fallbackVec)
    local owner = weapon:GetOwner()
    if IsValid(owner) and owner:IsPlayer() then
        local vm = owner:GetViewModel()
        if IsValid(vm) then
            local bid = vm:LookupBone(boneName)
            if bid then
                local pos = vm:GetBonePosition(bid)
                if pos then return pos end
            end
        end
    end
    owner = weapon:GetOwner()
    if IsValid(owner) then
        return owner:EyePos() + owner:EyeAngles():Forward() * 20 + fallbackVec
    end
    return weapon:GetPos()
end

function Effects.MuzzleLight(weapon, stats)
    local owner = weapon:GetOwner()
    if not IsValid(owner) then return end
    local pos = Effects.GetViewBonePos(weapon, 'wpn_bullet', Vector(0, 0, 4))
    local light = DynamicLight(owner:EntIndex())
    if not light then return end
    local cfg = weapon.Config or {}
    local lc = (stats and stats.flash == false) and (cfg.silencerLight or {}) or (cfg.light or {})
    local col = lc.color or { 0.6, 0.5, 0.3 }
    light.pos = pos
    light.r = math.floor((col[1] or 0.6) * 255)
    light.g = math.floor((col[2] or 0.5) * 255)
    light.b = math.floor((col[3] or 0.3) * 255)
    light.brightness = stats and stats.flash == false and 1 or 3
    light.decay = 2000
    light.size = (lc.range or 5) * 8
    light.dietime = CurTime() + (lc.time or 0.06)
end

function Effects.EjectCasing(weapon)
    local owner = weapon:GetOwner()
    if not IsValid(owner) then return end
    pruneCasings()
    local pos = Effects.GetViewBonePos(weapon, 'wpn_cartrige', Vector(0, 0, 0))
    local ent = ents.CreateClientProp(CASING_MODEL)
    if not IsValid(ent) then return end
    ent:SetPos(pos)
    ent:SetAngles(AngleRand())
    ent:Spawn()
    local ang = owner:EyeAngles()
    local vel = ang:Right() * math.Rand(45, 70) + ang:Up() * math.Rand(25, 45) + owner:GetVelocity()
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        phys:Wake()
        phys:SetVelocity(vel)
        phys:AddAngleVelocity(VectorRand() * 600)
    end
    XRAY_WEAPONS.Client.Casings[ent] = CurTime() + CASING_LIFETIME
    timer.Simple(CASING_LIFETIME, function()
        if IsValid(ent) then ent:Remove() end
        XRAY_WEAPONS.Client.Casings[ent] = nil
    end)
end

function Effects.MuzzleFlash(weapon, stats)
    local owner = weapon:GetOwner()
    if not IsValid(owner) or not owner:IsPlayer() then return end
    local cfg = weapon.Config or {}
    local vmcfg = cfg.viewmodel or {}
    local base = vmcfg.offset or { 0, 0, 0.1 }
    local eyeAng = owner:EyeAngles()
    local right, up, fwd = eyeAng:Right(), eyeAng:Up(), eyeAng:Forward()
    local units = XRAY_WEAPONS.UnitsPerMetre
    local aim = weapon.XrayAimFactor or 0
    local zx, zy, zz = 0, 0, 0
    if aim > 0 and cfg.zoomPose then
        local z = cfg.zoomPose.offset or { -0.1144, 0.0168, -0.115 }
        zx, zy, zz = z[1] * aim * units, z[2] * aim * units, z[3] * aim * units
    end
    -- The HUD OGF muzzle sits near +38.5 Source units (+X) from the origin.
    local pos = owner:EyePos()
        + right * ((base[1] or 0) * units + zx + 7.0)
        + up * ((base[2] or 0) * units + zy)
        + fwd * ((base[3] or 0) * units + zz + 38.0)
    local silenced = stats and stats.silenced
    local dur = silenced and 0.03 or 0.055
    table.insert(Flashes, {
        pos = pos,
        size = silenced and 3.5 or math.Rand(10, 14),
        start = CurTime(),
        dur = dur,
    })
    if #Flashes > 12 then table.remove(Flashes, 1) end
end

function Effects.Shot(weapon, stats)
    if not CLIENT then return end
    Effects.MuzzleLight(weapon, stats)
    Effects.MuzzleFlash(weapon, stats)
    if stats and not stats.silenced then
        Effects.EjectCasing(weapon)
    end
end
