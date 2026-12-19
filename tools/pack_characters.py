#!/usr/bin/env python3
"""Pack the browser build's villagers (chars/villm.json, villf.json, sage.json: 13-bone v2 sculpts)
into skinned GLBs for Godot, with the old 13-bone clips (idle, kneel_hold, scared) plus a
procedural walk and a talk loop.

  python3 tools/pack_villagers.py <browser repo> <godot project>

The rig follows makeRig() in the browser index.html: hips at the pelvis, spine on the hips,
neck at (0, head.y-0.13, head.z), arm/leg chains whose rest pose is "limb straight down"
(identity rotations). The mesh was bound with each chain rotated to point along its real
segment (q1/q2), so the inverse bind matrices come from that aligned pose."""
import sys, json, base64, gzip, struct, math, os
import numpy as np

SRC, DST = sys.argv[1], sys.argv[2]
BONES = ['hips', 'spine', 'neck', 'lsh', 'lel', 'lha', 'rsh', 'rel', 'rha', 'lhp', 'lkn', 'rhp', 'rkn', 'lan', 'ran']
PARENT = [-1, 0, 1, 1, 3, 4, 1, 6, 7, 0, 9, 0, 11, 10, 12]
NB = len(BONES)   # 13 animated bones + 2 unweighted ankle ends for foot IK

def q_from_units(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    r = float(np.dot(a, b)) + 1.0
    if r < 1e-6:
        v = np.array([-a[1], a[0], 0.0]) if abs(a[0]) > abs(a[2]) else np.array([0.0, -a[2], a[1]])
        q = np.array([v[0], v[1], v[2], 0.0])
    else:
        c = np.cross(a, b); q = np.array([c[0], c[1], c[2], r])
    return q / np.linalg.norm(q)

def q_mat(q):
    x, y, z, w = q
    return np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
                     [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
                     [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])

def q_inv(q): return np.array([-q[0], -q[1], -q[2], q[3]])

def q_axis(ax, ang):
    s = math.sin(ang / 2); return np.array([ax[0]*s, ax[1]*s, ax[2]*s, math.cos(ang / 2)])

def q_mul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return np.array([aw*bx+ax*bw+ay*bz-az*by, aw*by-ax*bz+ay*bw+az*bx, aw*bz+ax*by-ay*bx+az*bw, aw*bw-ax*bx-ay*by-az*bz])

def load_char(k):
    d = json.load(open(f'{SRC}/chars/{k}.json'))
    buf = gzip.decompress(base64.b64decode(d['gz']))
    hl = struct.unpack('<I', buf[:4])[0]
    meta = json.loads(buf[4:4+hl]); base = 4 + hl
    A = {}
    for a in meta['arrays']:
        A[a['name']] = np.frombuffer(buf, dtype=np.dtype(a['dtype']), count=a['length'], offset=base + a['offset'])
    return meta, A

def load_clip(name):
    c = json.load(open(f'{SRC}/anim/{name}.json'))
    q = np.array(c['q'], dtype=np.float64).reshape(c['n'], 13, 4)
    return c['fps'], q, np.array(c['dy'])

def walk_clip(n=24, dur=1.1):
    qs = np.zeros((n, 13, 4)); qs[..., 3] = 1; dy = np.zeros(n)
    X = (1, 0, 0); Y = (0, 1, 0); Z = (0, 0, 1)
    for f in range(n):
        p = f / n * 2 * math.pi
        s = math.sin(p)
        qs[f, 9] = q_axis(X, -0.42 * s)                       # left hip: forward when s>0
        qs[f, 11] = q_axis(X, 0.42 * s)
        qs[f, 10] = q_axis(X, 0.15 + 0.5 * max(0.0, math.sin(p + 2.2)))   # knee bends while the leg swings
        qs[f, 12] = q_axis(X, 0.15 + 0.5 * max(0.0, math.sin(p + 2.2 + math.pi)))
        qs[f, 3] = q_mul(q_axis(X, 0.3 * s), q_axis(Z, -0.08))     # arms swing against the legs
        qs[f, 6] = q_mul(q_axis(X, -0.3 * s), q_axis(Z, 0.08))
        qs[f, 4] = q_axis(X, -0.25 - 0.12 * max(0, -s)); qs[f, 7] = q_axis(X, -0.25 - 0.12 * max(0, s))
        qs[f, 0] = q_axis(Y, 0.07 * s)
        qs[f, 1] = q_mul(q_axis(Y, -0.1 * s), q_axis(X, 0.05))
        qs[f, 2] = q_axis(Y, 0.04 * s)
        dy[f] = 0.012 * math.cos(2 * p)
    return n / dur, qs, dy

def stand_clip(n=40, dur=4.0):
    qs = np.zeros((n, 13, 4)); qs[..., 3] = 1; dy = np.zeros(n)
    X = (1, 0, 0); Y = (0, 1, 0); Z = (0, 0, 1)
    for f in range(n):
        p = f / n * 2 * math.pi
        b = math.sin(p)
        qs[f, 3] = q_mul(q_axis(Z, -0.07 - 0.015 * b), q_axis(X, 0.04)); qs[f, 6] = q_mul(q_axis(Z, 0.07 + 0.015 * b), q_axis(X, 0.04))
        qs[f, 4] = q_axis(X, -0.18); qs[f, 7] = q_axis(X, -0.18)
        qs[f, 1] = q_axis(X, 0.015 * b)
        qs[f, 2] = q_mul(q_axis(Y, 0.12 * math.sin(p * 0.5 + 0.7)), q_axis(X, -0.02 * b))
        qs[f, 9] = q_axis(Z, -0.03); qs[f, 11] = q_axis(Z, 0.03)
        qs[f, 10] = q_axis(X, 0.04); qs[f, 12] = q_axis(X, 0.04)
        dy[f] = -0.004 + 0.002 * b
    return n / dur, qs, dy

def talk_clip(n=40, dur=2.4):
    qs = np.zeros((n, 13, 4)); qs[..., 3] = 1; dy = np.zeros(n)
    X = (1, 0, 0); Y = (0, 1, 0); Z = (0, 0, 1)
    for f in range(n):
        p = f / n * 2 * math.pi
        qs[f, 6] = q_mul(q_axis(X, -0.55 + 0.22 * math.sin(p * 2)), q_axis(Z, 0.25))
        qs[f, 7] = q_axis(X, -1.15 + 0.2 * math.sin(p * 2 + 1))
        qs[f, 3] = q_axis(Z, -0.1); qs[f, 4] = q_axis(X, -0.2)
        qs[f, 2] = q_mul(q_axis(Y, 0.18 * math.sin(p)), q_axis(X, 0.06 * math.sin(p * 3)))
        qs[f, 1] = q_axis(Y, 0.05 * math.sin(p))
    return n / dur, qs, dy

def garments(k, J):
    """Clothes as offset shells of the body (the browser build's addWrap): each is a list of
    (name, predicate(p, n, bone) -> bool, thickness)."""
    pel, lkn, lsh, le, nk = J['pelvis'], J['lkn'], J['lsh'], J['leye'], J['neck']
    if k == 'villf':
        return [('choli', lambda p, n, b: b in (1, 2) and pel[1] + .22 < p[1] < nk[1] - .02, .012),
                ('pallu', lambda p, n, b: b in (1, 0) and pel[1] - .04 < p[1] < nk[1] and abs((p[0] + .12) - (p[1] - pel[1]) * .55) < .11, .045),
                ('lehnga', lambda p, n, b: (b == 0 or b >= 9) and .08 < p[1] < pel[1] + .1, .03)]
    if k in ('villm', 'sage'):
        return [('dhoti', lambda p, n, b: (b == 0 or b >= 9) and lkn[1] - .12 < p[1] < pel[1] + .07, .022),
                ('kurta', lambda p, n, b: b in (1, 0, 3, 6) and pel[1] - .05 < p[1] < nk[1] - .03 and (b < 3 or p[1] > lsh[1] - .16), .012),
                ('ang', lambda p, n, b: b == 1 and pel[1] + .1 < p[1] < nk[1] and abs((p[0] - .1) + (p[1] - pel[1]) * .6) < .07, .014),
                ('pagri', lambda p, n, b: b == 2 and p[1] > le[1] + .02, .035)]
    if k in ('ghoul', 'preta', 'vetala2'):
        return [('rags', lambda p, n, b: (b == 0 or b >= 9) and lkn[1] + .05 < p[1] < pel[1] + .05, .02)]
    return []

def pack(k, out, clip_set):
    meta, A = load_char(k)
    J = {n: np.array(v, dtype=np.float64) for n, v in meta['joints'].items()}
    pel = J['pelvis']
    NO = np.array([0.0, J['head'][1] - 0.13, J['head'][2]])
    # rest translations (local) and aligned rotations used for binding
    T = [np.zeros(3) for _ in BONES]; RA = [np.array([0, 0, 0, 1.0]) for _ in BONES]
    T[0] = np.array([0.0, pel[1], pel[2]])
    T[2] = NO - pel
    DN = np.array([0.0, -1.0, 0.0])
    for (a, b, c, i1, i2, i3) in [('lsh', 'lel', 'lha', 3, 4, 5), ('rsh', 'rel', 'rha', 6, 7, 8),
                                  ('lhp', 'lkn', 'lan', 9, 10, 13), ('rhp', 'rkn', 'ran', 11, 12, 14)]:
        pa, pb, pc = J[a], J[b], J[c]
        T[i1] = pa - pel
        d1 = pb - pa; d2 = pc - pb
        q1 = q_from_units(DN, d1); RA[i1] = q1
        T[i2] = np.array([0, -np.linalg.norm(d1), 0])
        q2 = q_from_units(DN, q_mat(q_inv(q1)) @ d2); RA[i2] = q2
        if i3 is not None:
            T[i3] = np.array([0, -np.linalg.norm(d2), 0])
    W = []
    for i in range(NB):
        M = np.eye(4); M[:3, :3] = q_mat(RA[i]); M[:3, 3] = T[i]
        W.append(M if PARENT[i] < 0 else W[PARENT[i]] @ M)
    IBM = np.array([np.linalg.inv(m).T.flatten() for m in W], dtype=np.float32)   # column-major

    pos = A['pos'].reshape(-1, 3).astype(np.float32)
    nor = (A['nor'].reshape(-1, 3).astype(np.float32) / 127.0)
    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-6)
    uv = A['uv'].reshape(-1, 2).astype(np.float32).copy()
    uv[:, 1] = 1.0 - uv[:, 1]           # three.js flipY textures -> glTF top-left origin
    ski = A['ski'].reshape(-1, 4).astype(np.uint8)
    skw = A['skw'].reshape(-1, 4).astype(np.float32)
    skw /= np.maximum(skw.sum(axis=1, keepdims=True), 1e-6)
    skw = np.round(skw * 255).astype(np.int32)
    skw[:, 0] += 255 - skw.sum(axis=1)
    skw = np.clip(skw, 0, 255).astype(np.uint8)
    idx = A['idx'].astype(np.uint32)

    blob = bytearray(); views = []; accs = []
    def add(arr, target=None, comp=None, typ=None, norm=False, minmax=False):
        nonlocal blob
        while len(blob) % 4: blob += b'\0'
        b = arr.tobytes(); off = len(blob); blob += b
        v = {'buffer': 0, 'byteOffset': off, 'byteLength': len(b)}
        if target: v['target'] = target
        views.append(v)
        a = {'bufferView': len(views) - 1, 'componentType': comp, 'count': int(arr.shape[0]), 'type': typ}
        if norm: a['normalized'] = True
        if minmax:
            a['min'] = arr.min(axis=0).tolist() if arr.ndim > 1 else [float(arr.min())]
            a['max'] = arr.max(axis=0).tolist() if arr.ndim > 1 else [float(arr.max())]
        accs.append(a); return len(accs) - 1
    FL, UB, UI = 5126, 5121, 5125
    aP = add(pos, 34962, FL, 'VEC3', minmax=True)
    aN = add(nor.astype(np.float32), 34962, FL, 'VEC3')
    aT = add(uv, 34962, FL, 'VEC2')
    aJ = add(ski, 34962, UB, 'VEC4')
    aW = add(skw, 34962, UB, 'VEC4', norm=True)
    mats = []; prims = []
    for g in meta['groups']:
        ii = idx[g['start']: g['start'] + g['count']]
        aI = add(ii, 34963, UI, 'SCALAR')
        name = g['name']
        if name == 'eye':
            mats.append({'name': k + '_eye', 'pbrMetallicRoughness': {'baseColorFactor': [0.05, 0.035, 0.03, 1], 'roughnessFactor': 0.15, 'metallicFactor': 0}})
        elif name == 'teeth':
            mats.append({'name': k + '_teeth', 'pbrMetallicRoughness': {'baseColorFactor': [0.85, 0.82, 0.75, 1], 'roughnessFactor': 0.4, 'metallicFactor': 0}})
        else:
            mats.append({'name': k + '_' + name, 'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 1, 1], 'roughnessFactor': 0.8, 'metallicFactor': 0}})
        prims.append({'attributes': {'POSITION': aP, 'NORMAL': aN, 'TEXCOORD_0': aT, 'JOINTS_0': aJ, 'WEIGHTS_0': aW},
                      'indices': aI, 'material': len(mats) - 1})
    # garments: separate meshes on the same skin so each villager can show / colour them
    skin_g = [g for g in meta['groups'] if g['name'] == 'skin'][0]
    dom = np.argmax(A['skw'].reshape(-1, 4), axis=1)
    domb = ski[np.arange(len(ski)), dom]
    tri = idx[skin_g['start']: skin_g['start'] + skin_g['count']].reshape(-1, 3)
    extra = []
    for gname, pred, th in garments(k, J):
        ok = np.array([bool(pred(pos[i], nor[i], int(domb[i]))) for i in range(len(pos))])
        tt = tri[ok[tri].all(axis=1)]
        if len(tt) == 0:
            continue
        used = np.unique(tt)
        remap = -np.ones(len(pos), np.int64); remap[used] = np.arange(len(used))
        gp = (pos[used] + nor[used] * th).astype(np.float32)
        gn = nor[used].astype(np.float32)
        guv = np.stack([np.arctan2(pos[used, 0], pos[used, 2]) * .5, pos[used, 1] * 2.5], 1).astype(np.float32)
        gi = remap[tt].astype(np.uint32).reshape(-1)
        mats.append({'name': gname, 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [0.8, 0.75, 0.65, 1], 'roughnessFactor': 0.9, 'metallicFactor': 0}})
        prim = {'attributes': {'POSITION': add(gp, 34962, FL, 'VEC3', minmax=True), 'NORMAL': add(gn, 34962, FL, 'VEC3'),
                               'TEXCOORD_0': add(guv, 34962, FL, 'VEC2'), 'JOINTS_0': add(np.ascontiguousarray(ski[used]), 34962, UB, 'VEC4'),
                               'WEIGHTS_0': add(np.ascontiguousarray(skw[used]), 34962, UB, 'VEC4', norm=True)},
                'indices': add(gi, 34963, UI, 'SCALAR'), 'material': len(mats) - 1}
        extra.append((gname, prim))
    aIBM = add(IBM.reshape(NB, 16), None, FL, 'MAT4')
    nodes = []
    for i, n in enumerate(BONES):
        nd = {'name': n, 'translation': T[i].tolist()}
        ch = [j for j in range(NB) if PARENT[j] == i]
        if ch: nd['children'] = ch
        nodes.append(nd)
    nodes.append({'name': k, 'mesh': 0, 'skin': 0})
    meshes = [{'name': k, 'primitives': prims}]
    kids = [0, NB]
    for gname, prim in extra:
        meshes.append({'name': gname, 'primitives': [prim]})
        kids.append(len(nodes))
        nodes.append({'name': gname, 'mesh': len(meshes) - 1, 'skin': 0})
    root_i = len(nodes)
    nodes.append({'name': k + '_root', 'children': kids})
    anims = []
    clips = clip_set()
    bodyY = pel[1] - 0.05
    for cname, (fps, q, dy) in clips.items():
        nf = q.shape[0]
        tt = (np.arange(nf) / fps).astype(np.float32)
        aTime = add(tt, None, FL, 'SCALAR', minmax=True)
        ch = []; sm = []
        for b in range(13):
            qq = q[:, b, :].astype(np.float32).copy()
            qq /= np.maximum(np.linalg.norm(qq, axis=1, keepdims=True), 1e-6)
            for f in range(1, nf):       # keep hemispheres continuous
                if np.dot(qq[f], qq[f - 1]) < 0: qq[f] = -qq[f]
            aR = add(qq, None, FL, 'VEC4')
            sm.append({'input': aTime, 'output': aR, 'interpolation': 'LINEAR'})
            ch.append({'sampler': len(sm) - 1, 'target': {'node': b, 'path': 'rotation'}})
        tr = np.tile(T[0].astype(np.float32), (nf, 1))
        tr[:, 1] = pel[1] + dy * bodyY
        aTr = add(tr, None, FL, 'VEC3')
        sm.append({'input': aTime, 'output': aTr, 'interpolation': 'LINEAR'})
        ch.append({'sampler': len(sm) - 1, 'target': {'node': 0, 'path': 'translation'}})
        anims.append({'name': cname, 'samplers': sm, 'channels': ch})
    while len(blob) % 4: blob += b'\0'
    gltf = {'asset': {'version': '2.0', 'generator': 'astra pack_villagers'},
            'scene': 0, 'scenes': [{'nodes': [root_i]}], 'nodes': nodes,
            'meshes': meshes, 'materials': mats,
            'skins': [{'joints': list(range(NB)), 'inverseBindMatrices': aIBM, 'skeleton': 0}],
            'animations': anims, 'buffers': [{'byteLength': len(blob)}],
            'bufferViews': views, 'accessors': accs}
    js = json.dumps(gltf, separators=(',', ':')).encode()
    while len(js) % 4: js += b' '
    with open(out, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack('<II', len(blob), 0x004E4942)); f.write(blob)
    # small sidecar: eye spots relative to the neck bone, height, for glowing eyes / hit boxes
    meta_out = {'height': float(J['headTop'][1]), 'pelvis': float(pel[1]),
                'eyes': [(J['leye'] - pel - T[2]).tolist(), (J['reye'] - pel - T[2]).tolist()]}
    json.dump(meta_out, open(out.replace('.glb', '.json'), 'w'))
    print(k, 'verts', len(pos), 'tris', len(idx) // 3, 'bytes', os.path.getsize(out))

def _blank(n):
    qs = np.zeros((n, 13, 4)); qs[..., 3] = 1
    return qs, np.zeros(n)

X3, Y3, Z3 = (1, 0, 0), (0, 1, 0), (0, 0, 1)

def sweep_clip(n=36, dur=1.6):
    """Bent over, both hands low on a broom, sweeping side to side."""
    qs, dy = _blank(n)
    for f in range(n):
        p = f / n * 2 * math.pi; s_ = math.sin(p)
        qs[f, 1] = q_mul(q_axis(Y3, 0.18 * s_), q_axis(X3, 0.55))
        qs[f, 0] = q_axis(Y3, -0.08 * s_)
        qs[f, 2] = q_axis(X3, -0.25)
        for sh, el, side in ((3, 4, -1), (6, 7, 1)):
            qs[f, sh] = q_mul(q_axis(Y3, 0.35 * s_), q_mul(q_axis(Z3, 0.12 * side), q_axis(X3, -0.75)))
            qs[f, el] = q_axis(X3, -0.45)
        qs[f, 9] = q_axis(X3, -0.35); qs[f, 11] = q_axis(X3, -0.25)
        qs[f, 10] = q_axis(X3, 0.45); qs[f, 12] = q_axis(X3, 0.35)
        dy[f] = -0.05
    return n / dur, qs, dy

def carry_clip():
    """Walking with a water pot balanced on the head, right hand steadying it."""
    fps, qs, dy = walk_clip()
    qs = qs.copy()
    for f in range(qs.shape[0]):
        qs[f, 6] = q_mul(q_axis(Z3, 0.35), q_axis(X3, -2.55))
        qs[f, 7] = q_axis(X3, -1.35)
        qs[f, 2] = q_axis(X3, -0.04)
    return fps, qs, dy

def pound_clip(n=30, dur=1.2):
    """Pounding grain: both hands raise a long pestle and drive it down."""
    qs, dy = _blank(n)
    for f in range(n):
        p = f / n
        k = 0.5 - 0.5 * math.cos(p * 2 * math.pi)            # 0 down .. 1 up
        k = k ** 0.7
        for sh, el, side in ((3, 4, -1), (6, 7, 1)):
            qs[f, sh] = q_mul(q_axis(Z3, 0.18 * side), q_axis(X3, -0.9 - 1.5 * k))
            qs[f, el] = q_axis(X3, -0.9 + 0.5 * k)
        qs[f, 1] = q_axis(X3, 0.22 - 0.2 * k)
        qs[f, 10] = q_axis(X3, 0.25 - 0.15 * k); qs[f, 12] = q_axis(X3, 0.25 - 0.15 * k)
        qs[f, 9] = q_axis(X3, -0.15); qs[f, 11] = q_axis(X3, -0.15)
        dy[f] = -0.02 + 0.015 * k
    return n / dur, qs, dy

def draw_clip(n=32, dur=1.6):
    """Hauling the well rope hand over hand."""
    qs, dy = _blank(n)
    for f in range(n):
        p = f / n * 2 * math.pi
        a = 0.5 + 0.5 * math.sin(p); b = 0.5 + 0.5 * math.sin(p + math.pi)
        qs[f, 3] = q_mul(q_axis(Z3, -0.1), q_axis(X3, -0.7 - 1.4 * a)); qs[f, 4] = q_axis(X3, -0.3 - 0.6 * (1 - a))
        qs[f, 6] = q_mul(q_axis(Z3, 0.1), q_axis(X3, -0.7 - 1.4 * b)); qs[f, 7] = q_axis(X3, -0.3 - 0.6 * (1 - b))
        qs[f, 1] = q_axis(X3, -0.08)
        qs[f, 9] = q_axis(X3, -0.2); qs[f, 10] = q_axis(X3, 0.2)
    return n / dur, qs, dy

def villager_clips():
    return {'idle': stand_clip(), 'guard': load_clip('idle'), 'walk': walk_clip(), 'talk': talk_clip(),
            'work': load_clip('kneel_hold'), 'scared': load_clip('scared'), 'run': load_clip('run'),
            'hurt': load_clip('hurt_walk'), 'sweep': sweep_clip(), 'carry': carry_clip(),
            'pound': pound_clip(), 'draw': draw_clip()}

def enemy_clips():
    return {'idle': load_clip('idle'), 'walk': load_clip('zombie'), 'run': load_clip('zrun'),
            'attack': load_clip('attack'), 'attack2': load_clip('attack2'), 'slash': load_clip('slash'),
            'hurt': load_clip('hurt_walk'), 'death': load_clip('death')}

os.makedirs(f'{DST}/assets/characters/villagers', exist_ok=True)
os.makedirs(f'{DST}/assets/characters/enemies', exist_ok=True)
for k in ['villm', 'villf', 'sage']:
    pack(k, f'{DST}/assets/characters/villagers/{k}.glb', villager_clips)
for k in ['vetala2', 'ghoul', 'preta', 'brute']:
    pack(k, f'{DST}/assets/characters/enemies/{k}.glb', enemy_clips)
