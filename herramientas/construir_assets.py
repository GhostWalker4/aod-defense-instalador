"""Reconstruye rebuild/assets (y los iconos) a partir del APK extraído.

Uso: python construir_assets.py <carpeta_apk_extraido> <carpeta_rebuild> <manifiesto.json>

Lee datos/manifiesto_assets.json, que dice de qué archivo del APK sale cada
asset y qué conversión necesita. Los assets horneados (unit_frames, debris)
se generan después con Godot (ver instalar.sh).
"""
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gr2_to_glb  # noqa: E402
import lstrings  # noqa: E402


def sha256(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def main(apk_dir, rebuild, manifest_path):
    man = json.load(open(manifest_path, encoding='utf-8'))
    archon = os.path.join(apk_dir, 'assets', 'assets.archondb')
    assets = os.path.join(rebuild, 'assets')
    errores = []
    total = len(man['archivos'])
    for n, e in enumerate(man['archivos'], 1):
        dest = os.path.normpath(os.path.join(assets, e['dest']))
        src = os.path.join(apk_dir, e['src']) if '/' in e['src'] else os.path.join(archon, e['src'])
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        op = e['op']
        try:
            if op == 'copiar':
                shutil.copyfile(src, dest)
            elif op == 'crlf_a_lf':
                open(dest, 'wb').write(open(src, 'rb').read().replace(b'\r\n', b'\n'))
            elif op == 'png_a_webp':
                im = Image.open(src)
                im = im.convert('RGBA') if im.mode not in ('RGB', 'RGBA') else im
                if e.get('voltear_v'):
                    im = im.transpose(Image.FLIP_TOP_BOTTOM)
                im.save(dest, 'WEBP', lossless=True, quality=100, method=4, exact=True)
            elif op == 'gr2_a_glb':
                gr2_to_glb.convert(src, dest, flip_v=not e.get('sin_invertir_v', False))
            elif op == 'ogg_a_wav':
                subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-c:a', 'pcm_s16le', dest], check=True)
            elif op == 'mp4_a_ogv':
                subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-c:v', 'libtheora', '-q:v', '8',
                                '-c:a', 'libvorbis', '-q:a', '5', dest], check=True)
            elif op == 'lstrings_a_json':
                # textos oficiales del juego en un idioma: {clave: texto}
                _idioma, textos = lstrings.leer(src)
                with open(dest, 'w', encoding='utf-8', newline='\n') as f:
                    json.dump(textos, f, ensure_ascii=False, indent=1, sort_keys=True)
            elif op in ('icono_png', 'icono_ico'):
                logo = Image.open(src).convert('RGBA')
                lado = 1024
                lienzo = Image.new('RGBA', (lado, lado), (0, 0, 0, 255))
                esc = (lado * 0.94) / logo.width
                logo = logo.resize((round(logo.width * esc), round(logo.height * esc)), Image.LANCZOS)
                lienzo.alpha_composite(logo, ((lado - logo.width) // 2, (lado - logo.height) // 2))
                if op == 'icono_png':
                    lienzo.convert('RGB').save(dest, 'PNG')
                else:
                    lienzo.save(dest, 'ICO', sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
            else:
                raise ValueError('operación desconocida ' + op)
            if 'sha256' in e and sha256(dest) != e['sha256']:
                errores.append('%s: la huella no coincide con la esperada' % e['dest'])
        except Exception as ex:  # noqa: BLE001
            errores.append('%s: %s' % (e['dest'], ex))
        if n % 50 == 0 or n == total:
            print('  %d/%d archivos' % (n, total), flush=True)
    if errores:
        print('ERRORES:')
        for x in errores:
            print('  ' + x)
        sys.exit(1)


if __name__ == '__main__':
    main(*sys.argv[1:4])
