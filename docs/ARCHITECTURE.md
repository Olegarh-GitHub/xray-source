# Архитектура xray_weapons

Самостоятельный оружейный фреймворк для Garry's Mod на GLua, вдохновлённый
X-Ray Engine и OLR 2.5. Не использует ARC9/ArcCW/TFA/CW 2.0 и т.п.

## Структура

```text
xray_weapons/
├── lua/
│   ├── autorun/
│   │   └── xray_weapons_init.lua       # include-порядок, ключи/конкоманды, кеши
│   ├── xray/weapons/
│   │   ├── sh_config.lua               # константы, единицы, утилиты
│   │   ├── sh_state.lua                # имена состояний, таблица переходов, длительности
│   │   ├── sh_ballistics.lua           # _nrand, random_dir, расчёт дисперсии
│   │   ├── sh_ammo.lua                 # описания патронов OLR (FMJ/AP, VOG-25)
│   │   ├── sh_attachments.lua          # глушитель/оптика/подствольник, модификаторы
│   │   ├── sh_animations.lua           # сгенерированная таблица sequence/duration
│   │   ├── sh_sounds.lua               # sound.Add и таблицы звуков
│   │   ├── cl_inertion.lua             # CHudItem::UpdateHudInertion
│   │   ├── cl_bobbing.lua              # CEffectorBobbing
│   │   ├── cl_recoil.lua               # CWeaponShotEffector
│   │   ├── cl_scope.lua                # FOV, zoom pose, 2D-сетка прицела
│   │   ├── cl_effects.lua              # вспышка, дым, гильзы, попадания
│   │   └── sv_damage.lua               # серверный урон/патроны/эффекты
│   └── weapons/
│       ├── xray_base/                  # общий FSM, viewmodel, сеть, API
│       ├── xray_base_magazined/        # магазин, режимы огня, перезарядка
│       ├── xray_base_grenade/          # подствольный гранатомёт
│       └── xray_test_rifle/            # тестовое оружие: AK-74 (OLR 2.5)
├── models/olr/weapons/                 # HUD и worldmodel
├── materials/models/olr/weapons/       # VMT/VTF
├── sound/xray_weapons/ak74/            # WAV из OLR OGG
├── tools/                              # сборка ассетов (Blender + studiomdl)
└── docs/                               # этот файл и XRAY_RESEARCH.md
```

## Слои

### `sh_*` — общие данные и математика
Без состояния сущностей. Конфигурация конкретного оружия лежит в его SWEP
(`SWEP.Config`), а не в базовом классе. `sh_config.lua` задаёт единицы:
`XRAY_WEAPONS.UNITS_PER_METRE = 39.37`, конвертацию метров/радиан.

### `cl_*` — клиентское ощущение
- `cl_inertion.lua`: хранит `lastDir` на оружии, возвращает смещение в
  camera-space по формулам `UpdateHudInertion`.
- `cl_bobbing.lua`: по состоянию движения владельца (скорость, присед, бег,
  прицеливание, земля) считает `time`/`reminderFactor` и амплитуду с
  параметрами `bobbing_effector` из OLR.
- `cl_recoil.lua`: состояние `(vert, horz)` в радианах, `Shot(angle)` и
  `Update(dt)` 1:1 с `CWeaponShotEffector`; применяется к `EyeAngles` дельтой,
  чтобы возврат к исходному прицелу был автоматическим.
- `cl_scope.lua`: `aimFactor` 0..1, FOV (`scope_fov`/`iron_fov`), zoom pose
  viewmodel'а (`zoom_offset`, `zoom_rotate_x/y`) и 2D-сетка/затемнение при
  наличии оптики.
- `cl_effects.lua`: вспышка/дым по muzzle attachment, гильзы (`shell_545`,
  процедурная латунная гильза) с ограничением количества и времени жизни,
  декали/частицы попаданий.
- Визуальная отдача viewmodel (`Recoil.GetViewKick`) дополняет камерную отдачу
  X-Ray: короткий подброс вверх/назад с затуханием; камерная отдача полностью
  соответствует формулам `CWeaponShotEffector`.

### `sv_*` — серверная авторитетность
- `sv_damage.lua`: расчёт урона/импульса с учётом патрона и дополнений,
  применение `FireBullets`-параметров, выдача патронов, проверка допустимости
  действий, синхронизация состояния через NetworkVar.

### SWEP-иерархия

```text
xray_base
  └── xray_base_magazined
        ├── xray_base_grenade        (миксин для подствольника)
        └── xray_test_rifle          (AK-74)
```

- **`xray_base`**: `SetupDataTables`, `FSM` (`SetXrayState`, `TickState`),
  `GetViewModelPosition` (композиция inertion + bobbing + recoil + zoom),
  `PlayVMAnim`, `UpdateBodygroups`, `ApplyAttachmentMask`, сетевые конкоманды,
  API `GetWeaponState/RestoreWeaponState`, `GetNPCAdapter()`.
- **`xray_base_magazined`**: магазин (`Clip1`), одиночный/автоматический огонь,
  перезарядка по таймеру анимации, переключение режима, осечки/износ,
  звуки и анимации состояний, выбор типа патронов.
- **`xray_base_grenade`**: режим подствольника (`GrenadeClear`,
  `GrenadeReload`, `GrenadeFire`), отдельный боезапас гранат, переключение
  `switch_grenade` / `switch_grenade_off`.
- **`xray_test_rifle`**: только конфигурация AK-74 (`Config`), ссылки на
  модели/звуки/анимации/дополнения. Никакой логики, специфичной для оружия.

## Конечный автомат

Состояния (строковые имена в Lua, целочисленные id в NetworkVar):

`Idle`, `Showing`, `Hiding`, `Fire`, `Reload`, `Misfire`, `Empty`,
`SwitchingMode`, `GrenadeReload`, `GrenadeFire`.

Правила:
- `FireStart` запрещён в `Showing`, `Hiding`, `Reload`, `Misfire`,
  `SwitchingMode`, `GrenadeReload`, `GrenadeFire`.
- Переходы, привязанные к анимации (`Reload`, `Showing`, `Hiding`,
  `SwitchingMode`, `GrenadeReload`), завершаются по длительности моции из
  `sh_animations.lua` (`frames / (30 * speed)`), а не по произвольным числам.
- Повторный запуск события из того же состояния игнорируется (`stateId`
  и `stateEndTime`).
- Сервер хранит авторитетное состояние; клиент проигрывает анимации
  предсказанно и выравнивает их по NetworkVar при расхождении.

## Сеть и prediction

- Сервер: `NetworkVar`: `XrayStateId` (Int), `AttachmentMask` (Int),
  `FireMode` (Int), `AmmoType` (Int), `Grenades` (Int), `Condition` (Float),
  `Jammed` (Bool). Ammo магазина — стандартный предсказываемый `Clip1`.
- `PrimaryAttack` — серверный метод: клиент по нажатию отправляет сетевую
  команду `attack`, сервер проверяет `CanFire`, расходует патроны, вызывает
  `FireBullets`, увеличивает `XrayShotSeq` и рассылает звук.
- Перезарядка: сервер запускает состояние `Reload` и по истечении длительности
  sequence переносит патроны из резерва; sequence запускается с сервера через
  `VM:SendViewModelMatchingSequence` (клиентский `SetSequence` оставляет
  модель на нулевом кадре). Стрельба заблокирована `SetNextPrimaryFire` на
  время анимации.
- Модель вьюмодели компилируется с локальными осями +X вправо, +Y вперёд,
  +Z вверх. `GetViewModelPosition` строит позу через базис камеры и
  извлекает углы сущности (`ViewAnglesFromCamera`), а не складывает
  `eyeAngles + Angle(...)`, поэтому камера корректно следует за pitch/yaw/roll
  без вращения оружия вокруг оси. Aim-поза AK-74 (`zoomPose`) подобрана по
  геометрии целика/мушки в модели.
- Для AK-74 `inertion.enabled=false` как в OLR `[wpn_ak74_hud]
  allow_inertion = false`. Рука и рукав в HUD-модели сохранены полностью.
- FOV: база камеры 65 (в `Config.baseFov`), железный прицел 60, оптика 50.
  `Scope.Reset` сбрасывает кэш FOV, чтобы база применялась заново после
  повторного взятия оружия.
- Muzzle flash: OLR `pfx_flame_01.dds` -> `xray_weapons/muzzle_flash`;
  спрайт рисуется в `PostDrawViewModel` (проекция вьюмодели, а не мировой
  рендер) по локальной точке ствола. Гильзы и свет используют те же
  локальные точки модели, трансформированные через
  `GetViewmodelWorldTransform`; `GetBonePosition` в SP не используется, так
  как отдаёт то world-, то model-space координаты.
- Управление: ЛКМ — огонь, ПКМ — прицел, R — перезарядка, T — режим
  огня/гранатомёт, N — патроны FMJ/AP, K — оптика, L — глушитель,
  O — подствольник. В singleplayer `PlayerButtonDown` в CLIENT не
  вызывается, а `bind` заблокирован для Lua, поэтому хоткеи опрашиваются
  через `input.IsKeyDown` в клиентском `Think` с фронтом нажатия; запрос
  уходит серверу и валидируется по активному оружию. При вводе в чат/консоль
  хоткеи подавлены.
  Дублирующие конкоманды: `xray_cycle_mode`, `xray_cycle_ammo`,
  `xray_attach <scope|silencer|launcher> [0|1|toggle]`.
- Выстрел, звук, урон и патроны серверные; клиент получает событие выстрела
  через счётчик `XrayShotSeq` и проигрывает sequence `shoot`, визуальный
  кик viewmodel, отдачу камеры, вспышку и гильзу. Это исключает рассинхрон и
  двойные звуки/анимации.
- Дисперсия: `fire_dispersion_base` (0.05° * k_disp патрона) + дисперсия
  актёра из `creatures/actor.ltx` (`disp_base=0.8°`, `disp_aim=0.04°`,
  скорость/бег/присед, коэффициенты PDM из `w_ak74.ltx`); при прицеливании
  используется `disp_aim`.

## Дополнения

Один битовый `AttachmentMask`: `1=scope`, `2=silencer`, `4=launcher`.
- Влияние на параметры — в `sh_attachments.lua` (`Apply`): звук, вспышка,
  `hit_power`/`speed`/`fire_distance` (глушитель), FOV/сетка (оптика),
  наличие гранатомёта.
- Внешний вид: bodygroups HUD-модели (`scope`, `silencer`, `launcher`,
  `grenade`) и worldmodel (`launcher`, `scope`, `silencer`, `magazine`).
- Позиция и ориентация world-модели строятся каждую отрисовку как в X-Ray
  `CWeapon::UpdateXForm()`: по костям `bip01_r_finger1` и
  `bip01_l_finger1` (при перезарядке/клине — `bip01_r_finger11`)
  вычисляется Basis `(D, N, R)` и применяется OLR-смещение
  `{-0.026, -0.172, 0}` из `w_ak74.ltx` (оси X-Ray: X влево, Y вверх,
  Z вперёд). `anim_attachment_RH` оставлен fallback-ом для плеермоделей без
  этих костей.
- Никаких произвольных слотов/аксессуаров.

## API для будущих модулей

- `XRAY_WEAPONS.RegisterWeapon(class, profile)` — регистрация профиля.
- `SWEP:GetXrayState()` / `SWEP:RestoreXrayState(tbl)` — сериализация
  состояния экземпляра: класс, uid, состояние, боезапас, тип патронов,
  дополнения, режим.
- `SWEP:GetNPCAdapter()` — таблица методов без клиентского viewmodel
  (`CanFire`, `FireOnce`, `Reload`, `SetFireMode`) для будущего `xray_ai`.
- События на `hook.Run`: `XrayWeaponStateChanged`, `XrayWeaponFired`,
  `XrayWeaponReloaded` — для `xray_inventory`, `xray_movement`, `xray_core`.
- `xray_movement` сможет подписываться на `XRAY_WEAPONS.BobbingState(ply)`,
  не вмешиваясь во внутренние поля SWEP.

## Проверка

1. Ассеты: `python tools/build_ak74.py` — Blender-экспорт 28 моций, WAV,
   VMT/VTF, `studiomdl`, упаковка, генерация `sh_animations.lua`.
   Третьеличный `wpn_ak74.mdl` компилируется заново из SMD OLR с отдельной
   `idle`-sequence, в которой корень повёрнут на −90°: studiomdl сам добавляет
   +90° к корневой анимации, из-за чего старый готовый MDL в игре вращал
   worldmodel влево на 90°. Сборщик проверяет, что rest-pose и `idle` корня
   остались единичными.
2. Синтаксис Lua и наличие файлов — статически (`luac`/`python` проверка).
3. Живой тест GMod (проверено 2026-12-18): временные `zz_xray_test*.lua`
   создают AK-74, выдают патроны, реальными `+attack` / `+reload` /
   `+attack2` и сетевыми командами проверяют sequence `shoot`/`reload`/`idle_*`,
   FOV 50↔90, bodygroups 1..4, world bodygroups, переключение дополнений,
   гранатомёт, осечку; результаты пишутся в `garrysmod/data/zz_xray_*.txt`.
   Временные файлы удаляются после теста; ошибок Lua нет.
