"""Comprueba que el paquete .pck exportado para iOS lleva los archivos que el juego lee en bruto.

Godot solo empaqueta por defecto los recursos que reconoce. Los modelos de los objetos
(`assets/items/*.obj.txt`: cabezas, escudos y armas de los esqueletos, la escoba y la horca
de las aldeanas...) se leen con FileAccess y hay que incluirlos con el filtro del preset. Si
faltan, el juego no falla: simplemente dibuja a los personajes sin esas piezas.

Uso: python verificar_pck.py JUEGO.pck CARPETA_DEL_PROYECTO
"""
import struct
import sys
from pathlib import Path


def listar_pck(ruta: Path) -> set[str]:
    d = ruta.read_bytes()
    i = d.find(b"GDPC")
    if i < 0:
        raise SystemExit(f"{ruta} no es un paquete de Godot")
    ver, = struct.unpack_from("<I", d, i + 4)
    off = i + 20
    flags, _base = struct.unpack_from("<IQ", d, off)
    off += 12
    if ver >= 3:
        dir_off, = struct.unpack_from("<Q", d, off)
        off = dir_off + (0 if flags & 2 else i)
    else:
        off += 16 * 4
    n, = struct.unpack_from("<I", d, off)
    off += 4
    rutas = set()
    for _ in range(n):
        largo, = struct.unpack_from("<I", d, off)
        off += 4
        rutas.add(d[off:off + largo].rstrip(b"\0").decode("utf-8").removeprefix("res://"))
        off += largo + 8 + 8 + 16 + 4
    return rutas


def main() -> None:
    pck, proyecto = Path(sys.argv[1]), Path(sys.argv[2])
    dentro = listar_pck(pck)
    faltan = []
    for patron in ("assets/items/*.obj.txt", "data/*.json", "assets/video/*.ogv"):
        for f in sorted(proyecto.glob(patron)):
            rel = f.relative_to(proyecto).as_posix()
            if rel not in dentro:
                faltan.append(rel)
    if faltan:
        print("Faltan en el paquete:")
        for f in faltan:
            print("   ", f)
        raise SystemExit(1)
    objs = sum(1 for r in dentro if r.endswith(".obj.txt"))
    print(f"    Paquete correcto: {len(dentro)} archivos, {objs} modelos de objetos incluidos.")


if __name__ == "__main__":
    main()
