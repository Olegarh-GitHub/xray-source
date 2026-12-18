-- Sound tables. OLR OGG files were converted to PCM WAV by tools/build_ak74.py.
XRAY_WEAPONS = XRAY_WEAPONS or {}

XRAY_WEAPONS.Sounds = {
    ak74 = {
        draw = 'xray_weapons/ak74/draw.wav',
        holster = 'xray_weapons/ak74/holster.wav',
        shoot = 'xray_weapons/ak74/shoot.wav',
        empty = 'xray_weapons/ak74/empty.wav',
        reload = 'xray_weapons/ak74/reload.wav',
        switch = 'xray_weapons/ak74/switch.wav',
        grenshoot = 'xray_weapons/ak74/grenshoot.wav',
        grenreload = 'xray_weapons/ak74/grenreload.wav',
        silenced = 'xray_weapons/ak74/silenced.wav',
    },
}

if CLIENT then
    for profile, set in pairs(XRAY_WEAPONS.Sounds) do
        for key, path in pairs(set) do
            sound.Add({
                name = 'XrayWeapons.' .. profile .. '.' .. key,
                channel = CHAN_WEAPON,
                volume = 1.0,
                level = 80,
                pitch = { 98, 102 },
                sound = path,
            })
        end
    end
end

-- SWEP:GetSound(key) lives on the base SWEP; this helper is for external callers.
function XRAY_WEAPONS.SoundFor(profile, key)
    local set = XRAY_WEAPONS.Sounds[profile]
    if not set then return nil end
    return set[key]
end
