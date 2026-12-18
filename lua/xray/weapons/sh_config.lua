-- Shared constants and small helpers for xray_weapons.
XRAY_WEAPONS = XRAY_WEAPONS or {}

XRAY_WEAPONS.UnitsPerMetre = 39.37
-- OLR/X-Ray assets were exported 1 m = 39.37 Source units.

XRAY_WEAPONS.AttachScopes = {
    SCOPE = 1,
    SILENCER = 2,
    LAUNCHER = 4,
}
XRAY_WEAPONS.AttachNames = {
    scope = 1,
    silencer = 2,
    launcher = 4,
    gl = 4,
}

function XRAY_WEAPONS.MetreToUnits(m)
    return m * XRAY_WEAPONS.UnitsPerMetre
end

function XRAY_WEAPONS.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function XRAY_WEAPONS.Lerp(a, b, t)
    return a + (b - a) * t
end

function XRAY_WEAPONS.Approach(cur, target, rate, dt)
    local d = target - cur
    local step = rate * dt
    if math.abs(d) <= step then return target end
    if d > 0 then return cur + step end
    return cur - step
end

function XRAY_WEAPONS.AttachmentList(mask)
    local out = {}
    for name, bit in pairs({
        scope = 1, silencer = 2, launcher = 4,
    }) do
        if bit.band(mask or 0, bit) ~= 0 then out[name] = true end
    end
    return out
end
