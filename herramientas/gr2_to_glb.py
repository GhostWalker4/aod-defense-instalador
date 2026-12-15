"""Convierte un modelo Granny 2 (.gr2) de Army of Darkness Defense a glTF
binario (.glb) con la misma estructura que espera el rebuild en Godot
(rebuild/scripts/granny_actor_3d.gd):

  * un nodo por hueso del esqueleto, con el nombre del hueso de Granny;
  * una única malla con una primitiva por malla Granny, piel rígida (cada
    vértice al 100 % sobre el hueso de su BoneBinding);
  * un clip de animación por animación Granny, muestreado a 24 fps
    (N = max(2, floor(duración*24)+1) muestras) con traslación, rotación y
    escala de todos los huesos, interpolación LINEAR.

Uso: python gr2_to_glb.py entrada.gr2 salida.glb
"""
import json
import math
import struct
import sys

import numpy as np

sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
import curves
import gr2

FPS = 24.0


def _real(v):
    return v['Real32'] if isinstance(v, dict) else v


def scale_from_ss(ss):
    m = np.array(ss, dtype=np.float64).reshape(3, 3)
    return [float(np.linalg.norm(m[:, c])) for c in range(3)]


def _qnorm(q):
    q = np.array(q, dtype=np.float64)
    n = np.linalg.norm(q)
    return q / n if n else np.array([0, 0, 0, 1.0])


class _Buf:
    def __init__(self):
        self.data = bytearray()
        self.views = []
        self.accessors = []

    def add(self, arr, ctype, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(self.data) % 4:
            self.data.append(0)
        off = len(self.data)
        self.data += arr.tobytes()
        view = {'buffer': 0, 'byteOffset': off, 'byteLength': arr.nbytes}
        if target:
            view['target'] = target
        self.views.append(view)
        acc = {'bufferView': len(self.views) - 1, 'componentType': ctype,
               'count': int(arr.shape[0]), 'type': typ}
        if minmax:
            a2 = arr.reshape(arr.shape[0], -1)
            acc['min'] = [float(x) for x in a2.min(axis=0)]
            acc['max'] = [float(x) for x in a2.max(axis=0)]
        self.accessors.append(acc)
        return len(self.accessors) - 1


def sample_count(duration):
    return max(2, int(math.floor(duration * FPS)) + 1)


def convert(gr2_path, out_path, flip_v=True):
    root = gr2.GR2(gr2_path).root()
    model = root['Models'][0]
    skel = model['Skeleton']
    gbones = skel['Bones']
    # orden de nodos: preorden del árbol de huesos (hijos por índice Granny)
    kids = {}
    for i, b in enumerate(gbones):
        kids.setdefault(b['ParentIndex'], []).append(i)
    order = []
    stack = list(reversed(kids.get(-1, [])))
    while stack:
        i = stack.pop()
        order.append(i)
        stack.extend(reversed(kids.get(i, [])))
    remap = {g: k for k, g in enumerate(order)}
    bones = [dict(gbones[g], ParentIndex=(remap[gbones[g]['ParentIndex']] if gbones[g]['ParentIndex'] >= 0 else -1)) for g in order]
    bone_index = {b['Name']: i for i, b in enumerate(bones)}
    buf = _Buf()

    # ---- nodos de huesos ----
    nodes = []
    rest = []
    for b in bones:
        tr = b['Transform']
        t = [float(x) for x in tr['Position']]
        r = [float(x) for x in _qnorm(tr['Orientation'])]
        s = scale_from_ss(tr['ScaleShear'])
        rest.append((t, r, s))
        n = {'name': b['Name']}
        if any(t):
            n['translation'] = t
        if r != [0.0, 0.0, 0.0, 1.0]:
            n['rotation'] = r
        if s != [1.0, 1.0, 1.0]:
            n['scale'] = s
        nodes.append(n)
    for i, b in enumerate(bones):
        p = b['ParentIndex']
        if p >= 0:
            nodes[p].setdefault('children', []).append(i)
    roots = [i for i, b in enumerate(bones) if b['ParentIndex'] < 0]

    # ---- matrices de bind inversas ----
    # InverseWorldTransform de Granny, corregida por la raíz: si la pose de la
    # raíz guardada por Granny no coincide con su TRS (drummer_skeleton lleva un
    # desplazamiento, mini_ash un espejo), se re-expresa respecto al TRS de la
    # raíz, como en los .glb originales del rebuild.
    def iwt(b):
        return np.array([_real(x) for x in b['InverseWorldTransform']], dtype=np.float64).reshape(4, 4).T

    def root_of(i):
        while bones[i]['ParentIndex'] >= 0:
            i = bones[i]['ParentIndex']
        return i
    world = {}

    def wmat(i):
        if i not in world:
            t, r, s_ = rest[i]
            x, y, z, w = r
            R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            M = np.eye(4)
            M[:3, :3] = R * np.array(s_)
            M[:3, 3] = t
            p_ = bones[i]['ParentIndex']
            world[i] = wmat(p_) @ M if p_ >= 0 else M
        return world[i]
    mats = []
    for i, b in enumerate(bones):
        ro = root_of(i)
        fix = np.linalg.inv(iwt(bones[ro])) @ np.linalg.inv(wmat(ro))
        mats.append((iwt(b) @ fix).T.reshape(16))
    ibm = np.array(mats, dtype=np.float32)
    ibm_acc = buf.add(ibm, 5126, 'MAT4')

    # ---- malla ----
    prims = []
    for mesh in root['Meshes']:
        verts = mesh['PrimaryVertexData']['Vertices']
        pos = np.array([v['Position'] for v in verts], dtype=np.float32)
        nrm = np.array([v['Normal'] for v in verts], dtype=np.float32)
        uv = np.array([v['TextureCoordinates0'] for v in verts], dtype=np.float32)
        if flip_v:
            uv[:, 1] = 1.0 - uv[:, 1]
        ln = np.linalg.norm(nrm, axis=1, keepdims=True)
        nrm = np.where(ln > 0, nrm / np.where(ln > 0, ln, 1), np.array([0, 0, 1], dtype=np.float32))
        bb = mesh['BoneBindings']
        if 'BoneIndices' in verts[0]:
            local = [bone_index[x['BoneName']] for x in bb]
            joints = np.array([[local[i] for i in v['BoneIndices']] for v in verts], dtype=np.uint16)
            weights = np.array([v['BoneWeights'] for v in verts], dtype=np.float32)
            weights /= np.maximum(weights.sum(axis=1, keepdims=True), 1e-9)
        else:
            j = bone_index[bb[0]['BoneName']]
            joints = np.full((len(verts), 4), j, dtype=np.uint16)
            weights = np.zeros((len(verts), 4), dtype=np.float32)
            weights[:, 0] = 1.0
        idx = mesh['PrimaryTopology']['Indices']
        idx = np.array([next(iter(x.values())) for x in idx] if idx and isinstance(idx[0], dict) else idx, dtype=np.uint32)
        prims.append({'attributes': {
            'POSITION': buf.add(pos, 5126, 'VEC3', 34962, minmax=True),
            'NORMAL': buf.add(nrm, 5126, 'VEC3', 34962),
            'TEXCOORD_0': buf.add(uv, 5126, 'VEC2', 34962),
            'JOINTS_0': buf.add(joints, 5123, 'VEC4', 34962),
            'WEIGHTS_0': buf.add(weights, 5126, 'VEC4', 34962)},
            'indices': buf.add(idx, 5125, 'SCALAR', 34963)})

    # ---- animaciones ----
    anims = []
    for an in root['Animations']:
        if not an['TrackGroups']:
            continue
        tg = an['TrackGroups'][0]
        tracks = {t['Name']: t for t in tg['TransformTracks']}
        dur = float(an['Duration'])
        n = sample_count(dur)
        times = np.linspace(0.0, dur, n).astype(np.float32)
        t_acc = buf.add(times.reshape(-1, 1), 5126, 'SCALAR', minmax=True)
        channels, samplers = [], []
        for bi, b in enumerate(bones):
            tr = tracks.get(b['Name'])
            if tr is None:
                T = np.tile(rest[bi][0], (n, 1))
                R = np.tile(rest[bi][1], (n, 1))
                S = np.tile(rest[bi][2], (n, 1))
            else:
                pc = curves.decode(tr['PositionCurve'], 3)
                oc = curves.decode(tr['OrientationCurve'], 4)
                sc = curves.decode(tr['ScaleShearCurve'], 9)
                T = np.array([curves.evaluate(pc, float(t)) if pc else (0.0, 0.0, 0.0) for t in times])
                R = np.array([_qnorm(curves.evaluate(oc, float(t), quat=True)) if oc else (0, 0, 0, 1.0) for t in times])
                S = np.array([scale_from_ss(curves.evaluate(sc, float(t))) if sc else (1.0, 1.0, 1.0) for t in times])
                for k in range(1, n):  # continuidad de signo
                    if np.dot(R[k - 1], R[k]) < 0:
                        R[k] = -R[k]
            for path, arr, typ in (('translation', T, 'VEC3'), ('rotation', R, 'VEC4'), ('scale', S, 'VEC3')):
                samplers.append({'input': t_acc, 'interpolation': 'LINEAR',
                                 'output': buf.add(arr.astype(np.float32), 5126, typ)})
                channels.append({'sampler': len(samplers) - 1, 'target': {'node': bi, 'path': path}})
        anims.append({'name': an['Name'], 'channels': channels, 'samplers': samplers})

    mesh_node = len(nodes)
    nodes.append({'name': model['Name'], 'mesh': 0, 'skin': 0})
    nodes.append({'name': model['Name'] + '_root', 'children': [mesh_node] + roots})
    gltf = {
        'asset': {'version': '2.0', 'generator': 'aod-instalador gr2_to_glb.py'},
        'scene': 0, 'scenes': [{'nodes': [len(nodes) - 1]}],
        'nodes': nodes,
        'meshes': [{'primitives': prims}],
        'skins': [{'name': skel['Name'], 'joints': list(range(len(bones))), 'inverseBindMatrices': ibm_acc}],
        'animations': anims,
        'accessors': buf.accessors, 'bufferViews': buf.views,
        'buffers': [{'byteLength': len(buf.data)}],
    }
    js = json.dumps(gltf, separators=(',', ':')).encode()
    js += b' ' * ((4 - len(js) % 4) % 4)
    bin_ = bytes(buf.data) + b'\0' * ((4 - len(buf.data) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bin_)
    with open(out_path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, total))
        f.write(struct.pack('<II', len(js), 0x4E4F534A) + js)
        f.write(struct.pack('<II', len(bin_), 0x004E4942) + bin_)


if __name__ == '__main__':
    convert(sys.argv[1], sys.argv[2])
