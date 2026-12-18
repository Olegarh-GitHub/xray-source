-- Weapon state machine definitions, based on CWeaponMagazined states.
XRAY_WEAPONS = XRAY_WEAPONS or {}

XRAY_WEAPONS.State = {
    Idle = 1,
    Showing = 2,
    Hiding = 3,
    Fire = 4,
    Reload = 5,
    Misfire = 6,
    Empty = 7,
    SwitchingMode = 8,
    GrenadeReload = 9,
    GrenadeFire = 10,
    Hidden = 11,
}

XRAY_WEAPONS.StateName = {}
for name, id in pairs(XRAY_WEAPONS.State) do
    XRAY_WEAPONS.StateName[id] = name
end

-- States that block starting a new shot (X-Ray FireStart guards).
XRAY_WEAPONS.FireBlocked = {
    [XRAY_WEAPONS.State.Showing] = true,
    [XRAY_WEAPONS.State.Hiding] = true,
    [XRAY_WEAPONS.State.Reload] = true,
    [XRAY_WEAPONS.State.Misfire] = true,
    [XRAY_WEAPONS.State.SwitchingMode] = true,
    [XRAY_WEAPONS.State.GrenadeReload] = true,
    [XRAY_WEAPONS.State.GrenadeFire] = true,
    [XRAY_WEAPONS.State.Hidden] = true,
}

function XRAY_WEAPONS.StateId(name)
    if type(name) == 'number' then return name end
    return XRAY_WEAPONS.State[name] or XRAY_WEAPONS.State.Idle
end

function XRAY_WEAPONS.StateById(id)
    return XRAY_WEAPONS.StateName[id] or 'Idle'
end

-- Uniform animation lookup. `animProfile` is e.g. "ak74".
function XRAY_WEAPONS.Anim(profile, seq)
    local set = XRAY_WEAPONS.Animations and XRAY_WEAPONS.Animations[profile]
    if not set then return nil end
    return set[seq]
end

function XRAY_WEAPONS.AnimDuration(profile, seq, fallback)
    local a = XRAY_WEAPONS.Anim(profile, seq)
    if a and a.duration then return a.duration end
    return fallback or 0.3
end
