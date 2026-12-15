# Army of Darkness Defense — port para iOS moderno (Godot 4.7)

**[English](README.md)** · **Español**

Port de fans de *Army of Darkness Defense* (Backflip Studios, 2011) para iPhone actuales. El juego original
ya no funciona en iOS moderno: su binario es ARMv7 de 32 bits. Este port parte del **fan rebuild en Godot**
de [Sparky125/aod-rebuild](https://github.com/Sparky125/aod-rebuild) (licencia MIT), que reimplementa el
juego en Godot 4.7, y le añade un instalador que saca todos los assets de tu propio APK, mejoras visuales,
120 Hz y un registro de diagnóstico para el teléfono.

> **Aviso importante**
> - Proyecto de fans, **sin fines de lucro y para uso personal**. No tiene relación con Backflip Studios
>   ni con MGM, dueños del juego y de la película.
> - **Este repositorio no incluye nada del juego**: ni texturas, ni modelos, ni sonidos, ni vídeo, ni
>   iconos. Solo código (el del rebuild, con mis cambios) y herramientas.
> - Necesitas **tu propia copia del juego**: el APK de Android, versión **1.1.1**. El instalador saca de
>   ahí todos los assets y los convierte al formato que usa el rebuild.

---

## Qué hace el instalador

1. Comprueba que tu APK es la versión 1.1.1 (por su huella SHA-256).
2. Copia el proyecto de Godot de este repositorio (`rebuild/`).
3. Reconstruye `rebuild/assets` desde el APK:
   - **Sonido**: los 178 OGG se copian tal cual (idénticos byte a byte al rebuild). Un efecto se pasa a WAV.
   - **Texturas**: 230 PNG del APK pasan a **WebP sin pérdida**. El rebuild original usa WebP con pérdida
     (calidad 0,85), así que aquí las texturas quedan algo mejor.
   - **Modelos 3D**: los 33 modelos Granny `.gr2` (comprimidos con Oodle1) se convierten a los 38 `.glb`
     que usa el juego, con los mismos huesos, mallas y animaciones.
   - **Vídeo de introducción**: `retina.mp4` del APK a Theora/Vorbis (`.ogv`) con ffmpeg.
   - **Fuentes, objetos `.obj` e iconos de la app**.
4. Genera las **piezas que saltan al morir** los esqueletos (`debris`, 132 imágenes).
5. Genera las **tiras de animación** de cada unidad (`unit_frames`, 400 imágenes) con el propio horneador
   del rebuild (`tools/render_units.gd`). Para esto se abre una ventana de Godot unos 2 minutos.
6. Ejecuta la **prueba automática** del rebuild: un bot juega la primera oleada y tiene que ganarla.

### ¿Viene en HD?

Sí. Las texturas «high» del APK tienen la **misma resolución que las de la versión HD para iPad**: lo
comprobé con 199 imágenes, y 192 son idénticas en tamaño. Los personajes son modelos 3D que se dibujan en
tiempo real a la resolución de la pantalla.

### ¿Por qué el APK y no el IPA?

El rebuild se hizo a partir de los assets de Android: los sonidos y objetos del APK coinciden byte a byte
con los del rebuild, y las texturas píxel a píxel. El IPA de iPad usa otra estructura y otros formatos
(WAV, PVR). Lo que llega a tu iPhone es el proyecto de Godot ya montado, exportado a iOS.

---

## Guía paso a paso (Windows)

### Qué necesitas

| | Para qué |
|---|---|
| **Un PC con Windows 10 u 11** | Reconstruir el proyecto. Unos 2 GB libres. |
| **Git para Windows** | Trae **Git Bash**, donde se ejecuta el instalador: <https://git-scm.com/download/win> |
| **Python 3.9 o superior** | Las conversiones. Al instalarlo, marca «Add python.exe to PATH». El instalador añade Pillow y NumPy si faltan. |
| **ffmpeg (compilación «full»)** | El vídeo. En PowerShell: `winget install Gyan.FFmpeg` |
| **Godot 4.7.2 estándar** (no .NET) | Importar, hornear animaciones y probar: <https://godotengine.org/download> |
| **El APK 1.1.1 del juego** | Tu copia. Aquí no se incluye. |

**Cómo saber si tu APK es el correcto:** su huella SHA-256 es
`4800eac5d52807a7c0d0b4f3e41489a1ce68de7baa0d50b8aa79c4207ebf6bf4`. En PowerShell:

```powershell
Get-FileHash "C:\Users\TU_USUARIO\Downloads\army-of-darkness-defense-1-1-1.apk"
```

### Ejecutar

1. Descarga este repositorio (botón **Code › Download ZIP**) y descomprímelo en una ruta corta, por ejemplo
   `C:\AoD`.
2. En esa carpeta, clic derecho › **Open Git Bash here**.
3. Pega este comando cambiando las rutas por las tuyas:

```bash
bash instalar.sh --apk "C:/Users/TU_USUARIO/Downloads/army-of-darkness-defense-1-1-1.apk" --godot "C:/Users/TU_USUARIO/Desktop/Godot_v4.7.2-stable_win64.exe"
```

Tarda unos 5 minutos. Al final debe aparecer:

```
==> Prueba automática: una oleada jugada por un bot
    [smoke] PASS: wave 1 cleared, killed=6/6, ...
```

El proyecto queda en `instalado/rebuild`. Opciones: `--destino CARPETA` para cambiar dónde se crea y
`--sin-prueba` para saltar la prueba automática.

### Mejoras visuales

Respecto al rebuild original:

- **Personajes 3D a la resolución de la pantalla.** El rebuild dibuja cada personaje en una imagen de
  2 píxeles por unidad y luego la amplía; en un iPhone eso deja bordes en escalera. En este port la imagen
  se dibuja a 1×, 2× o 3× según el tamaño de la pantalla (2× en un iPhone actual).
- **Antialiasing MSAA 4×** en esas imágenes y bordes de recorte suaves (*alpha to coverage*) en lugar de
  cortes de todo o nada.
- **Filtrado lineal con mipmaps** en vez de «vecino más cercano», que pixelaba las texturas al escalarlas.

No cambia la jugabilidad: la prueba automática pasa igual. Cuesta algo más de GPU: medido en un PC a la
resolución de un iPhone (2556×1179) y sin límite de FPS, la mediana baja de unos 1300 a unos 1180 FPS
(≈0,08 ms más por fotograma, un 10 %). El juego va a 60 FPS, así que en un iPhone reciente no debería
notarse; no está medido en un teléfono real.

### Fallos del rebuild corregidos

- **Esqueletos sin cabeza, escudo ni arma, y aldeanas sin escoba ni horca** en el iPhone. Esas piezas son
  modelos `.obj.txt` que el juego lee aparte, y el preset de exportación iOS del rebuild no los incluía
  (los de PC sí). Ahora se incluyen y `exportar_ios.sh` comprueba el paquete antes de terminar
  (`herramientas/verificar_pck.py`). El port original para iOS de Sparky125 tiene el mismo fallo.
- **Galope «doble» en el menú principal.** El original pone un galope en bucle mientras el caballo camina
  y lo para al detenerse; el rebuild relanzaba el clip de 4 s cada 1,4 s (y dos veces al arrancar), así
  que se oían 3 o 4 galopes solapados.
- **Botones que se quedaban oscurecidos tras tocarlos** (pausa, herrero, menú de pausa). En pantallas
  táctiles Godot deja el «ratón» encima del botón al levantar el dedo; ahora se aparta al soltar.
- **La batalla seguía al bajar el Centro de notificaciones o cambiar de app**, y al volver daba un salto
  de varios segundos. Como el original en iPhone, ahora se abre la pausa.
- **Recuadro alrededor de la luna.** La luna es una imagen opaca con fondo negro; el original borra la
  pantalla en negro puro y el rebuild pintaba el cielo gris muy oscuro, así que se veía el recuadro.
- **Aviso «Sound on / press M»** al empezar cada batalla: ya no sale en el móvil (no hay teclado).

### Español

El juego original trae su traducción oficial a 9 idiomas además del inglés (300 textos cada uno) y el
rebuild solo usaba el inglés. El instalador extrae ahora del APK el inglés y el español
(`assets/idiomas/`) y las imágenes **en blanco** de los botones y carteles con texto: en cualquier idioma
que no fuera el inglés, el original usaba esas versiones sin texto y escribía encima el texto traducido,
con su fuente, tamaño y color. El port hace lo mismo (`rebuild/scripts/idioma.gd`).

El idioma sigue al del sistema, como el original, y se puede cambiar en **Opciones** (botón debajo de
«Legal»). Las voces y el vídeo de introducción siguen en inglés. Nada de esto se sube al repositorio:
todo sale del APK de cada uno.

### Registro de diagnóstico

`rebuild/scripts/port_diagnostico.gd` es un módulo que trabaja de fondo y guarda en la carpeta
`Registros` de la app todo lo necesario para corregir fallos después. En el iPhone se ve en la app
**Archivos → En mi iPhone → AOD Defense → Registros**; desde ahí se comparte por AirDrop o correo. Nada se
envía por internet. Se guardan las 20 sesiones más recientes.

| Archivo | Qué contiene |
|---|---|
| `sesion_<fecha>.log` | Modelo de iPhone, iOS, GPU, pantalla y Hz; cada error y aviso con archivo, línea y pila de llamadas; tirones (fotogramas de más de 100 ms); toques y qué control los recibe; cambios de pantalla y oleada; app en segundo plano; avisos de memoria baja del sistema |
| `rendimiento_<fecha>.csv` | Una fila cada 5 s: FPS, peor fotograma, fotogramas por debajo de 30 FPS, memoria, memoria libre del sistema, memoria de vídeo y de texturas, draw calls, nodos y unidades en pantalla |
| `diagnostico_<...>.txt` y `.png` | Captura de pantalla y lista de todo lo que se está dibujando (texturas, posiciones, tamaños). Se generan al empezar cada oleada (hasta 6 por sesión), en los tres primeros errores y al tocar la pantalla con **cuatro dedos** |
| `godot.log` | El registro del propio Godot |

Tocar con **tres dedos** muestra u oculta un contador en pantalla (FPS, memoria, draw calls). En el PC,
F2 y F3 hacen lo mismo que tres y cuatro dedos.

La exportación activa además que la carpeta de la app se vea en Archivos, así que ahí también aparece la
partida guardada (`save.json`), que se puede copiar como respaldo.

### Pantalla completa en iPhone actuales

El juego se diseñó para la pantalla 3:2 del iPhone 4 y el rebuild la dejaba así, con bandas negras a los
lados. En este port (`rebuild/scripts/port_pantalla.gd`) el juego usa todo el ancho útil:

- **La batalla ve más campo** a los lados, hasta el borde de la **zona segura**. Lo que queda a la
  altura de la Dynamic Island (y su simétrico) son franjas negras reales: ahí no se dibuja nada. La
  cámara no se sale del mapa.
- **El HUD va a los bordes**: la vida de Ash, la pausa y las tropas a la izquierda; los hechizos a la
  derecha; la barra de la oleada, centrada.
- **Los menús** también usan todo el ancho, así la pantalla no cambia de tamaño al pasar del menú a
  la batalla. Su diseño de 3:2 va centrado y los lados se rellenan con el mismo fondo del menú,
  ampliado, difuminado y oscurecido.
- El juego gira con el teléfono: se puede jugar con el iPhone girado hacia cualquiera de los dos lados.

En una pantalla 3:2 todo queda exactamente como en el original.

### 120 Hz en iPhone (ProMotion)

El rebuild usa el renderizador «Compatibility», que en iOS dibuja con OpenGL ES, y Apple limita OpenGL
ES a 60 Hz en las pantallas ProMotion: el registro del iPhone 16 Pro marcaba 60 FPS clavados. En móviles
este port usa el renderizador **«Mobile» con Metal**, que sí llega a 120 Hz (Godot 4.7 ya pide 120 FPS y
añade `CADisableMinimumFrameDurationOnPhone`). En el PC sigue con «Compatibility». Comparé capturas de
los dos renderizadores en el PC con las mismas escenas: salen prácticamente iguales.

iOS baja a 60 con el modo de bajo consumo. La lógica del juego usa el tiempo entre fotogramas, así que a
120 FPS no va más rápido.

### Jugar en el PC

Abre Godot 4.7.2, pulsa **Importar**, elige `instalado/rebuild/project.godot` y pulsa **F5**.

### Pasarlo al iPhone

La exportación se hace en Windows; la Mac solo compila. No hace falta instalar Godot en la Mac.

1. **En Windows**, instala las plantillas de exportación de Godot 4.7.2 (en el editor: *Editor →
   Gestionar plantillas de exportación → Descargar e instalar*; basta con la de iOS) y ejecuta:

   ```bash
   bash exportar_ios.sh
   ```

   Deja la carpeta `Xcode/` (unos 420 MB) con `AoDDefense.xcodeproj`, el juego empaquetado y
   `crear_ipa.sh`. El identificador de la app pasa a ser `com.port.aoddefense` (`--bundle` para otro).
2. **Copia `Xcode/` a la Mac** (por ejemplo en una memoria USB).
3. **En la Mac**, con Xcode instalado, abre la Terminal en esa carpeta y ejecuta:

   ```bash
   bash crear_ipa.sh
   ```

   Compila sin firmar y deja `AoDDefense.ipa` (si falla, el detalle queda en `build.log`).
4. **Instala la IPA** en el iPhone con iLoader, SideStore o AltStore, que la firman con tu Apple ID.
   Conserva el identificador `com.port.aoddefense` o el iPhone la tratará como otra app y no verá la
   partida guardada.

---

## Qué tan fiel es la reconstrucción

Comparé cada archivo generado con el del rebuild original:

| Assets | Resultado |
|---|---|
| 178 OGG, 2 JPG, 13 OBJ (+13 `.obj.txt`) | **Idénticos byte a byte** (el instalador lo verifica con SHA-256). |
| 2 TTF | Idénticos salvo la fecha de modificación interna. |
| 230 texturas WebP | Mismos píxeles que el PNG original del APK (el rebuild los guardó con pérdida). |
| 38 modelos `.glb` | Mismos nodos, geometría, índices, pieles y matrices. Animaciones: rotación exacta y traslación con un error típico de 10⁻⁶; como máximo, 0,12 unidades en el último fotograma de algunos clips. |
| 400 tiras `unit_frames` | 399 prácticamente idénticas (diferencia media de 0,9 sobre 255). `vortex_book` sale con otro encuadre, porque el autor lo ajustó a mano; el instalador actualiza su entrada en `data/unit_anims.json`. |
| 132 piezas `debris` | Mismo tamaño y contenido. Son algo más suaves porque se dibujan con filtrado bilineal. En `horseback_skeleton` (Plane08/Plane16) el original repite la misma imagen; aquí cada pieza sale con su malla. |
| Vídeo de introducción | Recodificado del MP4 del APK (480×320, 30 fps): mismo contenido, no idéntico byte a byte. |
| Iconos (`icon.ico`, `icon_1024.png`) | Se componen con el logo del juego sobre fondo negro. Similares, no idénticos. |

Los `.aabb.json` (cajas envolventes) y los `.import` son datos del rebuild, no arte, y se conservan del
rebuild original.

## Cómo funciona por dentro

- `herramientas/oodle1.py`: descompresor Oodle1 para las secciones de los `.gr2`. Es un port a Python del
  de [opengr2](https://github.com/arves100/opengr2), derivado a su vez de
  [nwn2mdk](https://github.com/Arbos/nwn2mdk). **Licencia MPL-2.0.**
- `herramientas/gr2.py`: lector genérico de Granny 2 (v7, 32 bits). El formato se autodescribe con sus
  tipos.
- `herramientas/curves.py`: decodifica los 13 formatos de curva de animación de Granny y evalúa las
  B-splines (de Boor con nudos anclados). Comprobado contra el muestreo del runtime oficial de Granny que
  usó el autor (error p99 de 3·10⁻⁶).
- `herramientas/gr2_to_glb.py`: escribe el `.glb` con la estructura que espera
  `rebuild/scripts/granny_actor_3d.gd`.
- `herramientas/construir_assets.py`: aplica `datos/manifiesto_assets.json` (qué archivo del APK va a cada
  ruta y con qué conversión).
- `herramientas/hornear_debris.py`: rasteriza las piezas de los esqueletos.
- `herramientas/finalizar_horneado.py`: convierte las tiras horneadas por Godot a WebP.
- `rebuild/`: el proyecto de Godot del rebuild (commit `ea762ba` de Sparky125/aod-rebuild) sin sus assets
  y con mis cambios: `scripts/granny_actor_3d.gd` (resolución de los personajes, MSAA y bordes), el
  filtrado de texturas en `main.gd`, `menus.gd` y `unit.gd`, `scripts/port_diagnostico.gd` con sus
  ajustes en `project.godot`, `scripts/port_pantalla.gd` (pantalla panorámica, con ajustes en `main.gd`,
  `hud.gd`, `menus.gd`, `pause_menu.gd` y `tutorial_controller.gd`), el galope de `menus.gd`, el
  renderizador Metal en móviles y el filtro de exportación iOS de `export_presets.cfg`.

## Créditos

- **[Sparky125](https://github.com/Sparky125/aod-rebuild)** y los contribuidores del fan rebuild: la
  reimplementación del juego en Godot, que es la base de este port.
- **Backflip Studios**: el juego original. **MGM**: *Army of Darkness*.
- [opengr2](https://github.com/arves100/opengr2) y [nwn2mdk](https://github.com/Arbos/nwn2mdk): el
  descompresor Oodle1 en el que se basa `herramientas/oodle1.py`.

## Licencias

- Instalador y herramientas: MIT (`LICENSE`), salvo `herramientas/oodle1.py`, que es MPL-2.0.
- `rebuild/`: MIT, © The Army of Darkness Defense: Fan Rebuild Contributors
  (`rebuild/LICENSE-rebuild.txt`). Mis cambios sobre él se publican con la misma licencia.
- El juego, su arte, su audio y su vídeo pertenecen a sus dueños; por eso no están aquí.
