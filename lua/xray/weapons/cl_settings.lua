-- Client-tunable camera / viewmodel / recoil / HUD parameters.
-- Every tunable lives in a saved client convar `xray_wpn_<id>`. A convar that
-- still holds its default value is treated as "no override", so each weapon's
-- Config stays authoritative until the user actually moves a slider.
XRAY_WEAPONS = XRAY_WEAPONS or {}
XRAY_WEAPONS.Client = XRAY_WEAPONS.Client or {}

local Settings = {}
XRAY_WEAPONS.Client.Settings = Settings

-- label / default / min / max / decimals. Defaults match the AK-74 (the only
-- spawnable weapon); other weapons keep their own Config values until edited.
local SCHEMA = {
    { section = 'Камера / FOV', id = 'baseFov', label = 'Базовый FOV', default = 65, min = 40, max = 110, dec = 0 },
    { id = 'ironFov', label = 'FOV в механическом прицеле', default = 60, min = 20, max = 100, dec = 0 },
    { id = 'scopeZoomFactor', label = 'FOV оптики (меньше = сильнее зум)', default = 18.2, min = 5, max = 80, dec = 1 },
    { id = 'zoomRotateTime', label = 'Время перехода прицела, с', default = 0.2, min = 0.05, max = 1.0, dec = 2 },

    { section = 'Поза при прицеливании', id = 'zoom_offset_r', label = 'Смещение вправо, м', default = -0.1528, min = -0.5, max = 0.5, dec = 4 },
    { id = 'zoom_offset_u', label = 'Смещение вверх, м', default = 0.04313, min = -0.5, max = 0.5, dec = 4 },
    { id = 'zoom_offset_f', label = 'Смещение вперёд, м', default = 0.00502, min = -0.5, max = 0.5, dec = 4 },
    { id = 'zoom_pitch', label = 'Наклон (pitch), °', default = 0.17728, min = -30, max = 30, dec = 3 },
    { id = 'zoom_yaw', label = 'Поворот (yaw), °', default = -0.99265, min = -30, max = 30, dec = 3 },
    { id = 'zoom_roll', label = 'Крен (roll), °', default = 0, min = -30, max = 30, dec = 3 },

    { section = 'Прицел подствольника (ГП)', id = 'grenadeFov', label = 'FOV прицеливания ГП', default = 60, min = 20, max = 100, dec = 0 },
    { id = 'grenade_zoom_offset_r', label = 'Смещение вправо, м', default = -0.0896, min = -0.5, max = 0.5, dec = 4 },
    { id = 'grenade_zoom_offset_u', label = 'Смещение вверх, м', default = -0.1316, min = -0.5, max = 0.5, dec = 4 },
    { id = 'grenade_zoom_offset_f', label = 'Смещение вперёд, м', default = 0.12, min = -0.5, max = 0.5, dec = 4 },
    { id = 'grenade_zoom_pitch', label = 'Наклон (pitch), °', default = 10.886, min = -60, max = 60, dec = 3 },
    { id = 'grenade_zoom_yaw', label = 'Поворот (yaw), °', default = 0.819, min = -60, max = 60, dec = 3 },
    { id = 'grenade_zoom_roll', label = 'Крен (roll), °', default = 0, min = -60, max = 60, dec = 3 },

    { section = 'Вьюмодель', id = 'vm_offset_r', label = 'Смещение вправо, м', default = 0.04, min = -0.5, max = 0.5, dec = 4 },
    { id = 'vm_offset_u', label = 'Смещение вверх, м', default = -0.03, min = -0.5, max = 0.5, dec = 4 },
    { id = 'vm_offset_f', label = 'Смещение вперёд, м', default = -0.02, min = -0.5, max = 0.5, dec = 4 },
    { id = 'vm_angle_p', label = 'Наклон (pitch), °', default = 0, min = -60, max = 60, dec = 2 },
    { id = 'vm_angle_y', label = 'Поворот (yaw), °', default = 0, min = -60, max = 60, dec = 2 },
    { id = 'vm_angle_r', label = 'Крен (roll), °', default = 0, min = -60, max = 60, dec = 2 },
    { id = 'inertion_scale', label = 'Сила инерции', default = 1.0, min = 0, max = 3, dec = 2 },
    { id = 'bobbing_scale', label = 'Сила покачивания', default = 1.0, min = 0, max = 3, dec = 2 },

    { section = 'Отдача (вид вьюмодели)', id = 'recoil_view_pitch', label = 'Подброс вверх за выстрел, °', default = 0.9, min = 0, max = 5, dec = 2 },
    { id = 'recoil_view_pitch_inc', label = 'Прирост подброса за выстрел, °', default = 0.25, min = 0, max = 3, dec = 2 },
    { id = 'recoil_view_yaw', label = 'Случайный увод в сторону, °', default = 0.25, min = 0, max = 3, dec = 2 },
    { id = 'recoil_view_back', label = 'Отъезд назад за выстрел, юниты', default = 1.2, min = 0, max = 8, dec = 2 },
    { id = 'recoil_view_recover', label = 'Скорость возврата', default = 14, min = 1, max = 40, dec = 1 },

    { section = 'Модель в руках (третье лицо)', id = 'wm_offset_r', label = 'Смещение по X модели OLR (влево +), м', default = 0, min = -0.5, max = 0.5, dec = 4 },
    { id = 'wm_offset_u', label = 'Смещение по Y (вверх +), м', default = -0.172, min = -0.5, max = 0.5, dec = 4 },
    { id = 'wm_offset_f', label = 'Смещение по Z (вперёд +), м', default = 0, min = -0.5, max = 0.5, dec = 4 },
    { id = 'wm_angle_p', label = 'Наклон (pitch), °', default = 0, min = -180, max = 180, dec = 2 },
    { id = 'wm_angle_y', label = 'Поворот (yaw), °', default = 0, min = -180, max = 180, dec = 2 },
    { id = 'wm_angle_r', label = 'Крен (roll), °', default = 0, min = -180, max = 180, dec = 2 },

    { section = 'HUD', id = 'hud_iron_opacity', label = 'Прозрачность прицела (мушка)', default = 1.0, min = 0, max = 1, dec = 2 },
    { id = 'hud_scope_opacity', label = 'Прозрачность оптики', default = 1.0, min = 0, max = 1, dec = 2 },
    { id = 'hud_hint_time', label = 'Время подсказки, с (0 — скрыть)', default = 9, min = 0, max = 30, dec = 0 },
}

local BY_ID = {}
local SCHEMA_LIST = SCHEMA

for _, def in ipairs(SCHEMA) do
    def.convar = 'xray_wpn_' .. def.id
    BY_ID[def.id] = def
    if CLIENT then
        CreateClientConVar(def.convar, tostring(def.default), true, false, def.label)
    end
end

if CLIENT then
    -- Previous builds baked the raw->game yaw (-90) into the worldmodel.
    -- The finger-bone frame now computes orientation directly; clear only an
    -- old untouched default once so a deliberate later -90 remains possible.
    CreateClientConVar('xray_wpn_wm_boneframe_v1', '0', true, false,
        'Миграция настроек третьего лица X-Ray Weapons')
    local migrated = GetConVar('xray_wpn_wm_boneframe_v1')
    if migrated and migrated:GetInt() == 0 then
        local yaw = GetConVar('xray_wpn_wm_angle_y')
        if yaw and math.abs(yaw:GetFloat() + 90) <= 0.01 then
            yaw:SetFloat(0)
        end
        migrated:SetInt(1)
    end
    -- The previous default -0.026 m shifted the corrected model 2.6 cm to
    -- the right; clear only an untouched old default once.
    CreateClientConVar('xray_wpn_wm_center_v1', '0', true, false,
        'Миграция смещения worldmodel X-Ray Weapons')
    local centered = GetConVar('xray_wpn_wm_center_v1')
    if centered and centered:GetInt() == 0 then
        local offX = GetConVar('xray_wpn_wm_offset_r')
        if offX and math.abs(offX:GetFloat() + 0.026) <= 0.001 then
            offX:SetFloat(0)
        end
        centered:SetInt(1)
    end
end

-- Returns the user override for `id`, or `fallback` when the convar still holds
-- its default (weapon Config decides in that case).
function Settings.Value(id, fallback)
    local def = BY_ID[id]
    if not def then return fallback end
    local cv = GetConVar(def.convar)
    if not cv then return fallback end
    local v = cv:GetFloat()
    if math.abs(v - cv:GetDefault()) <= 1e-6 then return fallback end
    return math.Clamp(v, def.min, def.max)
end

function Settings.HasOverride(id)
    local def = BY_ID[id]
    if not def then return false end
    local cv = GetConVar(def.convar)
    if not cv then return false end
    return math.abs(cv:GetFloat() - cv:GetDefault()) > 1e-6
end

function Settings.Reset()
    for _, def in ipairs(SCHEMA_LIST) do
        local cv = GetConVar(def.convar)
        if cv then cv:SetFloat(cv:GetDefault()) end
    end
end

if CLIENT then
    CreateClientConVar('xray_wpn_fov_debug', '0', true, false, 'Логировать изменения FOV в консоль')
    concommand.Add('xray_wpn_reset', function()
        Settings.Reset()
        print('[xray_weapons] настройки камеры/оружия сброшены к значениям по умолчанию')
    end)

    local function buildPanel(panel)
        panel:ClearControls()
        panel:Help('Ползунки меняют параметры сразу и сохраняются. Значения по умолчанию возвращает кнопка внизу.')
        for _, def in ipairs(SCHEMA_LIST) do
            if def.section then
                panel:Help('')
                panel:Help('— ' .. def.section .. ' —')
            end
            panel:NumSlider(def.label, def.convar, def.min, def.max, def.dec)
        end
        panel:Help('')
        panel:Button('Сбросить настройки', 'xray_wpn_reset')
    end

    hook.Add('PopulateToolMenu', 'XrayWeapons.Editor', function()
        spawnmenu.AddToolMenuOption('Utilities', 'X-Ray Weapons', 'xray_wpn_editor',
            'Камера и оружие', '', '', buildPanel)
    end)
end
