"""Tras hornear con Godot: pasa a WebP sin pérdida las tiras de
rebuild/assets/unit_frames que el juego usa (lista del manifiesto) y borra los
PNG intermedios. Además toma del horneado la entrada de data/unit_anims.json de
las unidades cuyo encuadre el autor ajustó a mano (vortex_book): sus tiras
nuevas tienen otro tamaño de fotograma.
Uso: finalizar_horneado.py <carpeta_rebuild> <manifiesto.json> <unit_anims_horneado.json>"""
import glob
import json
import os
import sys

from PIL import Image


REHECHAS = ['vortex_book']


def main(rebuild, manifest, baked_json):
    man = json.load(open(manifest, encoding='utf-8'))
    assets = os.path.join(rebuild, 'assets')
    faltan = []
    hechos = 0
    for rel in man['horneados']:
        if not rel.startswith('unit_frames/'):
            continue
        png = os.path.join(assets, rel[:-5] + '.png')
        if not os.path.exists(png):
            faltan.append(rel)
            continue
        Image.open(png).save(os.path.join(assets, rel), 'WEBP', lossless=True, exact=True)
        hechos += 1
    for p in glob.glob(os.path.join(assets, 'unit_frames', '**', '*.png'), recursive=True):
        os.remove(p)
    print('  %d tiras convertidas' % hechos)
    ua_path = os.path.join(rebuild, 'data', 'unit_anims.json')
    ua = json.load(open(ua_path, encoding='utf-8'))
    baked = json.load(open(baked_json, encoding='utf-8'))
    for k in REHECHAS:
        if k in baked:
            txt = json.dumps(baked[k]).replace('.png"', '.webp"')
            ua[k] = json.loads(txt)
    with open(ua_path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(ua, f, indent=1)
    if faltan:
        print('  FALTAN %d tiras:' % len(faltan))
        for f in faltan:
            print('    ' + f)
        sys.exit(1)


if __name__ == '__main__':
    main(*sys.argv[1:4])
