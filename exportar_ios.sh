#!/usr/bin/env bash
# exportar_ios.sh — exporta desde Windows el proyecto de Xcode del rebuild ya instalado,
# listo para copiarlo a una Mac y crear la IPA con crear_ipa.sh.
#
# Uso (Git Bash en Windows, después de instalar.sh):
#   bash exportar_ios.sh [--godot "C:/ruta/Godot_v4.7.2-stable_win64.exe"] \
#        [--proyecto instalado/rebuild] [--salida Xcode] \
#        [--bundle com.port.aoddefense]
#
# Requiere las plantillas de exportación de Godot 4.7.2 instaladas (Editor > Gestionar
# plantillas de exportación). Resultado: la carpeta Xcode/ con AoDDefense.xcodeproj y
# crear_ipa.sh dentro.
set -euo pipefail

ruta() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
AQUI="$(ruta "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
GODOT="${USERPROFILE:-$HOME}/Desktop/Godot_v4.7.2-stable_win64.exe"
PROY="$AQUI/instalado/rebuild"
SALIDA="$AQUI/Xcode"
BUNDLE="com.port.aoddefense"
# carpeta del port: RepoPublico/ (este repositorio) junto a Proyecto/ y Xcode/
if [ ! -f "$PROY/project.godot" ] && [ -f "$AQUI/../Proyecto/rebuild/project.godot" ]; then
  PROY="$(ruta "$(cd "$AQUI/../Proyecto/rebuild" && pwd)")"
  SALIDA="$(ruta "$(cd "$AQUI/.." && pwd)")/Xcode"
fi

falla() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --godot) GODOT="$2"; shift 2 ;;
    --proyecto) PROY="$2"; shift 2 ;;
    --salida) SALIDA="$2"; shift 2 ;;
    --bundle) BUNDLE="$2"; shift 2 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) falla "opción desconocida: $1 (usa --help)" ;;
  esac
done
GODOT="$(ruta "$GODOT")"; PROY="$(ruta "$PROY")"
[ -f "$GODOT" ] || falla "no encuentro Godot 4.7.2 en: $GODOT (indícalo con --godot)"
[ -f "$PROY/project.godot" ] || falla "no encuentro el proyecto en $PROY (ejecuta antes instalar.sh o usa --proyecto)"
PLANT="${APPDATA:-}/Godot/export_templates/4.7.2.stable/ios.zip"
[ -f "$PLANT" ] || falla "faltan las plantillas de exportación de Godot 4.7.2 (no encuentro $PLANT)"

# identificador propio: el del preset original es el del autor del rebuild
sed -i "s|^application/bundle_identifier=.*|application/bundle_identifier=\"$BUNDLE\"|" "$PROY/export_presets.cfg"

# el preset iOS del rebuild no incluía los .obj.txt (cabezas, escudos y armas de los
# esqueletos, la escoba y la horca de las aldeanas...): sin ellos salen sin esas piezas
awk 'BEGIN{ios=0} /^\[preset\.[0-9]+\]$/{ios=0} /^platform="iOS"$/{ios=1}
     ios && /^include_filter=/{$0="include_filter=\"*.json,*.obj.txt\""}
     ios && /^exclude_filter=/{$0="exclude_filter=\"tools/*\""} {print}' \
  "$PROY/export_presets.cfg" >"$PROY/export_presets.cfg.tmp" && mv "$PROY/export_presets.cfg.tmp" "$PROY/export_presets.cfg"

# carpeta de la app visible en Archivos (ahí quedan los registros de diagnóstico y la partida)
for clave in user_data/accessible_from_files_app user_data/accessible_from_itunes_sharing; do
  if grep -q "^$clave=" "$PROY/export_presets.cfg"; then
    sed -i "s|^$clave=.*|$clave=true|" "$PROY/export_presets.cfg"
  else
    sed -i "/^application\/bundle_identifier=/a $clave=true" "$PROY/export_presets.cfg"
  fi
done

rm -rf "$SALIDA"; mkdir -p "$SALIDA"; SALIDA="$(ruta "$(cd "$SALIDA" && pwd)")"
echo "==> Exportando el proyecto de Xcode (tarda un par de minutos)"
"$GODOT" --headless --path "$PROY" --export-release "iOS" "$SALIDA/AoDDefense.ipa" >"$SALIDA/../exportar_ios.log" 2>&1 || true
[ -d "$SALIDA/AoDDefense.xcodeproj" ] || falla "la exportación falló (mira exportar_ios.log)"
echo "==> Comprobando el contenido del paquete"
PY=python; command -v python >/dev/null 2>&1 || PY=python3
"$PY" -I "$AQUI/herramientas/verificar_pck.py" "$SALIDA/AoDDefense.pck" "$PROY" || falla "al paquete le faltan archivos del juego"
cp "$AQUI/herramientas/mac/crear_ipa.sh" "$SALIDA/"
echo "==> Listo: $SALIDA ($(du -sh "$SALIDA" | cut -f1))"
echo "    Cópiala a la Mac y ejecuta dentro: bash crear_ipa.sh"
