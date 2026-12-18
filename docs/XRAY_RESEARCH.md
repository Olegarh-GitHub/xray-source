# X-Ray research — OLR 2.5 / X-Ray weapon architecture

Исследование выполнено по локальным материалам этой машины (2026-12-18).

## Источники

| Что | Путь |
|---|---|
| Исходники X-Ray (OLR 3.0 fork) | `F:/OLR-research/olr3/src/xray/xr_3da/xrGame/` |
| Локальная OLR 2.5 | `F:/Games/STALKER-OLR25/gamedata/` |
| Конфиги оружия OLR 2.5 | `gamedata/config/weapons/*.ltx` |
| Эффекторы камеры | `gamedata/config/misc/effectors.ltx` |
| HUD-модель AK-74 с моциями | `gamedata/meshes/weapons/ak74/wpn_ak74_hud.ogf` |
| Пайплайн порта OLR→Source | `F:/Games/STALKER-OLR25/.ai/porting.md` |

OLR 3.0 — не OLR 2.5. Все числовые параметры оружия, звуки, имена анимаций и
HUD-модель взяты из установленной OLR 2.5; исходники OLR 3.0 использованы
только как инженерный ориентир по структуре классов и порядку вызовов.

## Изученные файлы X-Ray

- `Weapon.cpp/.h` — `CWeapon::LoadFireParams`, `UpdateHudAdditonal`,
  `UpdateXForm`, `UpdateHUDAddonsVisibility`, `UpdateAddonsVisibility`,
  `CheckForMisfire`, `GetConditionMisfireProbability`, `UpdateFireDependencies_internal`
- `WeaponMagazined.cpp/.h` — `Load`, `FireStart/FireEnd`, `TryReload`,
  `ReloadMagazine`, `OnStateSwitch`, `UpdateCL`, `state_Fire`, `OnShot`,
  `OnAnimationEnd`, `switch2_*`, `PlayAnim*`, `SwitchMode`, `InitAddons`,
  `ApplySilencerKoeffs`, `OnZoomIn/Out`
- `WeaponHUD.cpp` — `motion_length`, `animPlay`, `Update`, `StopCurrentAnim`
- `HudItem.cpp` — `UpdateHudPosition`, `UpdateHudInertion`, `UpdateHudAdditonal`
- `WeaponDispersion.cpp` — `GetFireDispersion`, `GetConditionDispersionFactor`
- `WeaponFire.cpp` — `random_dir` (_nrand), `FireTrace`, `OnShot`
- `EffectorBobbing.cpp` — формула шага/бега/приседания
- `EffectorShot.cpp` — накопление и релаксация отдачи камеры
- `EffectorZoomInertion.cpp` — покачивание прицела в zoom
- `WeaponAK74.cpp`, `Actor_Weapon.cpp`, `HudSound.cpp`, `HUDCrosshair.cpp`,
  `Level_Bullet_Manager.cpp`

## Извлечённые модели поведения

### 1. HUD inertion (`CHudItem::UpdateHudInertion`)

Константы X-Ray (метры, радианы):

- `PITCH_OFFSET_R = 0.017`, `PITCH_OFFSET_N = 0.012`, `PITCH_OFFSET_D = 0.02`
- `ORIGIN_OFFSET = -0.05`
- `TENDTO_SPEED = 5.0`

Алгоритм:

1. `diff = camera.k - last_dir`; угол между направлениями ограничивается `PI/2`.
2. `last_dir += diff * (TENDTO_SPEED * dt)` — экспоненциальное следование.
3. `origin += diff * ORIGIN_OFFSET` — оружие отстаёт от поворота камеры.
4. Компенсация наклона: `origin += k*(-pitch*0.02) + i*(-pitch*0.017) + j*(-pitch*0.012)`.
5. Выключается флагом `allow_inertion = false` в HUD-секции (у AK-74 в OLR
   выключен; мы храним флаг в конфиге и по умолчанию включаем как часть
   ощущения, чтобы её можно было отключить конфигом).

### 2. Bobbing (`CEffectorBobbing`)

`gamedata/config/misc/effectors.ltx`:

- `run_amplitude = 0.0075`, `walk_amplitude = 0.005`, `limp_amplitude = 0.011`
- `run_speed = 10.0`, `walk_speed = 7.0`, `limp_speed = 6.0`
- `CROUCH_FACTOR = 0.75`, `SPEED_REMINDER = 5.0`

Формула: `fTime += dt`; `fReminderFactor` линейно стремится к 1 при движении и
к 0 в покое со скоростью 5/с; при движении:
`ST = speed * fTime * k`, `_sinA = abs(sin(ST)*A) * reminder`,
`_cosA = cos(ST)*A * reminder`; смещение по вертикали `p.y += _sinA`, поворот
камеры на `dangle = (_cosA, _sinA, _cosA)` (HPB). При прицеливании амплитуда
уменьшается. В Source применяется к viewmodel, а не ко всему кадру.

### 3. Отдача (`CWeaponShotEffector`)

Параметры AK-74 OLR 2.5: `cam_relax_speed = 15`, `cam_dispersion = 0.15°`,
`cam_dispersion_inc = 0.3°`, `cam_dispertion_frac = 0.9`, `cam_max_angle = 5°`,
`cam_max_angle_horz = 20°`, `cam_step_angle_horz = 1.1°`.

- `Shot(angle)`: `angle` — уже радианы (`cam_dispersion + cam_dispersion_inc * shotsFired`).
- `fAngleVert += angle*frac + rand(-1,1)*angle*(1-frac)`, clamp до `max_angle`.
- `fAngleHorz += (fAngleVert/fAngleVertMax) * rand(-1,1) * step_angle_horz`,
  clamp до `max_angle_horz`.
- `Update()`: вертикальная и горизонтальная составляющие линейно
  релаксируют к 0 со скоростью `relax_speed` (град/с) / рассчитанной
  горизонтальной скоростью за то же время `|vert|/relax_speed`.

Отдача — временное смещение направления взгляда (камера), а не постоянный
подъём прицела; при отпускании огня взгляд возвращается.

### 4. Дисперсия (`CWeapon::GetFireDispersion`, `random_dir`)

- `fire_disp = fireDispersionBase * cartridge.k_disp * (1 + fireDispersionConditionFactor*(1-condition)) + owner_disp`.
- Углы в ltx хранятся в градусах и переводятся `deg2rad` (Weapon.cpp:
  `camDispersion = deg2rad(...)`, `CShootingObject::LoadFireParams`).
- `random_dir`: `sigma = dispersion/3`; `alpha = clamp(nrand(sigma), -disp, disp)`;
  `n` — нормальное распределение через rejection sampling `_nrand`;
  `r = tan(alpha)`, случайный азимут `theta`, ортонормированный базис вокруг
  направления ствола.

### 5. Осечки (`CheckForMisfire`)

`mp = misfireProbability + (1-condition)^3 * misfireConditionK`, clamp 0..0.99;
при `condition > 0.95` вероятность 0. AK-74: `misfire_probability = 0.003`,
`misfire_condition_k = 0.05`, `condition_shot_dec = 0.0001`.
Осечка переводит оружие в `Misfire`, стрельба блокируется до перезарядки
(в X-Ray — состояние `Jammed` с анимацией `reload_jammed`, у AK-74 отдельной
анимации нет, используется `reload`).

### 6. Состояния (`CWeaponMagazined`)

X-Ray FSM: `Idle`, `Fire`, `Misfire`, `MagEmpty`, `Reload`, `Jammed`,
`Showing`, `Hiding`, `Hidden`. Перезарядка завершается по callback'у
`OnAnimationEnd`: `ReloadMagazine()` -> `SwitchState(Idle)`.
Переключение режима огня (`SwitchMode`) проигрывает `OnEmptyClick` и меняет
размер очереди: `1` (одиночный) или `-1` (автоматический).
`FireStart` blocked в `Reload/Showing/Hiding/Misfire/Jammed`.
После последнего патрона `FireEnd` автоматически запускает `Reload`, если
есть патроны.

### 7. Zoom (`CWeaponHUD` / `UpdateHudAdditonal`)

- `zoom_enabled = true`, `scope_zoom_factor = 50` (FOV в градусах).
- HUD-смещение при прицеливании: `zoom_offset`, `zoom_rotate_x/y` (радианы),
  плавный переход с фактором `m_fZoomRotationFactor` за `m_fZoomRotateTime`
  (`ROTATION_TIME` в X-Ray = 0.2 c).
- При отсутствии оптики прицеливание идёт по механическим прицелам; в OLR
  FOV zoom доступен и без оптического прицела. В реализации: с оптикой —
  FOV 50 + 2D-сетка/затемнение, без оптики — FOV 75 без сетки.
- Покачивание прицела в zoom (`CEffectorZoomInertion`): случайная цель в
  радиусе, зависящем от текущей дисперсии; `disp_min = 0.004`,
  `speed_min = 0.000005`, `zoom_aim_disp_k = 0.001`, `zoom_aim_speed_k = 0.025`,
  `delta_time = 300 ms`.

### 8. Дополнения

- `UpdateHUDAddonsVisibility`: кости `wpn_scope`, `wpn_silencer`,
  `wpn_grenade_launcher`/`wpn_launcher` показываются/скрываются по статусу.
  В HUD OGF AK-74 это отдельные группы геометрии (verified по vertex groups):
  `wpn_scope` (1476 tris), `wpn_silencer` (176), `wpn_grenade_launcher +
  wpn_grenade_targeter + wpn_grenade_trigger` (1116), `wpn_grenade` (212).
- Глушитель: `silencer_hit_power`, `silencer_hit_impulse`,
  `silencer_fire_distance`, `silencer_bullet_speed`, отдельный звук
  `snd_silncer_shot`, слабая вспышка.
- Подствольник: отдельный боезапас `grenade_class` (VOG-25 / VOG-25P),
  отдельные анимации `switch_grenade*`, `idle_g*`, `reload_grenade`,
  `shoot_grenade`, звуки `snd_shoot_grenade`, `snd_reload_grenade`.

## OLR 2.5: AK-74 (`w_ak74.ltx`)

| Параметр | Значение |
|---|---|
| `ammo_mag_size` | 30 |
| `fire_modes` | `1, -1` (одиночный, автоматический) |
| `rpm` | 600 |
| `hit_power` | 0.40 |
| `bullet_speed` | 900 м/с |
| `fire_distance` | 500 м |
| `fire_dispersion_base` | 0.05° |
| `control_inertion_factor` | 1.25 |
| `condition_shot_dec` | 0.0001 |
| `misfire_probability` / `misfire_condition_k` | 0.003 / 0.05 |
| `scope_zoom_factor` | 50 |
| `scope/silencer/grenade_launcher_status` | 2 (съёмные) |
| `hud_sect` | `wpn_ak74_hud`, `position = 0,0,0.1` |
| `zoom_offset` | `-0.1144, 0.0168, -0.115` |
| `zoom_rotate_x/y` | `0.0002 / 0.0175` |
| `allow_inertion` (HUD) | `false` в OLR 2.5 |

Патроны `ammo_5.45x39_fmj` (`k_disp=3`, `k_hit=1`, `k_impulse=0.92`,
`k_pierce=1`, `impair=1`, `buck_shot=1`) и `ammo_5.45x39_ap`
(`k_disp=2.5`, `k_hit=1`, `k_impulse=0.9`, `k_pierce=1.75`, `impair=1.02`).

## Анимации HUD AK-74

OGF содержит встроенные моции (28 шт., 55 костей, fps 30, индивидуальный
`speed`). Длительность в X-Ray: `frames / (fps * speed)`. Полная таблица —
в `lua/xray/weapons/sh_animations.lua` (генерируется из `meta.json` сборки).

| Motion | Frames | Speed | Duration, s | Loop |
|---|---:|---:|---:|---|
| idle / idle_aim / idle_grenade | 56 | 1.0 | 1.867 | да |
| idle_sprint | 20 | 1.0 | 0.667 | да |
| draw_wo_gl / draw_w_gl | 21 | 1.0 | 0.700 | нет |
| draw_grenade_mode | 36 | 2.0 | 0.600 | нет |
| holster_wo_gl / holster_w_gl | 11 | 1.0 | 0.367 | нет |
| shoot / shoot_w_gl | 11 | 2.0 | 0.183 | нет |
| reload / reload_w_gl | 91 | 1.7 | 1.784 | нет |
| reload_grenade | 56 | 1.0 | 1.867 | нет |
| shoot_grenade | 16 | 1.0 | 0.533 | нет |
| switch_grenade / switch_grenade_off | 31 | 1.5 | 0.689 | нет |

## Адаптация под Source / GMod — отличия

| X-Ray | Source / GMod |
|---|---|
| Скелетная HUD-модель OGF + OMF-моции | MDL с 55 костями; 28 sequence, свой SMD exporter (BST 5.0 не экспортирует sequences) |
| Кости видимости `wpn_scope` и др. | `$bodygroup scope/silencer/launcher/grenade` (геометрия вырезана по vertex groups) |
| Позиция HUD = camera matrix * HUD offset | `SWEP:GetViewModelPosition`, модель уже в camera-space (units = 39.37/m); для OLR HUD OGF ось модели требует доворота `yaw = -90°` |
| Камера-эффекторы bobbing/shot/zoom | клиентские модули `cl_bobbing`, `cl_recoil`, `cl_scope`, `cl_inertion`; `BobScale = SwayScale = 0` |
| Сервер-авторитетный FSM, события `GE_WPN_STATE_CHANGE` | серверные NetworkVar + счётчик выстрелов `XrayShotSeq`; клиент проигрывает анимации/эффекты по состоянию и счётчику |
| Инвентарь/патроны X-Ray | `SWEP.Primary.ClipSize`, кастомные типы патронов GMod (`game.AddAmmoType`), обычные SWEP-методы |
| `CWeaponMagazined` | `xray_base` (FSM/сеть/viewmodel) → `xray_base_magazined` (магазин, режимы, перезарядка) → `xray_test_rifle` (AK-74) |
| Частицы/гильзы X-Ray | Source-эффекты: `FireBullets`, `util.Effect`, гильзы через `ents.CreateClientProp` с лимитом времени жизни |
| Звуки `.ogg` OLR | WAV (PCM16) в `sound/xray_weapons/ak74/`, `sound.Add` |
| Worldmodel — отдельный OGF | существующий порт `wpn_ak74.mdl` с bodygroups, скопирован в аддон |

## Ограничения и честные допущения

- OLR 2.5 не является открытым исходным кодом; поведение восстановлено по
  конфигам, локальным исходникам OLR 3.0 и наблюдениям. Отдельные параметры
  (например, `ROTATION_TIME` для зума) — из OLR 3.0, не из 2.5.
- Анимации AK-74 перенесены как клипы; события/звуки/переходы X-Ray
  реализованы в Lua-логике, а не перенесены автоматически.
- Покачивание в zoom упрощено относительно `CEffectorZoomInertion`
  (сохранены параметры и характер движения, без внешнего script-контроля).
- Модель оружия от третьего лица использует уже портированный статичный
  worldmodel AK-74 с bodygroups; анимации рук/оружия в третьем лице не
  переносились.
