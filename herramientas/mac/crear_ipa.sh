#!/bin/bash
# AoD Defense (fan rebuild en Godot): compila en la Mac el proyecto de Xcode que exporta
# Godot y crea una IPA SIN FIRMAR, lista para que la firme e instale iLoader (o SideStore).
#
# Uso (en la Terminal de la Mac, dentro de la carpeta que contiene el .xcodeproj):
#   bash crear_ipa.sh
# Resultado: AoDDefense.ipa en esa misma carpeta.
#
# Importante para no perder la partida: la herramienta que firma debe conservar el
# identificador com.port.aoddefense. Si lo cambia, el iPhone lo trata como otra app.
set -euo pipefail

cd "$(dirname "$0")"
PROY=$(find . -maxdepth 1 -name "*.xcodeproj" | head -1)
if [ -z "$PROY" ]; then
	echo "No encuentro ningún .xcodeproj. Pon este script en la carpeta del proyecto de Xcode." >&2
	exit 1
fi
ESQUEMA=$(basename "$PROY" .xcodeproj)

rm -rf build Payload AoDDefense.ipa
echo "Compilando $ESQUEMA (la primera vez tarda unos minutos)..."
xcodebuild \
	-project "$PROY" \
	-scheme "$ESQUEMA" \
	-configuration Release \
	-sdk iphoneos \
	-destination 'generic/platform=iOS' \
	-derivedDataPath build \
	CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
	build | tee build.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true

APP=$(find build/Build/Products/Release-iphoneos -maxdepth 1 -name "*.app" | head -1)
if [ -z "$APP" ]; then
	echo "La compilación falló. Pásale build.log a Claude." >&2
	exit 1
fi

mkdir Payload
cp -R "$APP" Payload/
zip -qry AoDDefense.ipa Payload
rm -rf Payload
echo "Listo: $(pwd)/AoDDefense.ipa ($(du -h AoDDefense.ipa | cut -f1))"
echo "Identificador: $(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
echo "Versión: $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Info.plist") ($(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Info.plist"))"
