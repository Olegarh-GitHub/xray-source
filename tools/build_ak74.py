"""Build the AK-74 HUD model, materials, sounds and Lua animation metadata.

Usage:  python tools/build_ak74.py [--skip-blender]

Pipeline:
  1. Blender: OLR wpn_ak74_hud.ogf -> SMD bodygroups + 28 animation SMDs
  2. Materials: copy/adapt already-ported OLR VTFs/VMTs into the addon
  3. World model: copy the existing ported wpn_ak74.mdl with bodygroups
  4. Sounds: convert OLR OGG files to Source WAV
  5. studiomdl: compile the animated HUD model
  6. Lua: generate lua/xray/weapons/sh_animations.lua from meta.json
"""
import argparse
import json
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

import soundfile as sf

HERE = Path(__file__).resolve().parent
ADDON = HERE.parent
BUILD = HERE / 'build' / 'ak74_hud'
OLR_GD = Path(r'F:/Games/STALKER-OLR25/gamedata')
BLENDER = Path(r'F:/SteamLibrary/steamapps/common/Blender/blender.exe')
STUDIOMDL = Path(r'E:/Steam/steamapps/common/GarrysMod/bin/studiomdl.exe')
GMOD = Path(r'E:/Steam/steamapps/common/GarrysMod/garrysmod')
OLR_WEAPONS = GMOD / 'addons' / 'olr_weapons'
OLR_PROPS = GMOD / 'addons' / 'olr_autoprops'
MODEL_SUBDIR = 'olr/weapons'

SOUNDS = {
    'draw': 'ak74_draw',
    'holster': 'generic_holster',
    'shoot': 'test_shoot',
    'empty': 'gen_empty',
    'reload': 'ak74_reload',
    'switch': 'groza_switch',
    'grenshoot': 'gen_grenshoot',
    'grenreload': 'gen_grenload',
    'silenced': 'w_ak74_shot1',
}


def run_blender_export():
    cmd = [str(BLENDER), '-b', '--python', str(HERE / 'hud_export_blender.py'),
           '--', 'weapons/ak74/wpn_ak74_hud.ogf', str(BUILD)]
    print('+', ' '.join(cmd))
    subprocess.run(cmd, check=True)


def copy_materials():
    dst = ADDON / 'materials' / 'models' / MODEL_SUBDIR
    dst.mkdir(parents=True, exist_ok=True)
    # World/HUD textures already converted for GMod by the earlier port.
    for name in ('wpn_ak74', 'wpn_upgrade'):
        src = OLR_WEAPONS / 'materials' / 'models' / MODEL_SUBDIR
        for ext in ('.vmt', '.vtf', '_bump.vtf'):
            shutil.copy2(src / (name + ext), dst / (name + ext))
    # Hands and VOG textures from the autoprops pack; rewrite VMT paths.
    for name, rel in (
        ('act_arm_perchatka', 'act/act_arm_perchatka'),
        ('wpn_vog', 'wpn/wpn_vog'),
    ):
        src_dir = OLR_PROPS / 'materials' / 'models' / rel.split('/')[0]
        shutil.copy2(src_dir / (name + '.vtf'), dst / (name + '.vtf'))
        bump = src_dir / (name + '_bump.vtf')
        if bump.exists():
            shutil.copy2(bump, dst / (name + '_bump.vtf'))
        vmt = (src_dir / (name + '.vmt')).read_text(encoding='utf-8')
        vmt = vmt.replace('models/act/', 'models/%s/' % MODEL_SUBDIR)
        vmt = vmt.replace('models/wpn/', 'models/%s/' % MODEL_SUBDIR)
        (dst / (name + '.vmt')).write_text(vmt, encoding='utf-8')
    print('materials ->', dst)


def copy_world_model():
    src = OLR_WEAPONS / 'models' / 'olr' / 'weapons'
    dst = ADDON / 'models' / MODEL_SUBDIR
    dst.mkdir(parents=True, exist_ok=True)
    copied = []
    for p in sorted(src.glob('wpn_ak74.*')):
        shutil.copy2(p, dst / p.name)
        copied.append(p.name)
    print('world model ->', copied)


def convert_sounds():
    dst = ADDON / 'sound' / 'xray_weapons' / 'ak74'
    dst.mkdir(parents=True, exist_ok=True)
    for out_name, src_name in SOUNDS.items():
        src = OLR_GD / 'sounds' / 'weapons' / (src_name + '.ogg')
        if not src.exists():
            raise SystemExit('missing sound: %s' % src)
        data, sr = sf.read(str(src), dtype='int16', always_2d=True)
        if data.shape[1] > 1:
            data = data[:, 0:1]
        out = dst / (out_name + '.wav')
        sf.write(str(out), data, sr, subtype='PCM_16')
        print('sound %-12s <- %s (%.2fs)' % (out_name, src.name, len(data) / sr))


def qc_text(meta):
    lines = [
        '$modelname "%s/wpn_ak74_hud.mdl"' % MODEL_SUBDIR,
        '$cdmaterials "models/%s/"' % MODEL_SUBDIR,
        '$surfaceprop "metal"',
        '$contents "solid"',
        '$model "wpn_ak74_hud" "body.smd"',
    ]
    for part in ('scope', 'silencer', 'launcher', 'grenade'):
        lines += [
            '$bodygroup "%s"' % part,
            '{',
            '    blank',
            '    studio "%s.smd"' % part,
            '}',
        ]
    for seq in sorted(meta['animations']):
        info = meta['animations'][seq]
        loop = ' loop' if info.get('loop') else ''
        lines.append('$sequence %s "%s" fps 30%s' % (seq, info['file'], loop))
    return '\n'.join(lines) + '\n'


def compile_model(meta):
    qc = BUILD / 'wpn_ak74_hud.qc'
    qc.write_text(qc_text(meta), encoding='utf-8')
    log = BUILD / 'wpn_ak74_hud.log'
    with open(log, 'w', encoding='utf-8') as f:
        r = subprocess.run([str(STUDIOMDL), '-game', str(GMOD), '-nop4', str(qc)],
                           stdout=f, stderr=subprocess.STDOUT, text=True)
    text = log.read_text(encoding='utf-8', errors='replace')
    if r.returncode != 0 or any(ln.startswith('ERROR') for ln in text.splitlines()):
        print(text[-6000:])
        raise SystemExit('studiomdl failed')
    fails = [ln for ln in text.splitlines() if 'failed' in ln.lower()]
    if fails:
        print('\n'.join(fails[-20:]))
    print('studiomdl OK:', text.strip().splitlines()[-1])


def package_model():
    src_dir = GMOD / 'models' / MODEL_SUBDIR
    dst = ADDON / 'models' / MODEL_SUBDIR
    dst.mkdir(parents=True, exist_ok=True)
    copied = []
    for p in sorted(src_dir.glob('wpn_ak74_hud.*')):
        if p.suffix.lower() in ('.mdl', '.vvd', '.vtx', '.phy'):
            shutil.copy2(p, dst / p.name)
            copied.append(p.name)
            p.unlink()
    print('packaged ->', copied)


def parse_mdl(path):
    d = path.read_bytes()
    version = struct.unpack_from('<i', d, 4)[0]
    nbp, bp_off = struct.unpack_from('<2i', d, 232)
    groups = []
    for i in range(nbp):
        o = bp_off + i * 16
        noi, nm, base, moi = struct.unpack_from('<4i', d, o)
        gname = d[o + noi:d.index(b'\0', o + noi)].decode('ascii', 'replace')
        opts = []
        for j in range(nm):
            mo = o + moi + j * 148
            opts.append(d[mo:mo + 64].split(b'\0')[0].decode('ascii', 'replace') or '<blank>')
        groups.append((gname, opts))
    return version, groups


def validate():
    mdl = ADDON / 'models' / MODEL_SUBDIR / 'wpn_ak74_hud.mdl'
    version, groups = parse_mdl(mdl)
    if not groups:
        raise SystemExit('no bodygroups in compiled HUD MDL')
    print('MDL v%d bodygroups: %s' % (version, groups))
    raw = mdl.read_bytes()
    missing = [seq for seq in ('idle', 'shoot', 'reload', 'draw_wo_gl', 'holster_wo_gl',
                               'idle_aim', 'shoot_grenade', 'reload_grenade',
                               'switch_grenade', 'switch_grenade_off')
               if seq.encode() not in raw]
    if missing:
        raise SystemExit('missing sequences in MDL: %s' % missing)
    print('MDL sequences present')


def write_lua_animations(meta):
    out = ADDON / 'lua' / 'xray' / 'weapons' / 'sh_animations.lua'
    out.parent.mkdir(parents=True, exist_ok=True)
    rows = []
    for seq in sorted(meta['animations']):
        info = meta['animations'][seq]
        rows.append('        ["%s"] = { duration = %.4f, loop = %s },  -- OLR action "%s"' % (
            seq, info['duration'], 'true' if info['loop'] else 'false', info['action']))
    text = (
        '-- Auto-generated by tools/build_ak74.py from OLR wpn_ak74_hud.ogf motions.\n'
        '-- Do not edit by hand; rerun the build script.\n'
        'if SERVER then return end\n\n'
        'XRAY_WEAPONS = XRAY_WEAPONS or {}\n'
        'XRAY_WEAPONS.Animations = XRAY_WEAPONS.Animations or {}\n\n'
        'XRAY_WEAPONS.Animations["ak74"] = {\n'
        + '\n'.join(rows) + '\n}\n'
    )
    out.write_text(text, encoding='utf-8')
    print('lua animations ->', out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--skip-blender', action='store_true')
    args = ap.parse_args()
    if not args.skip_blender:
        run_blender_export()
    meta = json.loads((BUILD / 'meta.json').read_text(encoding='utf-8'))
    copy_materials()
    copy_world_model()
    convert_sounds()
    compile_model(meta)
    package_model()
    validate()
    write_lua_animations(meta)


if __name__ == '__main__':
    main()
