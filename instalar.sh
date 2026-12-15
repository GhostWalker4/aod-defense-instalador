#!/usr/bin/env bash
# instalar.sh — reconstruye el proyecto Godot del fan rebuild de Army of
# Darkness Defense con los assets sacados de TU copia del juego (APK 1.1.1).
#
# Uso (Git Bash en Windows):
#   bash instalar.sh --apk "C:/ruta/army-of-darkness-defense-1-1-1.apk" \
#        [--godot "C:/ruta/Godot_v4.7.2-stable_win64.exe"] [--destino carpeta] \
#        [--sin-prueba] [--sin-mejoras] [--sin-diagnostico]
#
# Pasos: comprueba el APK, descarga el código del rebuild SIN sus assets,
# convierte texturas, sonidos, vídeo y modelos 3D (Granny .gr2 -> .glb),
# genera las piezas de los esqueletos y las tiras de animación, y ejecuta
# la prueba automática del juego. Por defecto aplica también el parche de
# mejoras visuales (parches/mejoras_visuales.patch): antialiasing y personajes
# 3D a la resolución de la pantalla. --sin-mejoras deja el código original.
# También añade el registro de diagnóstico (parches/diagnostico.patch): errores,
# rendimiento y volcados en user://Registros. --sin-diagnostico lo omite.
set -euo pipefail

APK_SHA256="4800eac5d52807a7c0d0b4f3e41489a1ce68de7baa0d50b8aa79c4207ebf6bf4"
REPO_URL="https://github.com/Sparky125/aod-rebuild.git"
REPO_COMMIT="ea762ba46f684356e9870844dc7ba25a06571a0e"

# rutas en formato C:/... para que Python y Godot (programas de Windows) las entiendan
ruta() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
AQUI="$(ruta "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
HERR="$AQUI/herramientas"
MANIFIESTO="$AQUI/datos/manifiesto_assets.json"

APK=""
GODOT="${USERPROFILE:-$HOME}/Desktop/Godot_v4.7.2-stable_win64.exe"
DESTINO="$AQUI/aod-rebuild"
PRUEBA=1
MEJORAS=1
DIAGNOSTICO=1

paso() { printf '\n==> %s\n' "$*"; }
falla() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --apk) APK="$2"; shift 2 ;;
    --godot) GODOT="$2"; shift 2 ;;
    --destino) DESTINO="$2"; shift 2 ;;
    --sin-prueba) PRUEBA=0; shift ;;
    --sin-mejoras) MEJORAS=0; shift ;;
    --sin-diagnostico) DIAGNOSTICO=0; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) falla "opción desconocida: $1 (usa --help)" ;;
  esac
done

[ -n "$APK" ] || falla "falta --apk con la ruta de tu APK 1.1.1"
APK="$(ruta "$APK")"; GODOT="$(ruta "$GODOT")"; mkdir -p "$DESTINO"; DESTINO="$(ruta "$(cd "$DESTINO" && pwd)")"
[ -f "$APK" ] || falla "no encuentro el APK: $APK"
[ -f "$GODOT" ] || falla "no encuentro Godot 4.7.2 en: $GODOT (indícalo con --godot)"

# ---------------------------------------------------------------- requisitos
paso "Comprobando programas necesarios"
PY=""
for c in python python3 py; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(sys.version_info < (3, 9))' 2>/dev/null; then
    PY="$c"; break
  fi
done
[ -n "$PY" ] || falla "no encuentro Python 3.9 o superior"
command -v git >/dev/null || falla "no encuentro git"
command -v ffmpeg >/dev/null || falla "no encuentro ffmpeg (instálalo con: winget install Gyan.FFmpeg)"
ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libtheora || falla "tu ffmpeg no trae libtheora (usa la compilación 'full' de gyan.dev)"
if ! "$PY" -c 'import PIL, numpy; from PIL import features; assert features.check("webp")' 2>/dev/null; then
  echo "    Instalando Pillow y NumPy para Python..."
  "$PY" -m pip install --user --quiet pillow numpy || falla "no pude instalar Pillow y NumPy"
fi
echo "    Python: $("$PY" --version 2>&1) | git y ffmpeg: OK | Godot: $GODOT"

# ---------------------------------------------------------------- APK
paso "Verificando la huella del APK"
HUELLA="$(sha256sum "$APK" | cut -d' ' -f1)"
if [ "$HUELLA" != "$APK_SHA256" ]; then
  falla "el APK no es la versión 1.1.1 esperada.
       Huella esperada: $APK_SHA256
       Huella del tuyo: $HUELLA"
fi
echo "    Correcto: Army of Darkness Defense 1.1.1 para Android."

TRABAJO="$DESTINO/.instalador"
APKDIR="$TRABAJO/apk"
paso "Extrayendo el APK"
rm -rf "$APKDIR"; mkdir -p "$APKDIR"
"$PY" -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$APK" "$APKDIR"

# ---------------------------------------------------------------- código
paso "Descargando el código del rebuild (sin assets)"
REB="$DESTINO/aod-rebuild"
if [ ! -d "$REB/.git" ]; then
  git clone --quiet --filter=blob:none --no-checkout "$REPO_URL" "$REB"
fi
# sparse-checkout: todo menos los binarios con arte, audio o vídeo del juego
git -C "$REB" sparse-checkout set --no-cone --stdin <<'EOF'
/*
!/rebuild/assets/**/*.webp
!/rebuild/assets/**/*.png
!/rebuild/assets/**/*.jpg
!/rebuild/assets/**/*.ogg
!/rebuild/assets/**/*.wav
!/rebuild/assets/**/*.ogv
!/rebuild/assets/**/*.glb
!/rebuild/assets/**/*.obj
!/rebuild/assets/**/*.obj.txt
!/rebuild/assets/**/*.ttf
!/rebuild/export/ios/icon_1024.png
!/rebuild/icon.ico
EOF
git -C "$REB" -c advice.detachedHead=false checkout --quiet "$REPO_COMMIT"
PROY="$REB/rebuild"

# ---------------------------------------------------------------- assets
paso "Convirtiendo texturas, sonidos, vídeo y modelos 3D"
"$PY" -I "$HERR/construir_assets.py" "$APKDIR" "$PROY" "$MANIFIESTO"

paso "Generando las piezas de los esqueletos (debris)"
"$PY" -I "$HERR/hornear_debris.py" "$PROY" "$APKDIR/assets/assets.archondb" "$MANIFIESTO"

paso "Importando el proyecto en Godot (puede tardar unos minutos)"
"$GODOT" --headless --path "$PROY" --import >"$TRABAJO/importar1.log" 2>&1 || true

paso "Generando las tiras de animación (se abrirá una ventana de Godot ~2 min)"
sed -e 's|units/%s\.png|units/%s.webp|g' -e 's|items/%s\.png|items/%s.webp|g' \
  "$PROY/tools/render_units.gd" >"$PROY/tools/_hornear_unidades.gd"
"$GODOT" --path "$PROY" --script tools/_hornear_unidades.gd >"$TRABAJO/hornear.log" 2>&1 || true
grep -q '^done -> ' "$TRABAJO/hornear.log" || falla "el horneado de animaciones no terminó (mira $TRABAJO/hornear.log)"
cp "$PROY/data/unit_anims.json" "$TRABAJO/unit_anims_horneado.json"
git -C "$REB" checkout --quiet -- rebuild/data/unit_anims.json
rm -f "$PROY/tools/_hornear_unidades.gd"
"$PY" -I "$HERR/finalizar_horneado.py" "$PROY" "$MANIFIESTO" "$TRABAJO/unit_anims_horneado.json"

if [ "$MEJORAS" = 1 ]; then
  paso "Aplicando las mejoras visuales (antialiasing y alta resolución)"
  git -C "$REB" apply --check "$AQUI/parches/mejoras_visuales.patch" \
    || falla "el parche de mejoras no encaja con el código descargado"
  git -C "$REB" apply "$AQUI/parches/mejoras_visuales.patch"
fi

if [ "$DIAGNOSTICO" = 1 ]; then
  paso "Añadiendo el registro de diagnóstico (errores y rendimiento)"
  git -C "$REB" apply --check "$AQUI/parches/diagnostico.patch" \
    || falla "el parche de diagnóstico no encaja con el código descargado"
  git -C "$REB" apply "$AQUI/parches/diagnostico.patch"
fi

paso "Reimportando el proyecto"
"$GODOT" --headless --path "$PROY" --import >"$TRABAJO/importar2.log" 2>&1 || true

# ---------------------------------------------------------------- prueba
if [ "$PRUEBA" = 1 ]; then
  paso "Prueba automática: una oleada jugada por un bot"
  "$GODOT" --headless --path "$PROY" -- --smoke-test >"$TRABAJO/prueba.log" 2>&1 || true
  RES="$(grep -a '^\[smoke\] \(PASS\|FAIL\)' "$TRABAJO/prueba.log" | tail -1 || true)"
  echo "    ${RES:-sin resultado (mira $TRABAJO/prueba.log)}"
  case "$RES" in *PASS*) ;; *) falla "la prueba automática no pasó" ;; esac
fi

paso "Listo"
cat <<EOF
    El proyecto está en: $PROY
    Ábrelo con Godot 4.7.2 (Importar -> $PROY/project.godot) y pulsa F5 para jugar
    en el PC, o expórtalo a iOS como se explica en el README.
EOF
