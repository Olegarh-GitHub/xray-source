"""Build the AK-74 HUD model, materials, sounds and Lua animation metadata.

Usage:  python tools/build_ak74.py [--skip-blender]

Pipeline:
  1. Blender: OLR wpn_ak74_hud.ogf -> SMD bodygroups + 28 animation SMDs
  2. Materials: copy/adapt already-ported OLR VTFs/VMTs into the addon
  3. World model: compile from OLR SMDs with an identity root in idle
  4. Sounds: convert OLR OGG files to Source WAV
  5. studiomdl: compile the animated HUD model
  6. Lua: generate lua/xray/weapons/sh_animations.lua from meta.json
"""
import argparse
import io
import json
import re
import shutil
import struct
import subprocess
import sys
from pathlib import Path

import soundfile as sf
from PIL import Image
import srctools.vtf as VTF

HERE = Path(__file__).resolve().parent
ADDON = HERE.parent
ROOT = ADDON.parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from xray_env import ADDONS, BLENDER, GMOD, OLR_GAMEDATA, OLR_RESEARCH, STUDIOMDL

BUILD = OLR_RESEARCH / 'build' / 'xray_weapons' / 'ak74_hud'
OLR_GD = OLR_GAMEDATA
OLR_WEAPONS = ADDONS / 'olr_weapons'
OLR_PROPS = ADDONS / 'olr_autoprops'
MODEL_SUBDIR = 'olr/weapons'
WORLD_MODEL_SUBDIR = 'xray_weapons'

def build_casing_sound():
    """Generate a soft, short brass tick for casing impacts."""
    import numpy as np
    sr = 44100
    n = int(sr * 0.045)
    t = np.arange(n) / sr
    env = np.exp(-t * 110)
    tone = np.sin(2 * np.pi * 2400 * t) * env * 0.12
    rng = np.random.default_rng(7)
    noise = rng.normal(0, 1, n) * np.exp(-t * 180) * 0.05
    x = (tone + noise).astype(np.float32)
    x[:40] *= np.linspace(0, 1, 40)
    out = ADDON / 'sound' / 'xray_weapons' / 'ak74' / 'casing.wav'
    out.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(out), x, sr, subtype='PCM_16')
    print('casing sound ->', out)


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
    # The OLR glove VMT uses $normalmapalphaenvmapmask with an all-255 bump
    # alpha, which turns into a bright envmap glare. Keep the matte override
    # deterministic so rebuilding assets does not reintroduce the glow.
    (dst / 'act_arm_perchatka.vmt').write_text(
        '"VertexLitGeneric"\n{\n'
        '    "$basetexture" "models/%s/act_arm_perchatka"\n'
        '    "$bumpmap" "models/%s/act_arm_perchatka_bump"\n'
        '    "$surfaceprop" "flesh"\n'
        '    "$model" "1"\n\n'
        '    "$phong" "1"\n'
        '    "$phongboost" "0.3"\n'
        '    "$phongexponent" "6"\n'
        '    "$phongfresnelranges" "[0.1 0.25 0.5]"\n'
        '}\n' % (MODEL_SUBDIR, MODEL_SUBDIR), encoding='utf-8')
    print('materials ->', dst)


def convert_scope_overlay():
    """OLR wpn_crosshair.dds is the PSO/universal scope reticle + vignette."""
    src = OLR_GD / 'textures' / 'wpn' / 'wpn_crosshair.dds'
    img = Image.open(str(src)).convert('RGBA')
    w, h = img.size
    vtf = VTF.VTF(w, h, version=(7, 4), fmt=VTF.ImageFormats.DXT5,
                   thumb_fmt=VTF.ImageFormats.NONE, flags=VTF.VTFFlags.EIGHTBITALPHA)
    vtf.get(mipmap=0).copy_from(img.tobytes(), VTF.ImageFormats.RGBA8888)
    vtf.compute_mipmaps()
    buf = io.BytesIO()
    vtf.save(buf)
    out_dir = ADDON / 'materials' / 'xray_weapons'
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / 'scope_ak74.vtf').write_bytes(buf.getvalue())
    (out_dir / 'scope_ak74.vmt').write_text(
        '"UnlitGeneric"\n{\n'
        '    "$basetexture" "xray_weapons/scope_ak74"\n'
        '    "$vertexalpha" "1"\n'
        '    "$vertexcolor" "1"\n'
        '    "$ignorez" "1"\n'
        '    "$no_fullbright" "1"\n'
        '}\n', encoding='utf-8')
    print('scope overlay ->', out_dir / 'scope_ak74.vtf')


WORLD_MODEL_SRC = OLR_RESEARCH / 'build' / 'ak'


def _write_identity_idle(body_smd, dst):
    """Write an idle sequence SMD whose root cancels studiomdl's +90 yaw.

    studiomdl rotates root animation frames by +90 degrees around Z when it
    converts SMD poses to MDL. The original ported worldmodel therefore played
    its idle sequence with the muzzle rotated 90 degrees left, even though the
    mesh itself is already along +X. The rest pose must stay identity, so the
    fix is applied only to the sequence SMD, not to the model SMD.
    """
    lines = Path(body_smd).read_text(encoding='utf-8', errors='replace').splitlines()
    start = lines.index('time 0')
    root = lines[start + 1].split()
    if len(root) < 7 or int(root[0]) != 0:
        raise RuntimeError('unexpected root bone line in ' + str(body_smd))
    lines[start + 1] = '0 0.000000 0.000000 0.000000 0.000000 0.000000 -1.570796'
    Path(dst).write_text('\n'.join(lines) + '\n', encoding='ascii')


def build_world_model():
    """Compile the static third-person AK-74 with an identity idle sequence."""
    out_dir = BUILD / 'worldmodel'
    out_dir.mkdir(parents=True, exist_ok=True)
    for suffix in ('launcher', 'scope', 'silencer', 'magazine', 'phys'):
        shutil.copy2(WORLD_MODEL_SRC / ('wpn_ak74_%s.smd' % suffix),
                     out_dir / ('wpn_ak74_%s.smd' % suffix))
    body = out_dir / 'wpn_ak74_body.smd'
    shutil.copy2(WORLD_MODEL_SRC / 'wpn_ak74_body.smd', body)
    _write_identity_idle(body, out_dir / 'wpn_ak74_idle.smd')

    qc_src = (WORLD_MODEL_SRC / 'wpn_ak74.qc').read_text(encoding='utf-8', errors='replace')
    qc_src = qc_src.replace('$sequence idle "wpn_ak74_body.smd"',
                            '$sequence idle "wpn_ak74_idle.smd"')
    # olr_weapons ships an old wpn_ak74.mdl under the same models/olr/weapons
    # path. GMod may mount that addon after this one, so the corrected
    # worldmodel must live under a unique path instead of racing on VFS order.
    qc_src = qc_src.replace('$modelname "olr/weapons/wpn_ak74.mdl"',
                            '$modelname "%s/wpn_ak74.mdl"' % WORLD_MODEL_SUBDIR)
    if 'wpn_ak74_idle.smd' not in qc_src or WORLD_MODEL_SUBDIR not in qc_src:
        raise RuntimeError('worldmodel QC patch failed')
    qc = out_dir / 'wpn_ak74.qc'
    qc.write_text(qc_src, encoding='utf-8')
    log = out_dir / 'wpn_ak74.log'
    with open(log, 'w', encoding='utf-8') as f:
        r = subprocess.run([str(STUDIOMDL), '-game', str(GMOD), '-nop4', str(qc)],
                           stdout=f, stderr=subprocess.STDOUT, text=True)
    text = log.read_text(encoding='utf-8', errors='replace')
    if r.returncode != 0 or any(ln.startswith('ERROR') for ln in text.splitlines()):
        print(text[-6000:])
        raise SystemExit('studiomdl failed for world model')

    src_dir = GMOD / 'models' / WORLD_MODEL_SUBDIR
    dst_dir = ADDON / 'models' / WORLD_MODEL_SUBDIR
    dst_dir.mkdir(parents=True, exist_ok=True)
    copied = []
    for p in sorted(src_dir.glob('wpn_ak74.*')):
        if p.suffix.lower() in ('.mdl', '.vvd', '.vtx', '.phy'):
            shutil.copy2(p, dst_dir / p.name)
            copied.append(p.name)
            p.unlink()
    if not copied:
        raise RuntimeError('studiomdl produced no worldmodel files')
    _validate_world_idle(dst_dir / 'wpn_ak74.mdl')
    print('world model (identity idle) ->', copied)


def _validate_world_idle(mdl_path):
    """Fail the build if the compiled idle animation rotates the root bone."""
    d = Path(mdl_path).read_bytes()
    rest_quat = struct.unpack_from('<4f', d, 664 + 44)
    if any(abs(v) > 1e-4 for v in rest_quat[:3]) or abs(rest_quat[3] - 1) > 1e-4:
        raise RuntimeError('worldmodel rest root is not identity: %r' % (rest_quat,))
    lanim, aidx = struct.unpack_from('<2i', d, 180)
    if lanim < 1:
        raise RuntimeError('worldmodel has no animation descriptor')
    anim_off = struct.unpack_from('<i', d, aidx + 56)[0]
    rec = aidx + anim_off
    bone, flags, _ = struct.unpack_from('<BBh', d, rec)
    # bone 255 / flags 0 means the compiler optimized the one-frame root
    # away, which is exactly the identity idle we expect.
    if bone == 255 and flags == 0:
        return
    if flags & 0x20:
        q = struct.unpack_from('<Q', d, rec + 4)[0]
        x = (((q) & 0x1FFFFF) - 1048576) / 1048576.5
        y = (((q >> 21) & 0x1FFFFF) - 1048576) / 1048576.5
        z = (((q >> 42) & 0x1FFFFF) - 1048576) / 1048576.5
        if abs(x) + abs(y) + abs(z) > 1e-4:
            raise RuntimeError('worldmodel idle root rotation is not identity: %r' % ((x, y, z),))
        return
    if flags & 0x02:
        w0, w1, w2, _ = struct.unpack_from('<HHHH', d, rec + 4)
        x = (w0 - 32768) / 32768.5
        y = (w1 - 32768) / 32768.5
        z = ((w2 & 0x7fff) - 16384) / 16384.5
        if abs(x) + abs(y) + abs(z) > 1e-4:
            raise RuntimeError('worldmodel idle root rotation is not identity: %r' % ((x, y, z),))
        return
    if flags != 0:
        raise RuntimeError('unexpected worldmodel root animation flags: %#x' % flags)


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


def write_casing_smd(path, phys=False):
    """Small 5.45 casing: 8-sided brass cylinder along +X, with box physics."""
    import math
    if phys:
        mn, mx = (-0.9, -0.4, -0.4), (0.9, 0.4, 0.4)
        faces = [(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]
        c = [(x, y, z) for x in (mn[0], mx[0]) for y in (mn[1], mx[1]) for z in (mn[2], mx[2])]
        lines = ['version 1\nnodes\n0 "root" -1\nend\nskeleton\ntime 0\n'
                 '0 0.000000 0.000000 0.000000 0.000000 0.000000 0.000000\nend\ntriangles\n']
        for a, b, d, e in faces:
            for i0, i1, i2 in ((a, b, d), (a, d, e)):
                lines.append('phys\n')
                for idx in (i0, i1, i2):
                    x, y, z = c[idx]
                    lines.append('0 %.4f %.4f %.4f 0 0 1 0 0\n' % (x, y, z))
        lines.append('end\n')
        Path(path).write_text(''.join(lines), encoding='ascii')
        return
    seg = 8
    r = 0.30
    x0, x1 = -0.75, 0.75
    ring = [(0.0, math.cos(i * math.pi * 2 / seg) * r, math.sin(i * math.pi * 2 / seg) * r) for i in range(seg)]
    lines = ['version 1\nnodes\n0 "root" -1\nend\nskeleton\ntime 0\n'
             '0 0.000000 0.000000 0.000000 0.000000 0.000000 0.000000\nend\ntriangles\n']
    def vtx(x, y, z, nx, ny, nz):
        return '0 %.5f %.5f %.5f %.5f %.5f %.5f 0 0 1 0 1.0\n' % (x, y, z, nx, ny, nz)
    def tri(p1, p2, p3):
        lines.append('shell_545\n')
        for p in (p1, p2, p3):
            x, y, z, nx, ny, nz = p
            lines.append(vtx(x, y, z, nx, ny, nz))
    for i in range(seg):
        a = i * math.pi * 2 / seg
        b = (i + 1) * math.pi * 2 / seg
        y0, z0 = math.cos(a) * r, math.sin(a) * r
        y1, z1 = math.cos(b) * r, math.sin(b) * r
        ny0, nz0 = math.cos(a), math.sin(a)
        ny1, nz1 = math.cos(b), math.sin(b)
        tri((x0, y0, z0, 0, ny0, nz0), (x1, y0, z0, 0, ny0, nz0), (x1, y1, z1, 0, ny1, nz1))
        tri((x0, y0, z0, 0, ny0, nz0), (x1, y1, z1, 0, ny1, nz1), (x0, y1, z1, 0, ny1, nz1))
        tri((x1, 0, 0, 1, 0, 0), (x1, y1, z1, 1, 0, 0), (x1, y0, z0, 1, 0, 0))
        tri((x0, 0, 0, -1, 0, 0), (x0, y0, z0, -1, 0, 0), (x0, y1, z1, -1, 0, 0))
    lines.append('end\n')
    Path(path).write_text(''.join(lines), encoding='ascii')


def build_muzzle_flash():
    """OLR muzzle flash texture (pfx_flame_01.dds) -> additive view model sprite."""
    src = OLR_GD / 'textures' / 'pfx' / 'pfx_flame_01.dds'
    img = Image.open(str(src)).convert('RGBA').resize((128, 128))
    vtf = VTF.VTF(128, 128, version=(7, 4), fmt=VTF.ImageFormats.DXT5,
                  thumb_fmt=VTF.ImageFormats.NONE, flags=VTF.VTFFlags.EIGHTBITALPHA)
    vtf.get(mipmap=0).copy_from(img.tobytes(), VTF.ImageFormats.RGBA8888)
    vtf.compute_mipmaps()
    buf = io.BytesIO()
    vtf.save(buf)
    out_dir = ADDON / 'materials' / 'xray_weapons'
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / 'muzzle_flash.vtf').write_bytes(buf.getvalue())
    (out_dir / 'muzzle_flash.vmt').write_text(
        '"UnlitGeneric"\n{\n'
        '    "$basetexture" "xray_weapons/muzzle_flash"\n'
        '    "$additive" "1"\n'
        '    "$ignorez" "1"\n'
        '    "$vertexalpha" "1"\n'
        '    "$vertexcolor" "1"\n'
        '    "$nocull" "1"\n'
        '}\n', encoding='utf-8')
    print('muzzle flash ->', out_dir / 'muzzle_flash.vtf')


def build_icon():
    """Extract the original OLR AK-74 inventory icon (ui_icon_equipment.dds)."""
    import numpy as np
    src = OLR_GD / 'textures' / 'ui' / 'ui_icon_equipment.dds'
    im = Image.open(str(src)).convert('RGBA')
    region = im.crop((240, 270, 500, 365))
    arr = np.array(region)
    mask = (arr[:, :, 3] > 8) & (arr[:, :, :3].max(axis=2) > 10)
    ys, xs = np.where(mask)
    trim = region.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    # Spawnmenu PNG icon (256x128 canvas, transparent background)
    canvas = Image.new('RGBA', (256, 128), (0, 0, 0, 0))
    canvas.alpha_composite(trim, ((256 - trim.width) // 2, (128 - trim.height) // 2))
    vgui_dir = ADDON / 'materials' / 'vgui' / 'entities'
    vgui_dir.mkdir(parents=True, exist_ok=True)
    canvas.save(str(vgui_dir / 'xray_test_rifle.png'))
    # VTF/VMT for WepSelectIcon (surface.GetTextureID)
    vtf = VTF.VTF(256, 128, version=(7, 4), fmt=VTF.ImageFormats.DXT5,
                  thumb_fmt=VTF.ImageFormats.NONE, flags=VTF.VTFFlags.EIGHTBITALPHA)
    vtf.get(mipmap=0).copy_from(canvas.tobytes(), VTF.ImageFormats.RGBA8888)
    vtf.compute_mipmaps()
    buf = io.BytesIO()
    vtf.save(buf)
    (vgui_dir / 'xray_test_rifle.vtf').write_bytes(buf.getvalue())
    (vgui_dir / 'xray_test_rifle.vmt').write_text(
        '"UnlitGeneric"\n{\n'
        '    "$basetexture" "vgui/entities/xray_test_rifle"\n'
        '    "$vertexalpha" "1"\n'
        '    "$vertexcolor" "1"\n'
        '    "$ignorez" "1"\n'
        '    "$no_fullbright" "1"\n'
        '}\n', encoding='utf-8')
    print('icon ->', vgui_dir / 'xray_test_rifle.png')


def _trim_alpha(img):
    """Trim transparent padding around an inventory icon cell."""
    alpha = img.getchannel('A')
    bbox = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
    return img.crop(bbox) if bbox else img


def _write_vgui_icon(class_name, trim, size=128):
    vgui_dir = ADDON / 'materials' / 'vgui' / 'entities'
    vgui_dir.mkdir(parents=True, exist_ok=True)
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    scale = min(size * 0.85 / trim.width, size * 0.85 / trim.height)
    nw = max(1, int(round(trim.width * scale)))
    nh = max(1, int(round(trim.height * scale)))
    scaled = trim.resize((nw, nh), Image.LANCZOS)
    canvas.alpha_composite(scaled, ((size - nw) // 2, (size - nh) // 2))
    canvas.save(str(vgui_dir / (class_name + '.png')))
    vtf = VTF.VTF(size, size, version=(7, 4), fmt=VTF.ImageFormats.DXT5,
                  thumb_fmt=VTF.ImageFormats.NONE, flags=VTF.VTFFlags.EIGHTBITALPHA)
    vtf.get(mipmap=0).copy_from(canvas.tobytes(), VTF.ImageFormats.RGBA8888)
    vtf.compute_mipmaps()
    buf = io.BytesIO()
    vtf.save(buf)
    (vgui_dir / (class_name + '.vtf')).write_bytes(buf.getvalue())
    (vgui_dir / (class_name + '.vmt')).write_text(
        '"UnlitGeneric"\n{\n'
        '    "$basetexture" "vgui/entities/%s"\n'
        '    "$vertexalpha" "1"\n'
        '    "$vertexcolor" "1"\n'
        '    "$ignorez" "1"\n'
        '    "$no_fullbright" "1"\n'
        '}\n' % class_name, encoding='utf-8')
    print('icon ->', vgui_dir / (class_name + '.png'))


def build_ammo_assets():
    """Copy ported OLR ammo models/materials and extract spawnmenu icons."""
    model_src = OLR_PROPS / 'models' / 'weapons' / 'ammo'
    model_dst = ADDON / 'models' / 'olr' / 'weapons' / 'ammo'
    model_dst.mkdir(parents=True, exist_ok=True)
    for name in ('ammo_545x39_fmj', 'ammo_545x39_ap', 'ammo_vog-25'):
        for p in sorted(model_src.glob(name + '.*')):
            if p.suffix.lower() in ('.mdl', '.vvd', '.vtx', '.phy'):
                shutil.copy2(p, model_dst / p.name)
        print('ammo model ->', model_dst / (name + '.mdl'))
    mat_src = OLR_PROPS / 'materials' / 'models' / 'wpn'
    mat_dst = ADDON / 'materials' / 'models' / 'wpn'
    mat_dst.mkdir(parents=True, exist_ok=True)
    for base in ('wpn_ammo', 'wpn_vog'):
        for ext in ('.vmt', '.vtf'):
            shutil.copy2(mat_src / (base + ext), mat_dst / (base + ext))
        print('ammo material ->', mat_dst / (base + '.vmt'))

    src = OLR_GD / 'textures' / 'ui' / 'ui_icon_equipment.dds'
    im = Image.open(str(src)).convert('RGBA')
    # Inventory grid cells: inv_grid_x/y * 50 px, width/height * 50 px.
    # FMJ inv_grid 16,11 2x1; AP inv_grid 12,11 2x1; VOG-25 inv_grid 19,9 1x1.
    icons = {
        'xray_ammo_545_fmj': (800, 550, 900, 600),
        'xray_ammo_545_ap': (600, 550, 700, 600),
        'xray_vog25': (950, 450, 1000, 500),
    }
    for class_name, box in icons.items():
        _write_vgui_icon(class_name, _trim_alpha(im.crop(box)))


def build_casing():
    out_dir = BUILD / 'casing'
    out_dir.mkdir(parents=True, exist_ok=True)
    write_casing_smd(out_dir / 'shell.smd')
    write_casing_smd(out_dir / 'phys.smd', phys=True)
    qc = out_dir / 'shell_545.qc'
    qc.write_text(
        '$modelname "%s/shell_545.mdl"\n'
        '$cdmaterials "models/%s/"\n'
        '$surfaceprop "plastic"\n'
        '$contents "solid"\n'
        '$model "shell" "shell.smd"\n'
        '$sequence idle "shell.smd" fps 1\n'
        '$collisionmodel "phys.smd"\n{\n    $mass 0.01\n    $concave\n    $maxconvexpieces 4\n}\n'
        % (MODEL_SUBDIR, MODEL_SUBDIR), encoding='utf-8')
    log = out_dir / 'shell_545.log'
    with open(log, 'w', encoding='utf-8') as f:
        r = subprocess.run([str(STUDIOMDL), '-game', str(GMOD), '-nop4', str(qc)],
                           stdout=f, stderr=subprocess.STDOUT, text=True)
    text = log.read_text(encoding='utf-8', errors='replace')
    if r.returncode != 0 or any(ln.startswith('ERROR') for ln in text.splitlines()):
        print(text[-3000:])
        raise SystemExit('studiomdl failed for shell_545')
    # package compiled model
    src_dir = GMOD / 'models' / MODEL_SUBDIR
    dst = ADDON / 'models' / MODEL_SUBDIR
    for p in sorted(src_dir.glob('shell_545.*')):
        if p.suffix.lower() in ('.mdl', '.vvd', '.vtx', '.phy'):
            shutil.copy2(p, dst / p.name)
            p.unlink()
    # simple brass material
    mat_dir = ADDON / 'materials' / 'models' / MODEL_SUBDIR
    img = Image.new('RGBA', (16, 16), (182, 142, 62, 255))
    vtf = VTF.VTF(16, 16, version=(7, 4), fmt=VTF.ImageFormats.DXT1,
                  thumb_fmt=VTF.ImageFormats.NONE, flags=VTF.VTFFlags.EMPTY)
    vtf.get(mipmap=0).copy_from(img.tobytes(), VTF.ImageFormats.RGBA8888)
    vtf.compute_mipmaps()
    buf = io.BytesIO()
    vtf.save(buf)
    (mat_dir / 'shell_545.vtf').write_bytes(buf.getvalue())
    (mat_dir / 'shell_545.vmt').write_text(
        '"VertexLitGeneric"\n{\n'
        '    "$basetexture" "models/%s/shell_545"\n'
        '    "$surfaceprop" "plastic"\n'
        '    "$model" "1"\n'
        '}\n' % MODEL_SUBDIR, encoding='utf-8')
    print('shell casing -> models/%s/shell_545.mdl' % MODEL_SUBDIR)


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
        rows.append(
            '        ["%s"] = { duration = %.4f, loop = %s, speed = %.2f, frames = %d },'
            '  -- OLR action "%s"' % (
                seq, info['duration'], 'true' if info['loop'] else 'false',
                info.get('speed', 1.0), info.get('frames', 0), info['action']))
    text = (
        '-- Auto-generated by tools/build_ak74.py from OLR wpn_ak74_hud.ogf motions.\n'
        '-- Do not edit by hand; rerun the build script.\n'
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
    convert_scope_overlay()
    build_world_model()
    convert_sounds()
    compile_model(meta)
    package_model()
    validate()
    write_lua_animations(meta)
    build_casing()
    build_casing_sound()
    build_icon()
    build_muzzle_flash()
    build_ammo_assets()


if __name__ == '__main__':
    main()
