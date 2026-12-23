-- Opt-in diagnostic overlay for the third-person world model. It draws the
-- finger-bone weapon vector D, the player eye basis, and the final render
-- basis together, so an in-game screenshot can distinguish a wrong D from a
-- wrong QAngle conversion without changing gameplay. Enable with the client
-- console command `xray_wm_debug 1` or `xray_wm_debug` to toggle.
XRAY_WEAPONS = XRAY_WEAPONS or {}

CreateClientConVar('xray_wm_debug', '0', true, false,
    'Показывать отладочные векторы worldmodel АК-74 в третьем лице')

local function boneData(ply, name)
    if not name or not ply.LookupBone or not ply.GetBonePosition then return nil end
    local id = ply:LookupBone(name)
    if not id then return nil end
    local pos, ang = ply:GetBonePosition(id)
    if not pos then return nil end
    return pos, ang
end

local function v3(v)
    return string.format('(%.2f, %.2f, %.2f)', v.x, v.y, v.z)
end

local function relative(v, fwd, right, up)
    return string.format('(fwd %.2f, right %.2f, up %.2f)',
        v:Dot(fwd), v:Dot(right), v:Dot(up))
end

local function collectDebug()
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) or not wep.GetWorldModelTransform then return end

    local cfg = (wep.Config and wep.Config.worldmodel) or {}
    local rPos, rAng = boneData(ply, cfg.handBone or 'bip01_r_finger1')
    local lPos = boneData(ply, cfg.supportBone or 'bip01_l_finger1')
    local reloadPos = boneData(ply, cfg.reloadBone or 'bip01_r_finger11')
    local outPos, outAng = wep:GetWorldModelTransform(ply)
    if not rPos or not rAng or not lPos or not outPos or not outAng then return end

    local eye = ply:EyeAngles()
    local efwd, eright, eup = eye:Forward(), eye:Right(), eye:Up()
    local D = (lPos - rPos):GetNormalized()
    local angFwd, angRight, angUp = outAng:Forward(), outAng:Right(), outAng:Up()
    local state = wep.GetStateName and wep:GetStateName() or '?'

    local lines = {
        string.format('[WM debug] state=%s eyeYaw=%.1f eyePitch=%.1f',
            tostring(state), eye.y, eye.p),
        string.format('  rFinger1=%s lFinger1=%s rFinger11=%s',
            v3(rPos), v3(lPos), reloadPos and v3(reloadPos) or 'nil'),
        string.format('  D=%s  relative eye %s', v3(D), relative(D, efwd, eright, eup)),
        string.format('  bone rAng F=%s R=%s U=%s',
            relative(rAng:Forward(), efwd, eright, eup),
            relative(rAng:Right(), efwd, eright, eup),
            relative(rAng:Up(), efwd, eright, eup)),
        string.format('  outAng F=%s  relative eye %s',
            v3(angFwd), relative(angFwd, efwd, eright, eup)),
        string.format('  outAng R=%s U=%s',
            relative(angRight, efwd, eright, eup),
            relative(angUp, efwd, eright, eup)),
        string.format('  outPos=%s', v3(outPos)),
    }
    return {
        ply = ply,
        rPos = rPos,
        lPos = lPos,
        rAng = rAng,
        outPos = outPos,
        outAng = outAng,
        efwd = efwd,
        eyePos = ply:GetShootPos(),
        lines = lines,
    }
end

local function printDebug()
    local data = collectDebug()
    if not data then
        print('[WM debug] no held X-Ray weapon / missing finger bones')
        return
    end
    for _, line in ipairs(data.lines) do
        print(line)
    end
end

concommand.Add('xray_wm_debug', function(_, _, args)
    local cv = GetConVar('xray_wm_debug')
    if not cv then return end
    if #args > 0 then
        local value = tostring(args[1]):lower()
        cv:SetBool(value == '1' or value == 'on' or value == 'true')
    else
        cv:SetBool(not cv:GetBool())
    end
    print('[WM debug] ' .. (cv:GetBool() and 'ON' or 'OFF'))
    if cv:GetBool() then printDebug() end
end)
concommand.Add('xray_wm_print', printDebug)

hook.Add('HUDPaint', 'XrayWeapons.WMDebug', function()
    local cv = GetConVar('xray_wm_debug')
    if not cv or not cv:GetBool() then return end
    local data = collectDebug()
    if not data then return end
    for i, line in ipairs(data.lines) do
        draw.SimpleText(line, 'DermaDefault', 16, 16 + (i - 1) * 15,
            Color(255, 235, 120, 235), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end
end)

hook.Add('PostDrawTranslucentRenderables', 'XrayWeapons.WMDebug', function(bDrawingDepth, bDrawingSkybox)
    -- GMod passes (bDrawingDepth, bDrawingSkybox): the previous signature
    -- treated the depth boolean as the skybox flag and returned in the main
    -- pass, so no beams appeared in the live screenshot.
    local cv = GetConVar('xray_wm_debug')
    if not cv or not cv:GetBool() or bDrawingSkybox then return end
    local data = collectDebug()
    if not data then return end

    local rPos, lPos, rAng = data.rPos, data.lPos, data.rAng
    local outPos, outAng = data.outPos, data.outAng
    -- Red: actual bone vector D used by GetWorldModelTransform.
    render.DrawLine(rPos, lPos, Color(255, 60, 60), true)
    render.DrawLine(lPos, lPos + (lPos - rPos):GetNormalized() * 64, Color(255, 60, 60), true)
    -- Green: player eye forward from the eye position.
    render.DrawLine(data.eyePos, data.eyePos + data.efwd * 64, Color(60, 255, 60), true)
    -- Bone local +Y (which enters boneLeft as -rAng:Right()).
    render.DrawLine(rPos, rPos - rAng:Right() * 40, Color(60, 150, 255), true)
    -- Yellow: rendered weapon +X axis, magenta/orange: its right/up axes.
    render.DrawLine(outPos, outPos + outAng:Forward() * 96, Color(255, 235, 50), true)
    render.DrawLine(outPos, outPos + outAng:Right() * 48, Color(255, 60, 255), true)
    render.DrawLine(outPos, outPos + outAng:Up() * 48, Color(255, 150, 60), true)
end)
