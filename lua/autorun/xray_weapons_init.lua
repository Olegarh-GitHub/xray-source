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
}

local CLIENT_MODULES = {
    'xray/weapons/cl_inertion.lua',
    'xray/weapons/cl_bobbing.lua',
    'xray/weapons/cl_recoil.lua',
    'xray/weapons/cl_scope.lua',
    'xray/weapons/cl_effects.lua',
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

    hook.Add('PlayerButtonDown', 'XrayWeapons.Keys', function(ply, key)
        if ply ~= LocalPlayer() then return end
        if not IsFirstTimePredicted() then return end
        if key == KEY_J then
            RunConsoleCommand('xray_cycle_mode')
        elseif key == KEY_N then
            RunConsoleCommand('xray_cycle_ammo')
        elseif key == KEY_K then
            sendCmd('attach', 'scope', 'toggle')
        elseif key == KEY_L then
            sendCmd('attach', 'silencer', 'toggle')
        elseif key == KEY_P then
            sendCmd('attach', 'launcher', 'toggle')
        end
    end)
else
    net.Receive('xray_weapons_cmd', function(len, ply)
        local cmd = net.ReadString()
        local a = net.ReadString()
        local b = net.ReadString()
        if not IsValid(ply) then return end
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and wep.HandleXrayCommand then
            wep:HandleXrayCommand(cmd, a, b)
        end
    end)
end
