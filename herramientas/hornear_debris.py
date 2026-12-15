"""Genera rebuild/assets/debris/*.webp: los trozos que salen volando al morir
los esqueletos. Cada trozo es un quad plano de la malla Granny (o el .obj del
casco, para las cabezas) dibujado con su textura a SS píxeles por unidad.

Uso: python hornear_debris.py <carpeta_rebuild> <carpeta_assets.archondb> <manifiesto.json>
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gr2  # noqa: E402

OFF = (-0.5, 0.0)  # desplazamiento de muestreo, calibrado contra el rebuild original


def load_tex(path):
    return np.asarray(Image.open(path).convert('RGBA'), dtype=np.float32) / 255.0


def sample(tex, u, v):
    """Bilineal con coordenadas UV de Max (V hacia arriba), con repetición acotada."""
    h, w = tex.shape[:2]
    x = u * w - 0.5
    y = (1.0 - v) * h - 0.5
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = (x - x0)[..., None]
    fy = (y - y0)[..., None]

    def px(yy, xx):
        return tex[np.clip(yy, 0, h - 1), np.clip(xx, 0, w - 1)]
    # premultiplicado para no arrastrar color de los píxeles transparentes
    def pm(c):
        return np.concatenate([c[..., :3] * c[..., 3:], c[..., 3:]], axis=-1)
    c = (pm(px(y0, x0)) * (1 - fx) * (1 - fy) + pm(px(y0, x0 + 1)) * fx * (1 - fy)
         + pm(px(y0 + 1, x0)) * (1 - fx) * fy + pm(px(y0 + 1, x0 + 1)) * fx * fy)
    return c


def raster(tris, tex, ss):
    """tris: lista de (P[3,3], UV[3,2]). Devuelve imagen RGBA uint8 y (w, h) en mundo."""
    allp = np.vstack([t[0] for t in tris])
    mn, mx = allp.min(0), allp.max(0)
    w, h = mx[0] - mn[0], mx[1] - mn[1]
    W, H = max(1, math.ceil(w * ss - 1e-6)), max(1, math.ceil(h * ss - 1e-6))
    out = np.zeros((H, W, 4), np.float32)
    zbuf = np.full((H, W), -np.inf)
    jj, ii = np.mgrid[0:H, 0:W]
    X = mn[0] + (ii + 0.5 + OFF[0]) / ss
    Y = mx[1] - (jj + 0.5 + OFF[1]) / ss
    for P, UV in sorted(tris, key=lambda t: t[0][:, 2].mean()):
        (x0, y0, z0), (x1, y1, z1), (x2, y2, z2) = P
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(den) < 1e-12:
            continue
        a = ((y1 - y2) * (X - x2) + (x2 - x1) * (Y - y2)) / den
        b = ((y2 - y0) * (X - x2) + (x0 - x2) * (Y - y2)) / den
        c = 1 - a - b
        eps = -1e-4
        inside = (a >= eps) & (b >= eps) & (c >= eps)
        z = a * z0 + b * z1 + c * z2
        m = inside & (z > zbuf + 1e-6)
        if not m.any():
            continue
        u = a * UV[0, 0] + b * UV[1, 0] + c * UV[2, 0]
        v = a * UV[0, 1] + b * UV[1, 1] + c * UV[2, 1]
        col = sample(tex, u[m], v[m])
        dst = out[m]
        out[m] = col + dst * (1 - col[..., 3:])  # sobre (premultiplicado)
        zbuf[m] = z[m]
    rgb = np.where(out[..., 3:] > 0, out[..., :3] / np.maximum(out[..., 3:], 1e-6), 0)
    img = np.concatenate([rgb, out[..., 3:]], axis=-1)
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8), (round(float(w), 2), round(float(h), 2))


def gr2_tris(path):
    r = gr2.GR2(path).root()
    out = {}
    for m in r['Meshes']:
        vs = m['PrimaryVertexData']['Vertices']
        P = np.array([v['Position'] for v in vs], dtype=np.float64)
        UV = np.array([v['TextureCoordinates0'] for v in vs], dtype=np.float64)
        idx = [next(iter(x.values())) if isinstance(x, dict) else x for x in m['PrimaryTopology']['Indices']]
        out[m['Name']] = [(P[list(idx[k:k + 3])], UV[list(idx[k:k + 3])]) for k in range(0, len(idx), 3)]
    return out


def obj_tris(path):
    vs, vts, tris = [], [], []
    for line in open(path, encoding='latin-1'):
        p = line.split()
        if not p:
            continue
        if p[0] == 'v':
            vs.append([float(x) for x in p[1:4]])
        elif p[0] == 'vt':
            vts.append([float(x) for x in p[1:3]])
        elif p[0] == 'f':
            fi = []
            for tok in p[1:]:
                c = tok.split('/')
                vi = int(c[0]) - 1
                ti = int(c[1]) - 1 if len(c) > 1 and c[1] else vi
                fi.append((vi, ti))
            for k in range(1, len(fi) - 1):
                tri = [fi[0], fi[k], fi[k + 1]]
                tris.append((np.array([vs[a] for a, _ in tri]), np.array([vts[b] for _, b in tri])))
    return tris


def main(rebuild, archon, manifest):
    man = json.load(open(manifest, encoding='utf-8'))
    glb_src = {os.path.basename(e['dest'])[:-4]: e['src'] for e in man['archivos'] if e['op'] == 'gr2_a_glb'}
    debris = json.load(open(os.path.join(rebuild, 'data', 'debris.json')))
    attach = json.load(open(os.path.join(rebuild, 'data', 'attachments.json')))
    ss = float(debris['meta']['ss'])
    assets = os.path.join(rebuild, 'assets')
    cache, hechos, avisos = {}, set(), []
    for key, unit in debris['units'].items():
        for part in unit['parts']:
            rel = part['file'].replace('res://assets/', '')
            if rel in hechos:
                continue
            carpeta = rel.split('/')[1]
            base = carpeta.split('__')[0]
            hel = [a for a in attach.get(key, {}).get('attach', []) if a['slot'] == 'helmet']
            if part['name'] == 'head' and hel:
                tris = obj_tris(os.path.join(assets, 'items', hel[0]['obj'] + '.obj'))
                tex = load_tex(os.path.join(assets, 'items', hel[0]['tex'] + '.webp'))
            else:
                if base not in cache:
                    cache[base] = gr2_tris(os.path.join(archon, glb_src[base]))
                tris = cache[base].get(part['name'])
                if not tris:
                    avisos.append('%s: malla %s no encontrada' % (rel, part['name']))
                    continue
                tp = os.path.join(assets, 'units', carpeta + '.webp')
                if not os.path.exists(tp):
                    tp = os.path.join(assets, 'units', base + '.webp')
                tex = load_tex(tp)
            img, (w, h) = raster(tris, tex, ss)
            if abs(w - part['w']) > 0.02 or abs(h - part['h']) > 0.02:
                avisos.append('%s: tamaño %.2fx%.2f, esperado %.2fx%.2f' % (rel, w, h, part['w'], part['h']))
            dest = os.path.join(assets, rel)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            Image.fromarray(img, 'RGBA').save(dest, 'WEBP', lossless=True, exact=True)
            hechos.add(rel)
    print('  %d trozos generados' % len(hechos))
    for a in avisos:
        print('  AVISO: ' + a)


if __name__ == '__main__':
    main(*sys.argv[1:4])
