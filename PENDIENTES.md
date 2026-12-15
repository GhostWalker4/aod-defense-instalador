# Pendientes del port

## 1. Traducción al español (siguiente fase)

**Buena noticia: el juego original ya trae la traducción oficial al español.** El APK 1.1.1 incluye
`assets.archondb/lstrings-*.lstrings` en 10 idiomas (en, es, fr, de, it, pt, ja, ko, zh-Hans, zh-Hant).
El rebuild de Godot no los usa: tiene los textos en inglés escritos en el código.

- **Formato** (comprobado el 2026-12-14): protobuf. Campo 1 = código de idioma; campo 3 = una entrada
  por texto, con campo 1 = clave (el texto inglés o un identificador como
  `catapults_spell_description`) y campo 2 = el texto traducido como lista de códigos Unicode (varint).
  El de español tiene 300 entradas. Ejemplos: `BUY` → «COMPRAR», `Hero` → «- Héroe -»,
  `catapults_spell_description` → «Lanza municiones de catapulta frente a Ash: el daño se dispersa
  entre los enemigos».
- **Plan**:
  1. Herramienta que extraiga los `.lstrings` del APK a un CSV/JSON de Godot (`TranslationServer`),
     generado por el instalador desde la copia del usuario (no se publica el texto).
  2. Cambiar los textos fijos del rebuild (`menus.gd`, `hud.gd`, `pause_menu.gd`,
     `tutorial_controller.gd`, `data/*.json`) por `tr("clave")` con las mismas claves del original.
  3. Idioma del iPhone por defecto y selector en Opciones (como en Blood and Glory).
  4. Fuentes: comprobar que `DroidSerif-Bold.ttf` y la fuente del HUD tienen á é í ó ú ñ ¡ ¿.
  5. **Imágenes con texto en inglés «horneado»**: PLAY, OPTIONS, UPGRADES, PAUSED, UNPAUSE, QUIT,
     MUSIC/SOUND, BACK, continue, banners de victoria y derrota, etc. El APK solo trae estas texturas en
     inglés (550 texturas `.en.`, ninguna `.es.`), así que hay que rehacerlas: borrar el texto del arte
     y escribirlo encima con la fuente del juego. En Blood and Glory se hizo así con los cómics.
  6. Vídeo de introducción: está narrado en inglés → subtítulos en español (o doblaje, punto 2).

## 2. Voces en español con un modelo local (opcional, después de la traducción)

Es posible. Ya tienes instalado **Qwen3-TTS** (Apache 2.0) con su herramienta en
`Desktop\Eloi\herramientas\voz\qwen_gen.py` (y Chatterbox): clona una voz a partir de una muestra y
puede leer cualquier texto en español.

- **Qué hay que doblar**: 127 audios de voz, pero unos 70 son gritos, golpes y muertes (no llevan
  palabras y se dejan igual). Quedan ~55 frases: intros y finales de oleada (Ash, Arturo, el sabio,
  la bruja, soldados), frases de hechizos de Ash y las de victoria/derrota. Más la narración del vídeo
  de introducción.
- **Cómo**: para cada personaje, una muestra limpia de sus propias frases en inglés como referencia
  (clonación entre idiomas), traducción de cada frase adaptada a la duración original, generación por
  lotes, revisión a oído y normalización de volumen. Se guardan con el mismo nombre de archivo, así que
  el juego no cambia.
- **Limitaciones**: la clonación entre idiomas pierde parte del parecido y de la actuación (gritos,
  sarcasmo de Ash); habrá que generar varias tomas por frase y escoger. Como son voces de actores
  reales, el resultado es solo para uso personal y no se publica (el instalador lo generaría en el PC
  de cada uno, igual que el resto de assets).

## 3. Otros

- **Probar en el iPhone** los arreglos del 2026-12-14 (piezas de los esqueletos y las aldeanas,
  pantalla panorámica, 120 FPS con Metal, galope) y revisar los nuevos registros.
- Tirones largos del registro (2,3 s y 6,4 s): coinciden con toques en el borde superior de la
  pantalla (Centro de notificaciones/Control). El registro ahora apunta cuándo la app pierde el foco
  para confirmarlo.
