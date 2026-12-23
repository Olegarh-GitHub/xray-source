-- xray_weapons shared entry point: loads framework modules, client modules,
-- key bindings and the net command channel.
AddCSLuaFile()

XRAY_WEAPONS = XRAY_WEAPONS or {}

local SHARED_MODULES = {
    'xray/weapons/sh_config.lua',
    'xray/weapons/sh_state.lua',
    'xray/weapons/sh_ballistics.lua',
    'xray/weapons/sh_ammo.lua',
    'xray/weapons/sh_attachments.lua',
    'xray/weapons/sh_sounds.lua',
    'xray/weapons/sh_animations.lua',
    'xray/weapons/cl_recoil.lua',
}

local CLIENT_MODULES = {
    'xray/weapons/cl_settings.lua',
    'xray/weapons/cl_stalker_font_data.lua',
    'xray/weapons/cl_stalker_font.lua',
    'xray/weapons/cl_pickup.lua',
    'xray/weapons/cl_inertion.lua',
    'xray/weapons/cl_bobbing.lua',
    'xray/weapons/cl_scope.lua',
    'xray/weapons/cl_effects.lua',
    'xray/weapons/cl_wm_debug.lua',
}

for _, f in ipairs(SHARED_MODULES) do
    if SERVER then AddCSLuaFile(f) end
    include(f)
end
for _, f in ipairs(CLIENT_MODULES) do
    if SERVER then AddCSLuaFile(f) end
end
if SERVER then
    util.AddNetworkString('xray_weapons_cmd')
    AddCSLuaFile('xray/weapons/sv_damage.lua')
    include('xray/weapons/sv_damage.lua')
else
    for _, f in ipairs(CLIENT_MODULES) do
        include(f)
    end
end

if CLIENT then
    local function sendCmd(cmd, a, b)
        net.Start('xray_weapons_cmd')
        net.WriteString(cmd)
        net.WriteString(a or '')
        net.WriteString(b or '')
        net.SendToServer()
    end
    XRAY_WEAPONS.SendCommand = sendCmd

    concommand.Add('xray_cycle_mode', function()
        sendCmd('cycle_mode')
    end)
    concommand.Add('xray_cycle_ammo', function()
        sendCmd('cycle_ammo')
    end)
    concommand.Add('xray_attach', function(ply, cmd, args)
        local name = args[1]
        local on = args[2] or 'toggle'
        if name and name ~= '' then
            sendCmd('attach', name, on)
        end
    end)
    concommand.Add('xray_reset', function()
        sendCmd('reset')
    end)

    -- Unbound keys do not reach PlayerButtonDown on a listen server, and bind
    -- is a blocked console command for RunConsoleCommand. Poll the raw key
    -- state on the client instead; this works in singleplayer and multiplayer
    -- without touching the user's key bindings.
    -- Attachments are no longer conjured by keys: K/L were removed with the
    -- inventory subsystem. Scope/silencer/launcher are picked up as items and
    -- installed through the OLR-style inventory (I).
    local hotkeys = {
        { key = KEY_T, cmd = 'cycle_mode' },
        { key = KEY_N, cmd = 'cycle_ammo' },
    }
    local keyState = {}
    local chatOpen = false
    hook.Add('StartChat', 'XrayWeapons.Keys', function() chatOpen = true end)
    hook.Add('FinishChat', 'XrayWeapons.Keys', function() chatOpen = false end)
    hook.Add('Think', 'XrayWeapons.Keys', function()
        if not IsValid(LocalPlayer()) then return end
        local blocked = chatOpen or gui.IsConsoleVisible()
            or (IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible())
        if blocked then
            for _, h in ipairs(hotkeys) do keyState[h.key] = input.IsKeyDown(h.key) end
            return
        end
        for _, h in ipairs(hotkeys) do
            local down = input.IsKeyDown(h.key)
            if down and not keyState[h.key] then
                sendCmd(h.cmd, h.a or '', h.b or '')
            end
            keyState[h.key] = down
        end
    end)
else
    CreateConVar('xray_weapons_debug', '0', FCVAR_ARCHIVE, 'Разрешить отладочную команду сброса оружия (только для админов)')

    hook.Add('PlayerDeath', 'XrayWeapons.CancelStates', function(ply)
        if not IsValid(ply) then return end
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.OnXrayOwnerDied then
            wep:OnXrayOwnerDied()
        end
    end)

    net.Receive('xray_weapons_cmd', function(len, ply)
        local cmd = net.ReadString()
        local a = net.ReadString()
        local b = net.ReadString()
        if not IsValid(ply) then return end
        if type(cmd) ~= 'string' or #cmd > 32 or #a > 32 or #b > 32 then return end

        if cmd == 'pickup' then
            if not ply:IsPlayer() or not ply:Alive() then return end
            local idx = tonumber(a)
            local ent = idx and Entity(idx) or NULL
            if not IsValid(ent) or not ent.TryPickup then return end
            local info = XRAY_WEAPONS.PickupInfo and XRAY_WEAPONS.PickupInfo[ent:GetClass()]
            if not info and XRAY_INVENTORY and XRAY_INVENTORY.PickupInfo then
                info = XRAY_INVENTORY.PickupInfo[ent:GetClass()]
            end
            if not info then return end
            local center = ent:WorldSpaceCenter()
            local units = XRAY_WEAPONS.UnitsPerMetre or 39.37
            -- Same OLR constraints as the client: 2 m from actor, 1 m
            -- perpendicular to the view ray (+ small latency margin).
            if (center - ply:GetPos()):LengthSqr() > (2 * units + 10) ^ 2 then return end
            local eye = ply:GetShootPos()
            local delta = center - eye
            local dist = delta:Length()
            if dist < 1 then return end
            local dot = ply:GetAimVector():Dot(delta / dist)
            if dot <= 0 then return end
            local perp = math.sqrt(math.max(0, dist * dist - (dist * dot) ^ 2))
            if perp > 1 * units + 10 then return end
            local tr = util.TraceLine({
                start = eye,
                endpos = center,
                filter = ply,
                mask = MASK_SOLID,
            })
            if tr.Hit and tr.Entity ~= ent then return end
            ent:TryPickup(ply)
            return
        end

        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.HandleXrayCommand and wep:GetOwner() == ply then
            wep:HandleXrayCommand(cmd, a, b)
        end
    end)
end
