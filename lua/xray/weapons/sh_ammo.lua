-- Ammunition definitions copied from OLR 2.5 weapons/weapons.ltx.
XRAY_WEAPONS = XRAY_WEAPONS or {}

XRAY_WEAPONS.AmmoDefs = {
    ['5.45x39_fmj'] = {
        name = '5.45x39 FMJ',
        section = 'ammo_5.45x39_fmj',
        ammoType = 'xray_545_fmj',
        k_dist = 1, k_disp = 3, k_hit = 1, k_impulse = 0.92,
        k_pierce = 1, impair = 1, buck_shot = 1, tracer = false,
        damageType = DMG_BULLET,
    },
    ['5.45x39_ap'] = {
        name = '5.45x39 AP',
        section = 'ammo_5.45x39_ap',
        ammoType = 'xray_545_ap',
        k_dist = 1, k_disp = 2.5, k_hit = 1, k_impulse = 0.9,
        k_pierce = 1.75, impair = 1.02, buck_shot = 1, tracer = false,
        damageType = DMG_BULLET,
    },
}

XRAY_WEAPONS.PickupClasses = {
    'xray_ammo_545_fmj',
    'xray_ammo_545_ap',
    'xray_vog25',
}

XRAY_WEAPONS.PickupInfo = {
    xray_ammo_545_fmj = {
        icon = 'vgui/entities/xray_ammo_545_fmj',
        name = 'Патроны 5.45x39 FMJ',
    },
    xray_ammo_545_ap = {
        icon = 'vgui/entities/xray_ammo_545_ap',
        name = 'Патроны 5.45x39 AP',
    },
    xray_vog25 = {
        icon = 'vgui/entities/xray_vog25',
        name = 'Выстрел VOG-25',
    },
}

XRAY_WEAPONS.GrenadeDefs = {
    vog25 = {
        name = 'VOG-25',
        section = 'ammo_vog-25',
        itemClass = 'xray_vog25',
        -- OLR: grenade_vel = 76 m/s, gravity 9.8 m/s^2, blast_r = 5 m.
        speed = 76 * 39.37,
        gravity = 9.8 * 39.37,
        fuse = 6,
        damage = 120,
        radius = 5 * 39.37,
    },
}

-- Reserve of underbarrel grenades carried by the player. Pickups add to it;
-- GrenadeReload consumes one to load the launcher.
XRAY_WEAPONS.GrenadeReserveCap = 10
local GRENADE_RESERVE_KEY = 'xray_vog25'

function XRAY_WEAPONS.GetGrenadeReserve(ply)
    if not IsValid(ply) then return 0 end
    return ply:GetNWInt(GRENADE_RESERVE_KEY, 0) or 0
end

function XRAY_WEAPONS.AddGrenadeReserve(ply, amount)
    if not IsValid(ply) or (amount or 0) <= 0 then return 0 end
    local cur = XRAY_WEAPONS.GetGrenadeReserve(ply)
    local new = math.min(XRAY_WEAPONS.GrenadeReserveCap or 10, cur + amount)
    if new > cur then ply:SetNWInt(GRENADE_RESERVE_KEY, new) end
    return new - cur
end

function XRAY_WEAPONS.TakeGrenadeReserve(ply, amount)
    amount = amount or 1
    if not IsValid(ply) or amount <= 0 then return false end
    local cur = XRAY_WEAPONS.GetGrenadeReserve(ply)
    if cur < amount then return false end
    ply:SetNWInt(GRENADE_RESERVE_KEY, cur - amount)
    return true
end

-- Register custom GMod ammo types for reserve ammo tracking.
if game and game.AddAmmoType then
    game.AddAmmoType({
        name = 'xray_545_fmj',
        dmgtype = DMG_BULLET,
        tracer = TRACER_LINE,
        plydmg = 1.0,
        npcdmg = 1.0,
        force = 200,
        minsplash = 0,
        maxcarry = 300,
    })
    game.AddAmmoType({
        name = 'xray_545_ap',
        dmgtype = DMG_BULLET,
        tracer = TRACER_LINE,
        plydmg = 1.0,
        npcdmg = 1.0,
        force = 200,
        minsplash = 0,
        maxcarry = 300,
    })
end
