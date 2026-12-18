"""Blender-side exporter for OLR HUD weapons.

Imports an X-Ray HUD OGF with embedded motions, then writes:
  * body.smd      - hands + gun body (skinned, reference skeleton)
  * scope.smd     - scope addon geometry (wpn_scope vertex group)
  * silencer.smd  - silencer addon geometry (wpn_silencer vertex group)
  * launcher.smd  - underbarrel grenade launcher geometry
  * grenade.smd   - loaded VOG-25 grenade
  * anim_<name>.smd - one Source animation SMD per OLR motion
  * meta.json     - bones, animations, frame counts, materials

Source conventions: +X muzzle, +Y left, +Z up, inches (39.37 per metre).
Run: blender -b --python hud_export_blender.py -- <ogf_rel> <out_dir>
"""
import json
import math
import os
import re
import sys
from collections import Counter

import bpy
from mathutils import Matrix

SCALE = 39.37
# Blender (x, y, z) -> Source (y, -x, z)
R = Matrix.Rotation(-math.pi / 2.0, 4, 'Z')
R3 = R.to_3x3()
M = Matrix.Scale(SCALE, 4) @ R
M3 = M.to_3x3()

MAT_NAMES = {
    'act_arm_perchatka': 'act_arm_perchatka',
    'wpn_ak74': 'wpn_ak74',
    'wpn_upgrade': 'wpn_upgrade',
    'wpn_vog': 'wpn_vog',
}

LOOP_PREFIXES = ('idle', 'raskachka')


def canonical_mat(raw):
    s = (raw or '').replace('\\', '/').strip()
    s = s.split('/')[-1]
    if s.lower().endswith('.dds'):
        s = s[:-4]
    s = re.sub(r'\.\d{3}$', '', s)
    return s.lower()


def sanitize_seq(name):
    s = re.sub(r'[^A-Za-z0-9_]+', '_', name).strip('_')
    if not s:
        s = 'anim'
    if s[0].isdigit():
        s = 'a_' + s
    return s[:60]


def local_rest_matrix(bone):
    if bone.parent:
        return bone.parent.matrix_local.inverted() @ bone.matrix_local
    return bone.matrix_local


def transform_local(local):
    """Convert Blender local bone matrix (metres) to Source local pos/euler."""
    pos = R3 @ local.translation * SCALE
    rot = R3 @ local.to_3x3() @ R3.transposed()
    return pos, rot


def build_nodes(rig):
    bones = list(rig.data.bones)
    by_name = {b.name: b for b in bones}
    children = {b.name: [] for b in bones}
    roots = []
    for b in bones:
        if b.parent is not None:
            children[b.parent.name].append(b.name)
        else:
            roots.append(b.name)
    order = []

    def walk(name):
        order.append(name)
        for ch in sorted(children[name], key=str.lower):
            walk(ch)

    for r in sorted(roots, key=str.lower):
        walk(r)
    for b in bones:
        if b.name not in order:
            order.append(b.name)
    idx = {name: i for i, name in enumerate(order)}
    nodes = []
    for name in order:
        b = by_name[name]
        nodes.append((idx[name], name, idx[b.parent.name] if b.parent else -1))
    return nodes, idx


def rest_lines(rig, nodes):
    by_name = {b.name: b for b in rig.data.bones}
    out = []
    for nid, name, _parent in nodes:
        pos, rot = transform_local(local_rest_matrix(by_name[name]))
        e = rot.to_euler('XYZ')
        out.append((nid, pos, (e.x, e.y, e.z)))
    return out


def write_reference_smd(path, rig, nodes, tri_records):
    """tri_records: list of dicts with mat, verts[(pos,nrm,uv,weights)]."""
    with open(path, 'w', encoding='ascii', errors='replace', newline='\n') as f:
        f.write('version 1\nnodes\n')
        for nid, name, parent in nodes:
            f.write('%d "%s" %d\n' % (nid, name, parent))
        f.write('end\nskeleton\ntime 0\n')
        for nid, pos, e in rest_lines(rig, nodes):
            f.write('%d %.6f %.6f %.6f %.6f %.6f %.6f\n' % (
                nid, pos.x, pos.y, pos.z, e[0], e[1], e[2]))
        f.write('end\ntriangles\n')
        tris = 0
        for rec in tri_records:
            f.write(rec['mat'] + '\n')
            for pos, nrm, uv, weights in rec['verts']:
                wstr = ''.join(' %d %.6f' % (bid, w) for bid, w in weights)
                f.write('0 %.6f %.6f %.6f %.6f %.6f %.6f %.6f %.6f %d%s\n' % (
                    pos.x, pos.y, pos.z, nrm.x, nrm.y, nrm.z,
                    uv[0], uv[1], len(weights), wstr))
            tris += 1
        f.write('end\n')
    return tris


def write_anim_smd(path, rig, nodes, action, start, end, frame_offset):
    scene = bpy.context.scene
    rig.animation_data_create()
    ad = rig.animation_data
    ad.action = action
    try:
        if getattr(action, 'slots', None):
            ad.action_slot = action.slots[0]
    except Exception:
        pass
    lines = ['version 1', 'nodes']
    for nid, name, parent in nodes:
        lines.append('%d "%s" %d' % (nid, name, parent))
    lines.append('end')
    lines.append('skeleton')
    prev_euler = {}
    node_names = [name for _, name, _ in nodes]
    parent_of = {name: parent for _, name, parent in nodes}
    index_of = {name: nid for nid, name, _ in nodes}
    name_of_index = {nid: name for nid, name, _ in nodes}
    for fr in range(start, end + 1):
        scene.frame_set(fr)
        pose = {pb.name: pb.matrix.copy() for pb in rig.pose.bones}
        lines.append('time %d' % (fr - start))
        for nid, name, parent_idx in nodes:
            pm = pose.get(name)
            if pm is None:
                lines.append('%d 0.000000 0.000000 0.000000 0.000000 0.000000 0.000000' % nid)
                continue
            if parent_idx >= 0:
                pname = name_of_index[parent_idx]
                parent_pose = pose.get(pname)
                local = (parent_pose.inverted() @ pm) if parent_pose is not None else pm
            else:
                local = pm
            pos, rot = transform_local(local)
            prev = prev_euler.get(name)
            e = rot.to_euler('XYZ', prev) if prev is not None else rot.to_euler('XYZ')
            prev_euler[name] = e
            lines.append('%d %.6f %.6f %.6f %.6f %.6f %.6f' % (
                nid, pos.x, pos.y, pos.z, e.x, e.y, e.z))
    lines.append('end')
    with open(path, 'w', encoding='ascii', errors='replace', newline='\n') as f:
        f.write('\n'.join(lines) + '\n')
    ad.action = None


def vertex_weights(obj, v, name_to_idx):
    gnames = {g.index: g.name for g in obj.vertex_groups}
    ws = []
    for g in v.groups:
        if g.weight <= 1e-4:
            continue
        nm = gnames.get(g.group)
        if nm in name_to_idx:
            ws.append((name_to_idx[nm], float(g.weight)))
    ws.sort(key=lambda t: -t[1])
    ws = ws[:3]
    total = sum(w for _, w in ws)
    if total > 0:
        ws = [(b, w / total) for b, w in ws]
    return ws


def classify_triangle(obj, tri, vdom, mats):
    poly = obj.data.polygons[tri.polygon_index]
    mat = canonical_mat(mats[poly.material_index] if poly.material_index < len(mats) else '')
    mat = MAT_NAMES.get(mat, mat or 'default')
    if mat == 'wpn_upgrade':
        score = Counter()
        for vi in tri.vertices:
            dom = vdom.get(vi, '')
            if dom.startswith('wpn_scope'):
                score['scope'] += 1
            elif dom.startswith('wpn_silencer'):
                score['silencer'] += 1
            elif dom.startswith('wpn_grenade'):
                score['launcher'] += 1
        if not score:
            return 'launcher', mat
        return score.most_common(1)[0][0], mat
    if mat == 'wpn_vog':
        return 'grenade', mat
    if mat == 'act_arm_perchatka':
        return 'body', mat
    return 'body', mat


def main():
    argv = sys.argv
    if '--' not in argv:
        raise SystemExit('usage: blender -b --python hud_export_blender.py -- <ogf_rel> <out_dir>')
    rest = argv[argv.index('--') + 1:]
    ogf_rel = rest[0]
    out_dir = rest[1]
    os.makedirs(out_dir, exist_ok=True)

    gd = os.environ.get('OLR_GAMEDATA', r'F:/Games/STALKER-OLR25/gamedata')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module='io_scene_xray')
    prefs = bpy.context.preferences.addons['io_scene_xray'].preferences
    prefs.textures_folder = os.path.join(gd, 'textures')
    prefs.meshes_folder = os.path.join(gd, 'meshes')
    directory = os.path.join(gd, 'meshes', os.path.dirname(ogf_rel)) + os.sep
    filename = os.path.basename(ogf_rel)
    bpy.ops.xray_import.ogf(directory=directory, files=[{'name': filename}], import_motions=True)

    rig = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    nodes, name_to_idx = build_nodes(rig)
    idx_to_name = {i: n for i, n, _ in nodes}
    sleeve_bones = {'bip01_l_clavicle', 'bip01_l_upperarm', 'bip01_l_forearm'}
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    print('HUD import: bones=%d meshes=%d actions=%d' % (len(nodes), len(meshes), len(bpy.data.actions)))

    groups = {k: [] for k in ('body', 'scope', 'silencer', 'launcher', 'grenade')}
    mat_stats = Counter()
    max_weights = 0
    for obj in meshes:
        me = obj.data
        mats = [(m.name if m else '') for m in me.materials]
        vdom = {}
        for v in me.vertices:
            gs = [(g.group, g.weight) for g in v.groups if g.weight > 1e-4]
            if gs:
                gidx = max(gs, key=lambda t: t[1])[0]
                gname = {g.index: g.name for g in obj.vertex_groups}.get(gidx, '')
                vdom[v.index] = gname
        if not me.loop_triangles:
            me.calc_loop_triangles()
        mw = obj.matrix_world
        try:
            nm = mw.to_3x3().inverted().transposed()
        except Exception:
            nm = mw.to_3x3()
        if hasattr(me, 'corner_normals'):
            cn = me.corner_normals
            getn = lambda li: cn[li].vector
        else:
            me.calc_normals_split()
            getn = lambda li: me.loops[li].normal
        uvs = me.uv_layers.active.data if me.uv_layers.active else None
        for tri in me.loop_triangles:
            target, mat = classify_triangle(obj, tri, vdom, mats)
            if mat == 'act_arm_perchatka':
                # The HUD camera sits inside the left sleeve and exposes its
                # hollow shoulder end; drop left upper/forearm sleeve geometry
                # and keep only the gloved hand (right arm stays intact).
                sleeve_w, total_w = 0.0, 0.0
                for vi in tri.vertices:
                    for bid, w in vertex_weights(obj, me.vertices[vi], name_to_idx):
                        total_w += w
                        if idx_to_name.get(bid, '') in sleeve_bones:
                            sleeve_w += w
                if total_w > 0 and sleeve_w / total_w > 0.15:
                    continue
            rec = {'mat': mat, 'verts': []}
            for li, vi in zip(tri.loops, tri.vertices):
                v = me.vertices[vi]
                pos = M @ (mw @ v.co)
                nrm = (M3 @ (nm @ getn(li))).normalized()
                uv = (uvs[li].uv.x, uvs[li].uv.y) if uvs else (0.0, 0.0)
                ws = vertex_weights(obj, v, name_to_idx)
                if not ws:
                    ws = [(0, 1.0)]
                max_weights = max(max_weights, len(ws))
                rec['verts'].append((pos, nrm, uv, ws))
            groups[target].append(rec)
            mat_stats[(target, mat)] += 1

    meta = {
        'source': ogf_rel,
        'bones': [{'id': i, 'name': n, 'parent': p} for i, n, p in nodes],
        'bone_count': len(nodes),
        'frame_count': 55,
        'bodygroups': {},
        'materials': sorted(set(k[1] for k in mat_stats)),
        'material_tris': {'%s:%s' % k: v for k, v in mat_stats.items()},
        'max_weights': max_weights,
        'animations': {},
    }
    for target, recs in groups.items():
        if not recs:
            continue
        fname = target + '.smd'
        tris = write_reference_smd(os.path.join(out_dir, fname), rig, nodes, recs)
        meta['bodygroups'][target] = {'file': fname, 'tris': tris}
        print('SMD %-14s tris=%d' % (fname, tris))

    rig.data.pose_position = 'POSE'
    scene = bpy.context.scene
    for action in sorted(bpy.data.actions, key=lambda a: a.name):
        start = int(round(action.frame_range[0]))
        end = int(round(action.frame_range[1]))
        if end < start:
            start, end = end, start
        seq = sanitize_seq(action.name)
        fname = 'anim_%s.smd' % seq
        write_anim_smd(os.path.join(out_dir, fname), rig, nodes, action, start, end, 0)
        low = action.name.lower()
        loop = low.startswith(LOOP_PREFIXES) and '_to_' not in low
        xr = getattr(action, 'xray', None)
        fps = float(getattr(xr, 'fps', 30.0) or 30.0)
        speed = float(getattr(xr, 'speed', 1.0) or 1.0)
        nframes = end - start + 1
        duration = nframes / (fps * speed)
        meta['animations'][seq] = {
            'action': action.name,
            'file': fname,
            'frames': nframes,
            'start': start,
            'end': end,
            'fps': fps,
            'speed': speed,
            'duration': round(duration, 4),
            'loop': bool(loop),
        }
        print('ANIM %-24s frames=%d fps=%.1f speed=%.2f dur=%.3fs loop=%s' % (
            seq, nframes, fps, speed, duration, loop))

    with open(os.path.join(out_dir, 'meta.json'), 'w', encoding='utf-8') as f:
        json.dump(meta, f, indent=1)
    print('DONE', out_dir)


if __name__ == '__main__':
    main()
