# Pendientes del port

## 1. Español (hecho el 2026-12-14, falta probar en el iPhone)

El original trae la traducción oficial a 9 idiomas (300 textos cada uno: `assets.archondb/lstrings-*`,
protobuf, ver `herramientas/lstrings.py`). Para los botones y carteles con texto, en cualquier idioma
que no fuera el inglés usaba versiones **en blanco** de las imágenes (`*_locale`, 20 en el APK) y
escribía el texto encima (`util.lua createButtonWithDefaultOrLocale`). Los demás idiomas hacen lo mismo
que el español: no hay imágenes traducidas en el APK porque no hacían falta.

Hecho: el instalador extrae `assets/idiomas/{en,es}.json` y las imágenes en blanco; `idioma.gd` traduce
los textos, pone las imágenes en blanco con el texto encima con el formato del Lua original, sigue el
idioma del sistema y tiene un botón en Opciones. Erratas oficiales corregidas («Legale», «hiero»).

Queda:
- El vídeo de introducción está narrado en inglés (se podrían añadir subtítulos).
- Añadir más idiomas sería casi gratis (francés, alemán, italiano, portugués); japonés, coreano y chino
  necesitan la fuente ARIALUNI del APK (23 MB).

## 2. Voces en español (opcional, sin empezar)

Técnicamente es posible con **Qwen3-TTS** (ya instalado en `Desktop\Eloi\herramientas\voz`): ~55 frases
(el resto de los 127 audios son gritos y golpes) más la narración del vídeo.

Recomendación para un proyecto que va a GitHub: **no clonar las voces de los actores** (Ash es la voz
de Bruce Campbell). Una imitación de la voz de una persona real no se debe publicar ni repartir, y
tampoco conviene que el repositorio traiga una herramienta para generarla. Opción razonable si se hace:
- Voces en español **genéricas** (no imitan a nadie), generadas en el PC de cada usuario por el
  instalador, como el resto de assets; nada de audio en el repositorio.
- Un ajuste «Voces: inglés / español» en Opciones, visible solo con el juego en español, como propuso
  el usuario. Por defecto, inglés (las originales).
- Calidad: generar varias tomas por frase y elegir a oído; las frases cortas de Ash («Groovy»,
  «Hail to the king, baby») pierden mucho fuera de la voz original.

## 3. Otros

- **Probar en el iPhone** los arreglos del 2026-12-14 (piezas de los esqueletos y las aldeanas,
  pantalla panorámica, 120 FPS con Metal, galope, botones táctiles, pausa al perder el foco, español)
  y revisar los nuevos registros.
- Tirones largos del registro (2,3 s y 6,4 s): coinciden con toques en el borde superior de la
  pantalla (Centro de notificaciones/Control). El registro ahora apunta cuándo la app pierde el foco
  para confirmarlo.
