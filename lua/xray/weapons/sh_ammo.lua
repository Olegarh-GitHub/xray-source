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

XRAY_WEAPONS.GrenadeDefs = {
    vog25 = {
        name = 'VOG-25',
        section = 'ammo_vog-25',
        damage = 120,
        radius = 220,
        speed = 2200,
    },
}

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
