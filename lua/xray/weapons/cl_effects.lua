-- Client visual effects: muzzle light, flash and casings.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Effects = {}
XRAY_WEAPONS.Client.Effects = Effects

local CASING_MODEL = 'models/olr/weapons/shell_545.mdl'
local CASING_LIFETIME = 6.0
local CASING_GLOBAL_CAP = 24
local CASING_SOUND_COOLDOWN = 0.05
local CASING_SOUND_PATH = 'xray_weapons/ak74/casing.wav'
local lastCasingSound = 0
XRAY_WEAPONS.Client.Casings = XRAY_WEAPONS.Client.Casings or {}
local Flashes = {}
local flashMaterial

-- Attachment points in compiled HUD model space (+X right, +Y forward, +Z up).
-- Values are measured from the idle and idle_aim animations; the gun only
-- shifts by ~1.3 units during the shoot sequence. Using fixed model-space
-- points avoids relying on owner:GetViewModel():GetBonePosition(), whose
-- coordinate space differs between singleplayer prediction states.
local IDLE_SILENCER = Vector(3.41, 40.69, -3.26)
local AIM_SILENCER = Vector(3.70, 40.09, -3.04)
-- Ejection port is on the left side of the receiver in the HUD model.
local IDLE_CARTRIGE = Vector(-3.72, 22.54, -4.89)
local AIM_CARTRIGE = Vector(-4.02, 21.93, -4.67)

local function localToWorld(weapon, localPos)
    local vpos, vang = weapon:GetViewmodelWorldTransform()
    if not vpos or not vang then return nil end
    local R, F, U = vang:Right(), vang:Forward(), vang:Up()
    -- Entity transforms map model local +X (right) to Forward, +Y (forward) to
    -- Left (-Right) and +Z (up) to Up.
    return vpos + F * localPos.x - R * localPos.y + U * localPos.z
end

local function lerpPoint(a, b, t)
    return Vector(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t)
end

local function getMuzzleWorldPos(weapon, stats)
    local f = math.Clamp(weapon.XrayAimFactor or 0, 0, 1)
    local base = lerpPoint(IDLE_SILENCER, AIM_SILENCER, f)
    -- Bare muzzle tip is 6.8 units along +Y from the silencer bone; the
    -- silencer bodygroup extends the tip to roughly 11.2 units.
    local extra = (stats and stats.silenced) and 11.2 or 6.8
    local localPos = Vector(base.x - 0.05, base.y + extra, base.z - 0.2)
    return localToWorld(weapon, localPos)
end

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
    -- Keep room for the casing that is about to be created, so the table
    -- never grows past CASING_GLOBAL_CAP even when it is already full.
    if count >= CASING_GLOBAL_CAP then
        for c, _ in pairs(XRAY_WEAPONS.Client.Casings) do
            if IsValid(c) then c:Remove() end
            XRAY_WEAPONS.Client.Casings[c] = nil
            count = count - 1
            if count < CASING_GLOBAL_CAP then break end
        end
    end
end

function Effects.MuzzleLight(weapon, stats, worldPos)
    local owner = weapon:GetOwner()
    if not IsValid(owner) then return end
    local pos = worldPos or getMuzzleWorldPos(weapon, stats)
    if not pos then return end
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

function Effects.CasingImpact(ent, data)
    local now = CurTime()
    local speed = (data and data.Speed) or 0
    if speed < 12 or now - lastCasingSound < CASING_SOUND_COOLDOWN then return end
    lastCasingSound = now
    local vol = math.Clamp(speed / 220, 0.05, 0.28)
    ent:EmitSound(CASING_SOUND_PATH, 45, math.Rand(104, 132), vol, CHAN_AUTO)
end

function Effects.EjectCasing(weapon)
    local owner = weapon:GetOwner()
    if not IsValid(owner) then return end
    pruneCasings()

    local f = math.Clamp(weapon.XrayAimFactor or 0, 0, 1)
    local localPos = lerpPoint(IDLE_CARTRIGE, AIM_CARTRIGE, f) + Vector(-0.25, 0, -0.05)
    local pos = localToWorld(weapon, localPos)
    if not pos then return end

    -- A real clientside prop (C_PhysPropClientside) keeps its physics origin;
    -- a generic clientside SENT gets snapped to (0,0,0) on the next physics
    -- tick even after SetPos/PhysObj:SetPos.
    local ent = ents.CreateClientProp(CASING_MODEL)
    if not IsValid(ent) then return end
    ent:SetPos(pos)
    ent:SetAngles(AngleRand())
    ent:Spawn()
    ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    ent:AddCallback('PhysicsCollide', function(casing, data)
        Effects.CasingImpact(casing, data)
    end)

    -- Match the rendered camera angle (CalcView adds the replicated recoil).
    local R = XRAY_WEAPONS.Client.Recoil
    local ang = R and R.GetCameraAngles and R.GetCameraAngles(weapon, owner) or owner:EyeAngles()
    local vel = -ang:Right() * math.Rand(45, 70) + ang:Up() * math.Rand(25, 45) + owner:GetVelocity()
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        -- Use a quiet physical material for engine impact sounds; our custom
        -- CasingImpact tick in PhysicsCollide is the audible cue.
        phys:SetMaterial('plastic')
        phys:Wake()
        phys:SetPos(pos, true)
        phys:SetVelocity(vel)
        phys:AddAngleVelocity(VectorRand() * 600)
    end
    XRAY_WEAPONS.Client.Casings[ent] = CurTime() + CASING_LIFETIME
    timer.Simple(CASING_LIFETIME, function()
        if IsValid(ent) then ent:Remove() end
        XRAY_WEAPONS.Client.Casings[ent] = nil
    end)
end

hook.Add('PostDrawViewModel', 'XrayWeapons.MuzzleFlashes', function(vm, ply, weapon, flags)
    if #Flashes == 0 then return end
    if ply ~= LocalPlayer() then return end
    -- PostDrawViewModel uses the viewmodel FOV projection, which differs from
    -- the world render FOV. Drawing the world-space muzzle sprite here keeps it
    -- aligned with the barrel on screen.
    local frame = FrameNumber()
    if frame == XRAY_WEAPONS._lastFlashDrawFrame then return end
    XRAY_WEAPONS._lastFlashDrawFrame = frame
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

function Effects.MuzzleFlash(weapon, stats, worldPos)
    if stats and stats.flash == false then return end
    local pos = worldPos or getMuzzleWorldPos(weapon, stats)
    if not pos then return end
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
    local worldPos = getMuzzleWorldPos(weapon, stats)
    Effects.MuzzleLight(weapon, stats, worldPos)
    -- X-Ray suppresses the muzzle flash with a silencer (stats.flash) but
    -- still ejects casings; Flash state must not gate casing ejection.
    if not stats or stats.flash ~= false then
        Effects.MuzzleFlash(weapon, stats, worldPos)
    end
    Effects.EjectCasing(weapon)
end
