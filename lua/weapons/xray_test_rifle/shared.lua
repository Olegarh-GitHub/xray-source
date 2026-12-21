AddCSLuaFile()

SWEP.PrintName = "AK-74 (OLR 2.5)"
SWEP.Base = "xray_base_grenade"
SWEP.Category = "X-Ray Weapons"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Slot = 2
SWEP.SlotPos = 1

SWEP.Instructions = "ЛКМ — огонь | ПКМ — прицел | R — перезарядка (в режиме ГП — зарядить VOG из запаса) | T — режим огня / подствольник | N — патроны FMJ/AP | K — оптика | L — глушитель | O — подствольник"
SWEP.ViewModel = "models/olr/weapons/wpn_ak74_hud.mdl"
SWEP.WorldModel = "models/olr/weapons/wpn_ak74.mdl"
SWEP.UseHands = false
SWEP.ViewModelFOV = 65
SWEP.BobScale = 0
SWEP.SwayScale = 0
SWEP.DrawCrosshair = false

SWEP.Primary.ClipSize = 30
SWEP.Primary.DefaultClip = 30
SWEP.Primary.Ammo = "xray_545_fmj"
SWEP.Primary.Automatic = false -- server Think drives auto fire

SWEP.Config = {
    profile = "ak74",
    animProfile = "ak74",
    soundProfile = "ak74",
    holdType = "ar2",

    -- OLR 2.5 w_ak74.ltx
    rpm = 600,
    clipSize = 30,
    dispersionBaseDeg = 0.05,
    dispersionConditionFactor = 5.0,
    conditionShotDec = 0.0001,
    misfireProbability = 0.003,
    misfireConditionK = 0.05,

    -- hit_power 0.40 is a relative multiplier; baseDamage maps it to a Source
    -- damage scale so the AK-74 lands around 24 damage per FMJ round.
    hitPower = 0.40,
    baseDamage = 60,
    hitImpulse = 140,
    bulletSpeed = 900,
    fireDistance = 500,

    camDispersionDeg = 0.15,
    camDispersionIncDeg = 0.3,
    recoil = {
        maxAngleDeg = 5.0,
        relaxSpeedDeg = 15.0,
        maxAngleHorzDeg = 20.0,
        stepAngleHorzDeg = 1.1,
        dispersionFrac = 0.9,
    },

    -- OLR 2.5 [wpn_ak74_hud] sets allow_inertion = false. The pitch
    -- compensation term makes the weapon slide sideways when looking up/down,
    -- so keep inertion off for the AK-74.
    inertion = { enabled = false },
    bobbing = {},
    pdm = {
        dispBase = 1.0,
        dispVelFactor = 1.3,
        dispAccelFactor = 1.3,
        crouch = 1.0,
        crouchNoAcc = 1.0,
    },

    zoom = { enabled = true },
    baseFov = 65,
    -- OLR/X-Ray w_ak74.ltx: scope_zoom_factor = 50 (same as irons, ~1.8x at
    -- FOV 90). PSO-1 is 4x: 2*atan(tan(65/2)/4) ~= 18.2 deg.
    scopeZoomFactor = 18.2,
    ironFov = 60,
    zoomRotateTime = 0.2,
    -- Camera-space aim pose solved from the AK-74 sight geometry in the
    -- idle_aim animation: rear notch (3.98, 26.67, -0.60), front post
    -- (3.70, 42.83, -0.65) in compiled model space (+X right, +Y forward,
    -- +Z up). Net origin offset (base + zoom) is right -4.441, up +0.517,
    -- forward -0.590 units; yaw -0.9926 deg and pitch +0.1773 deg align the
    -- bore with the camera axis so both sights project to screen centre.
    zoomPose = {
        offset = { -0.1528, 0.04313, 0.00502 },
        pitchDeg = 0.17728,
        yawDeg = -0.99265,
        rollDeg = 0,
    },

    -- Camera-space {right, up, forward} offset in metres. The compiled HUD
    -- model's own axes (+X right, +Y forward, +Z up) are mapped to the camera
    -- in GetViewModelPosition, so no -90 yaw paint is needed here.
    viewmodel = {
        offset = { 0.04, -0.03, -0.02 },
        angles = { 0, 0, 0 },
    },
    -- OLR 2.5 w_ak74.ltx: position = -0.026,-0.172,0 (metres, X right,
    -- Y up, Z forward relative to the hand), orientation = 0,0,0. The ported
    -- mdl keeps +Y forward, so yaw -90 aligns it with the Source hand
    -- attachment.
    worldmodel = {
        attachment = "anim_attachment_RH",
        bone = "ValveBiped.Bip01_R_Hand",
        offset = { -0.026, -0.172, 0 },
        angles = { 0, -90, 0 },
    },
    hint = "ЛКМ огонь  ПКМ прицел  R перезарядка/ГП  T режим/ГП  N патроны  K оптика  L глушитель  O подствольник",

    defaultAttachments = 0,
    attachments = { scope = true, silencer = true, launcher = true },
    silencer = {
        hitPower = 0.39,
        hitImpulse = 14,
        fireDistance = 250,
        bulletSpeed = 600,
    },
    silencerLight = { range = 0.01, color = { 0.6, 0.5, 0.3 }, time = 0.06 },
    light = { range = 5, color = { 0.6, 0.5, 0.3 }, time = 0.06 },

    fireModes = { 1, -1 },
    modes = { 'single', 'auto', 'grenade' },
    defaultMode = 2,
    ammoTypes = { '5.45x39_fmj', '5.45x39_ap' },
    defaultAmmo = 1,
    startingReserveAmmo = 90,
    startingGrenades = 2,
    maxGrenades = 2,
    grenadeFireDelay = 1.0,

    animations = {
        draw = 'draw_wo_gl',
        drawGL = 'draw_w_gl',
        drawGrenade = 'draw_grenade_mode',
        holster = 'holster_wo_gl',
        holsterGL = 'holster_w_gl',
        holsterGrenade = 'holster_grenade_mode',
        idle = 'idle',
        idleAim = 'idle_aim',
        idleGL = 'idle_w_gl',
        idleGLAim = 'idle_w_gl_aim',
        idleGrenade = 'idle_grenade',
        idleGrenadeAim = 'idle_g_aim',
        idleSprint = 'idle_sprint',
        reload = 'reload',
        reloadGL = 'reload_w_gl',
        reloadGrenade = 'reload_grenade',
        shoot = 'shoot',
        shootGL = 'shoot_w_gl',
        shootGrenade = 'shoot_grenade',
        switchOn = 'switch_grenade',
        switchOff = 'switch_grenade_off',
    },
}

if CLIENT then
    SWEP.WepSelectIcon = surface.GetTextureID("vgui/entities/xray_test_rifle")
end

function SWEP:Equip(owner)
    XRAY_WEAPONS.BaseSWEP.Equip(self, owner)
    if SERVER and IsValid(owner) then
        if owner:GetAmmoCount('xray_545_ap') == 0 then
            owner:GiveAmmo(30, 'xray_545_ap')
        end
    end
end
