extends Node
## Pantalla panorámica del port (autoload «PortPantalla»).
##
## El rebuild está diseñado a 960x640 (3:2, el iPhone 4 del original). En un iPhone
## actual (19,5:9) sobra ancho. Este módulo usa franjas negras NATIVAS de Godot
## (`content_scale_aspect = KEEP`): lo que queda fuera del área de juego no se dibuja.
## El área de juego es siempre todo el ancho de la zona segura (no cambia entre menús y
## batalla); las franjas negras quedan donde está la Dynamic Island (y su simétrico).
## - Batalla: la cámara ve más campo (main.gd usa `extra_camara()`) y el HUD pega sus
##   grupos a los bordes (`anclar_hijos()`).
## - Menús: su diseño de 960x640 va centrado; si tienen fondo a pantalla completa, los
##   lados se rellenan con ese mismo fondo ampliado, difuminado y oscurecido.
##
## En una pantalla 3:2 todo queda como antes.

signal cambio  # el tamaño del lienzo o la zona segura cambiaron

const DISENO := Vector2(960.0, 640.0)

var _ancho := 960.0
var _seguro_izq := 0.0
var _seguro_der := 0.0
var _marcos: Array[Control] = []
var _difuminadas := {}  # Texture2D del fondo -> versión difuminada (se calcula una vez)
const OSCURECER := 0.55  # brillo del relleno de los lados (1 = igual que el fondo)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100  # después de que los menús y el HUD coloquen sus cosas
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	get_window().size_changed.connect(_recalcular)
	_recalcular()

func _recalcular() -> void:
	var antes := Vector3(_ancho, _seguro_izq, _seguro_der)
	var ventana := Vector2(DisplayServer.window_get_size())
	if ventana.x <= 0.0 or ventana.y <= 0.0:
		return
	var f := ventana.y / DISENO.y  # píxeles de pantalla por unidad del diseño
	# zona segura del sistema (Dynamic Island / notch) en píxeles de pantalla; las franjas
	# son simétricas porque Godot centra el área de juego, así que se toma el lado mayor
	var lado := 0.0
	if OS.has_feature("mobile"):
		var segura := DisplayServer.get_display_safe_area()
		lado = maxf(float(segura.position.x), ventana.x - float(segura.end.x))
	# prueba en el PC: --zona-segura=N simula N unidades por lado
	var dbg := get_node_or_null("/root/Dbg")
	if dbg != null and dbg.args.has("zona-segura"):
		lado = float(str(dbg.args["zona-segura"])) * f
	var ancho_batalla := floorf((ventana.x - 2.0 * maxf(lado, 0.0)) / f)
	_ancho = maxf(ancho_batalla, DISENO.x)
	# las franjas ya dejan fuera la Dynamic Island: nada más que apartar
	_seguro_izq = 0.0
	_seguro_der = 0.0
	var tam := Vector2i(int(_ancho), int(DISENO.y))
	if get_window().content_scale_size != tam:
		get_window().content_scale_size = tam
	if antes != Vector3(_ancho, _seguro_izq, _seguro_der):
		cambio.emit()

# ------------------------------------------------------------------ medidas

## En pantallas táctiles Godot convierte el toque en un clic y deja el «ratón» encima del
## botón al levantar el dedo (iOS no manda salida del ratón). Los botones que se oscurecen
## con el ratón encima (pausa, herrero, menú de pausa) se quedaban oscuros tras tocarlos.
## Al soltar el dedo se aparta el ratón emulado fuera de la pantalla.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed \
			and DisplayServer.is_touchscreen_available():
		_apartar_raton.call_deferred()

func _apartar_raton() -> void:
	var m := InputEventMouseMotion.new()
	m.position = Vector2(-10000.0, -10000.0)
	m.global_position = m.position
	Input.parse_input_event(m)

func ancho() -> float:
	## ancho del lienzo en unidades de diseño (960 en 3:2, ~1390 en un iPhone actual)
	return _ancho

func margen() -> float:
	## espacio a cada lado del diseño de 960 cuando se centra
	return (_ancho - DISENO.x) * 0.5

func seguro_izq() -> float:
	return _seguro_izq

func seguro_der() -> float:
	return _seguro_der

func extra_camara(zoom: float) -> float:
	## unidades de mundo de más que ve la cámara a cada lado respecto a 3:2
	return margen() / maxf(zoom, 0.001)

func desplazamiento(ancla: String) -> float:
	match ancla:
		"izq":
			return _seguro_izq
		"der":
			return 2.0 * margen() - _seguro_der
		"centro":
			return margen()
	return 0.0

# ------------------------------------------------------------------ HUD

func anclar_hijos(padre: Node) -> void:
	## Desplaza cada Control hijo según su meta "pp_ancla" (izq/centro/der/fijo). Si no
	## tiene, se clasifica por la posición en el diseño. El código del juego sigue
	## escribiendo coordenadas de 960x640: si cambia la posición, se toma como nueva base.
	for n in padre.get_children():
		var c := n as Control
		if c == null:
			continue
		var ancla: String = c.get_meta("pp_ancla", "")
		if ancla == "":
			var centro_x := c.position.x + c.size.x * c.scale.x * 0.5
			ancla = "izq" if centro_x < 320.0 else ("der" if centro_x > 640.0 else "centro")
			c.set_meta("pp_ancla", ancla)
		if ancla == "fijo":
			continue
		if not c.has_meta("pp_ultimo") or c.position != c.get_meta("pp_ultimo"):
			c.set_meta("pp_base", c.position)
		var p: Vector2 = c.get_meta("pp_base") + Vector2(desplazamiento(ancla), 0.0)
		if c.position != p:
			c.position = p
		c.set_meta("pp_ultimo", c.position)

func posicion_diseno(c: Control) -> Vector2:
	## la posición en coordenadas de 960x640 de un hijo anclado
	return c.get_meta("pp_base", c.position)

# ------------------------------------------------------------------ menús

func registrar_marco(marco: Control) -> void:
	## convierte una raíz a pantalla completa en un marco centrado de 960x640
	marco.set_anchors_preset(Control.PRESET_TOP_LEFT)
	marco.size = DISENO
	marco.position = Vector2(margen(), 0.0)
	if not _marcos.has(marco):
		_marcos.append(marco)
		marco.tree_exiting.connect(func() -> void:
			_marcos.erase(marco)
			var r: Variant = marco.get_meta("pp_relleno") if marco.has_meta("pp_relleno") else null
			if is_instance_valid(r):
				(r as Node).queue_free()
			marco.remove_meta("pp_relleno"))

func _process(_dt: float) -> void:
	var m := margen()
	for marco in _marcos:
		if not is_instance_valid(marco):
			continue
		marco.position.x = m + float(marco.get_meta("pp_desliz", 0.0))
		marco.size = DISENO
		_colocar_relleno(marco)
		# los hijos a pantalla completa (fondos oscuros, vídeo) cubren todo el ancho
		for n in marco.get_children():
			var c := n as Control
			if c != null and c.anchor_left == 0.0 and c.anchor_right == 1.0:
				if c.offset_left != -m or c.offset_right != m:
					c.offset_left = -m
					c.offset_right = m

func _fondo(marco: Control) -> TextureRect:
	## el fondo a pantalla completa del menú (principal, opciones, mejoras...), o null
	if not marco.is_visible_in_tree():
		return null
	for n in marco.get_children():
		var t := n as TextureRect
		if t != null and t.visible and t.texture != null and not t.is_queued_for_deletion() \
				and t.position.x <= 1.0 and t.size.x >= DISENO.x - 2.0 and t.size.y >= DISENO.y - 2.0:
			return t
	return null

# ------------------------------------------------------------------ relleno de los lados

func _colocar_relleno(marco: Control) -> void:
	## Detrás del marco (hermano anterior, así los menús pueden vaciar sus hijos sin
	## llevárselo) va el fondo del menú ampliado a todo el ancho, difuminado y oscurecido.
	var bg := _fondo(marco)
	var guardado: Variant = marco.get_meta("pp_relleno") if marco.has_meta("pp_relleno") else null
	var r: TextureRect = guardado as TextureRect if is_instance_valid(guardado) else null
	if bg == null or margen() < 1.0:
		if r != null:
			r.visible = false
		return
	if r == null:
		var padre := marco.get_parent()
		if padre == null:
			return
		r = TextureRect.new()
		r.name = "PortRelleno"
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		r.mouse_filter = Control.MOUSE_FILTER_STOP  # los toques a los lados no llegan a la batalla de detrás
		padre.add_child(r)
		marco.set_meta("pp_relleno", r)
	var i_marco := marco.get_index()
	if r.get_index() != i_marco - 1:  # justo antes del marco
		r.get_parent().move_child(r, i_marco - 1 if r.get_index() < i_marco else i_marco)
	r.z_index = marco.z_index
	r.position = Vector2.ZERO
	r.size = Vector2(_ancho, DISENO.y)
	var tex := _difuminada(bg.texture)
	if r.texture != tex:
		r.texture = tex
	var a := marco.modulate.a * bg.modulate.a * bg.self_modulate.a
	r.modulate = Color(OSCURECER, OSCURECER, OSCURECER, a)
	r.visible = true

func _difuminada(tex: Texture2D) -> Texture2D:
	## Versión muy desenfocada de una textura: se reduce a la mitad una y otra vez (cada paso
	## promedia píxeles) hasta ~48 px de ancho y se vuelve a ampliar con interpolación cúbica.
	## Se calcula una sola vez por textura; si no se puede leer la imagen se usa la original.
	if tex == null:
		return null
	if _difuminadas.has(tex):
		return _difuminadas[tex]
	var salida: Texture2D = tex
	var img := tex.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		if not img.is_compressed():
			img.convert(Image.FORMAT_RGBA8)
			while img.get_width() > 48:
				img.resize(maxi(img.get_width() / 2, 1), maxi(img.get_height() / 2, 1),
					Image.INTERPOLATE_BILINEAR)
			img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_CUBIC)
			salida = ImageTexture.create_from_image(img)
	_difuminadas[tex] = salida
	return salida
