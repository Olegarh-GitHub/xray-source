-- Addon attachment rules (scope / silencer / underbarrel grenade launcher).
XRAY_WEAPONS = XRAY_WEAPONS or {}

function XRAY_WEAPONS.HasAttachment(mask, name)
    local flag = XRAY_WEAPONS.AttachNames[name]
    if not flag then return false end
    return bit.band(mask or 0, flag) ~= 0
end

-- Returns effective gameplay parameters for the current mask + ammo.
-- Mirrors CWeapon::ApplySilencerKoeffs and silencer_* / scope_* ltx keys.
function XRAY_WEAPONS.EffectiveStats(config, mask, ammoDef)
    local stats = {
        hitPower = config.hitPower or 1.0,
        baseDamage = config.baseDamage or 24,
        bulletSpeed = config.bulletSpeed or 900,
        fireDistance = config.fireDistance or 500,
        silenced = false,
        flash = true,
        lightRange = (config.light and config.light.range) or 5,
        sound = XRAY_WEAPONS.ResolveSound(config, 'shoot'),
        automaticAllowed = true,
    }
    if XRAY_WEAPONS.HasAttachment(mask, 'silencer') then
        local sil = config.silencer or {}
        stats.silenced = true
        stats.flash = false
        stats.hitPower = sil.hitPower or stats.hitPower
        stats.bulletSpeed = sil.bulletSpeed or stats.bulletSpeed
        stats.fireDistance = sil.fireDistance or stats.fireDistance
        stats.lightRange = (config.silencerLight and config.silencerLight.range) or 0
        stats.sound = XRAY_WEAPONS.ResolveSound(config, 'silenced') or stats.sound
    end
    if ammoDef then
        stats.hitPower = stats.hitPower * (ammoDef.k_hit or 1)
    end
    stats.damage = stats.baseDamage * stats.hitPower
    stats.impulse = (config.hitImpulse or 140) / 10 * ((ammoDef and ammoDef.k_impulse) or 1)
    stats.pierce = (ammoDef and ammoDef.k_pierce) or 1
    stats.buckShot = (ammoDef and ammoDef.buck_shot) or 1
    return stats
end

-- Bodygroups for the HUD model: 0=hidden, 1=shown.
function XRAY_WEAPONS.HudBodygroups(mask, grenadeLoaded)
    return {
        scope = XRAY_WEAPONS.HasAttachment(mask, 'scope') and 1 or 0,
        silencer = XRAY_WEAPONS.HasAttachment(mask, 'silencer') and 1 or 0,
        launcher = XRAY_WEAPONS.HasAttachment(mask, 'launcher') and 1 or 0,
        grenade = (XRAY_WEAPONS.HasAttachment(mask, 'launcher') and grenadeLoaded) and 1 or 0,
    }
end
