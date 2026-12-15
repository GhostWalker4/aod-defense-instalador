extends Node
## Idioma del juego (autoload «Idioma»), añadido por el port de iPhone.
##
## El juego original trae la traducción oficial de 300 textos a 10 idiomas. El instalador
## extrae del APK el inglés y el español a assets/idiomas/{en,es}.json (no se suben a GitHub).
##
## Cómo traducía el original las imágenes con texto (botón PLAY, cartel VICTORY, PAUSED...):
## en inglés usaba la imagen con el texto pintado; en cualquier otro idioma usaba una versión
## de la misma imagen EN BLANCO (*_locale) y escribía encima el texto traducido con su fuente,
## tamaño, color y posición (util.lua createButtonWithDefaultOrLocale). Aquí se hace igual:
## las imágenes en blanco se guardan junto a las normales con el sufijo _locale.
##
## Los textos fijos del rebuild que coinciden con el inglés oficial se traducen solos: se
## registra una traducción inglés -> idioma en el TranslationServer de Godot, y las etiquetas
## (Label, Button) traducen su texto al dibujarse. Los textos con números se piden con t().

signal cambiado

const AJUSTES := "user://idioma.cfg"
const CARPETA := "res://assets/idiomas/"
const DISPONIBLES := ["en", "es"]

const SERIF := "res://assets/fonts/DroidSerif-Bold.ttf"
const SANS := "res://assets/fonts/DroidSans-Bold.ttf"

## erratas de la traducción oficial al español
const CORRECCIONES := {
	"es": {
		"legal": "Legal",
		"chainsaw_cell_description": "Reemplaza al puño de hierro",
		"cs_lead": "Jefe de Atención a Clientes",
		"customer_service": "Atención a Clientes",
	},
}

## textos que el rebuild muestra y el original no tenía (o tenía con otra forma)
const EXTRA := {
	"es": {
		"Gold": "Oro",
		"MELEE": "CUERPO A CUERPO",
		"Skill": "Habilidad",
		"- Skill -": "- Habilidad -",
		"Troop": "Tropa",
		"Castle Upgrade": "Mejora del castillo",
		"Sound on": "Sonido activado",
		"Muted — press M for sound": "Silenciado: pulsa M para activar el sonido",
		"Already maxed": "Ya está al máximo",
		"Iron cap is MAXED": "El límite de hierro está al MÁXIMO",
		"%s unlocks at wave %d": "%s se desbloquea en la ola %d",
		"Need %d gold for %s": "Necesitas %d de oro para %s",
		"%s upgraded to level %d": "%s mejorado a nivel %d",
		"Need %d iron to raise the cap": "Necesitas %d de hierro para subir el límite",
		"Are you sure you want to continue?": "¿Seguro que quieres continuar?",
		"LANGUAGE": "IDIOMA",
		"English": "English",
		"Spanish": "Español",
	},
}

var codigo := "en"
var _ingles := {}
var _textos := {}
var _fuentes := {}
var _traduccion: Translation

func _ready() -> void:
	_ingles = _leer("en")
	var elegido := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--idioma="):
			elegido = a.trim_prefix("--idioma=")
	if elegido == "":
		var cfg := ConfigFile.new()
		if cfg.load(AJUSTES) == OK:
			elegido = str(cfg.get_value("idioma", "codigo", ""))
	if elegido == "":
		elegido = "es" if OS.get_locale_language() == "es" else "en"
	_aplicar(elegido)

func _leer(c: String) -> Dictionary:
	var ruta := CARPETA + c + ".json"
	if not FileAccess.file_exists(ruta):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	return d if d is Dictionary else {}

func _aplicar(c: String) -> void:
	if not c in DISPONIBLES or (c != "en" and not FileAccess.file_exists(CARPETA + c + ".json")):
		c = "en"
	codigo = c
	_textos = _ingles if c == "en" else _leer(c)
	if c != "en":
		_textos = _textos.duplicate()
		_textos.merge(CORRECCIONES.get(c, {}), true)
	if _traduccion != null:
		TranslationServer.remove_translation(_traduccion)
		_traduccion = null
	if c != "en":
		_traduccion = Translation.new()
		_traduccion.locale = c
		for clave: String in _ingles:
			var en: String = _ingles[clave]
			var tr_: String = _textos.get(clave, "")
			if en.strip_edges() != "" and tr_ != "" and tr_ != en and not en.contains("%"):
				_traduccion.add_message(en, tr_)
		var extra: Dictionary = EXTRA.get(c, {})
		for en: String in extra:
			_traduccion.add_message(en, extra[en])
		TranslationServer.add_translation(_traduccion)
	TranslationServer.set_locale(c)

func es_ingles() -> bool:
	return codigo == "en"

## Cambia el idioma, lo guarda y recarga la escena para que todo se reconstruya.
func cambiar(c: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("idioma", "codigo", c)
	cfg.save(AJUSTES)
	_aplicar(c)
	cambiado.emit()

## Texto oficial por clave; %1, %2... se sustituyen por args.
func t(clave: String, args: Array = []) -> String:
	var s: String = str(_textos.get(clave, _ingles.get(clave, clave)))
	for i in args.size():
		s = s.replace("%" + str(i + 1), str(args[i]))
	return s

## Traduce un texto inglés del rebuild (si no hay traducción, lo devuelve tal cual).
func de_ingles(texto: String) -> String:
	if codigo == "en":
		return texto
	return TranslationServer.translate(texto)

## Nombre, descripción o cita de una unidad, hechizo o arma: el original usa las claves
## <id>_title, <id>_description y <id>_flavor.
func ficha(id: String, campo: String, ingles: String) -> String:
	if codigo == "en":
		return ingles
	var clave := "%s_%s" % [id, campo]
	if _textos.has(clave):
		return str(_textos[clave])
	return de_ingles(ingles)

## Ruta de la imagen en blanco (*_locale) si el idioma no es inglés y existe.
func imagen(ruta: String) -> String:
	if codigo == "en":
		return ruta
	var loc := ruta.get_basename() + "_locale." + ruta.get_extension()
	return loc if ResourceLoader.exists(loc) else ruta

func fuente(estilo: String) -> Font:
	# Gothic*, Georgia Bold -> DroidSerif-Bold; Helvetica* -> DroidSans-Bold (styles.styles del APK)
	var ruta := SANS if estilo.begins_with("Helvetica") or estilo == "Debug Font" else SERIF
	if not _fuentes.has(ruta):
		_fuentes[ruta] = load(ruta) if ResourceLoader.exists(ruta) else ThemeDB.fallback_font
	return _fuentes[ruta]

## Escribe un texto encima de un nodo como el Text del original.
##   estilo, alto, color, ancho_max: el formato del Lua (alto y ancho en puntos de 480x320)
##   alin: "izq", "centro" o "der" (también decide el anclaje horizontal, como en util.lua)
##   dx, dy: desplazamiento en puntos (y hacia arriba, como en el original)
##   vert: "centro", "arriba" o "abajo"
## Si el texto no cabe en ancho_max se encoge (localization_scaling_limit del original).
func rotulo(nodo: Control, texto: String, estilo: String, alto: float, color: Color,
		ancho_max: float, alin := "centro", dx := 0.0, dy := 0.0, sombra := true,
		contorno := Color(0, 0, 0, 0), vert := "centro", escala := 2.0) -> Label:
	var l := Label.new()
	l.name = "Rotulo"
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = texto
	var f := fuente(estilo)
	var tam := alto * escala
	if ancho_max > 0.0:
		var ancho := 0.0
		for linea: String in texto.split("\n"):
			ancho = maxf(ancho, f.get_string_size(linea, HORIZONTAL_ALIGNMENT_LEFT, -1, int(tam)).x)
		var limite := ancho_max * escala
		if ancho > limite:
			tam = maxf(tam * limite / ancho, alto * escala * 0.1)
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", int(tam))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", int(-tam * 0.2))
	if sombra:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
		l.add_theme_constant_override("shadow_offset_x", int(escala * 1.5))
		l.add_theme_constant_override("shadow_offset_y", int(escala * 1.5))
		l.add_theme_constant_override("shadow_outline_size", int(escala * 2.0))
	if contorno.a > 0.0:
		l.add_theme_color_override("font_outline_color", contorno)
		l.add_theme_constant_override("outline_size", maxi(2, int(tam / 10.0)))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	var ox := dx * escala
	var oy := -dy * escala
	# si el texto es más ancho que el botón, la etiqueta crece hacia el lado de su anclaje
	# (a la izquierda si va alineada a la derecha), como el Text del original
	match alin:
		"izq":
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.offset_left = ox
			l.grow_horizontal = Control.GROW_DIRECTION_END
		"der":
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.offset_right = ox
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.offset_left = ox
			l.offset_right = ox
			l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	match vert:
		"arriba":
			l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		"abajo":
			l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_:
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.offset_top = oy
	l.offset_bottom = oy
	nodo.add_child(l)
	return l

## Botón o imagen con texto pintado: en otro idioma pone la versión en blanco y escribe
## encima el texto traducido. Devuelve el rótulo (o null en inglés).
func placa(nodo: Control, clave: String, estilo: String, alto: float, color: Color,
		ancho_max: float, alin := "centro", dx := 0.0, dy := 0.0, sombra := true,
		imagen_blanca := "", escala := 2.0, contorno := Color(0, 0, 0, 0)) -> Label:
	if codigo == "en":
		return null
	_cambiar_imagen(nodo, imagen_blanca)
	return rotulo(nodo, t(clave), estilo, alto, color, ancho_max, alin, dx, dy, sombra,
		contorno, "centro", escala)

## «Troop», «Hero», «Castle Upgrade»...: en el original las claves llevan guiones ("- Tropa -").
func tipo(ingles: String, con_guiones := false) -> String:
	if codigo == "en" or not _textos.has(ingles):
		return ("- %s -" % ingles) if con_guiones else ingles
	var s: String = _textos[ingles]
	return s if con_guiones else s.replace("-", "").strip_edges()

func _cambiar_imagen(nodo: Control, ruta_forzada: String) -> void:
	var actual: Texture2D = null
	if nodo is TextureButton:
		actual = nodo.texture_normal
	elif nodo is TextureRect:
		actual = nodo.texture
	if actual == null:
		return
	var ruta := ruta_forzada if ruta_forzada != "" else imagen(actual.resource_path)
	if ruta == actual.resource_path or not ResourceLoader.exists(ruta):
		return
	var nueva: Texture2D = load(ruta)
	if nodo is TextureButton:
		var b: TextureButton = nodo
		b.texture_normal = nueva
		if b.texture_pressed != null:
			b.texture_pressed = nueva
		if b.texture_hover != null:
			b.texture_hover = nueva
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
	else:
		var r: TextureRect = nodo
		r.texture = nueva
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
