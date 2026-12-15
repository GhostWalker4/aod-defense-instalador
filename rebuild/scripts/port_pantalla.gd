extends Node
## Pantalla panorámica del port (autoload «PortPantalla»).
##
## El rebuild está diseñado a 960x640 (3:2, el iPhone 4 del original). En un iPhone
## actual (19,5:9) sobra ancho. Este módulo usa franjas negras NATIVAS de Godot
## (`content_scale_aspect = KEEP`): lo que queda fuera del área de juego no se dibuja.
## - Batalla: el área de juego es todo el ancho de la zona segura; las franjas negras
##   quedan donde está la Dynamic Island (y su simétrico), así nada queda debajo de ella.
##   La cámara ve más campo (main.gd usa `extra_camara()`) y el HUD pega sus grupos a los
##   bordes de esa área (`anclar_hijos()`).
## - Menús con fondo a pantalla completa: el área de juego es el 960x640 original y el
##   resto son franjas negras, como el juego original en un iPhone panorámico.
##
## En una pantalla 3:2 todo queda como antes.

signal cambio  # el tamaño del lienzo o la zona segura cambiaron

const DISENO := Vector2(960.0, 640.0)

var _ancho := 960.0
var _seguro_izq := 0.0
var _seguro_der := 0.0
var _marcos: Array[Control] = []
var _modo_menu := true  # true: 960x640 con franjas; false: batalla a lo ancho de la zona segura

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
	_ancho = DISENO.x if _modo_menu else maxf(ancho_batalla, DISENO.x)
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
		marco.tree_exiting.connect(func() -> void: _marcos.erase(marco))

func _process(_dt: float) -> void:
	# un menú con fondo a pantalla completa (principal, opciones, mejoras, carga...) usa el
	# 960x640 original; si no hay ninguno, la batalla ocupa toda la zona segura
	var menu := false
	for marco in _marcos:
		if is_instance_valid(marco) and _tiene_fondo(marco):
			menu = true
			break
	if menu != _modo_menu:
		_modo_menu = menu
		_recalcular()
	var m := margen()
	for marco in _marcos:
		if not is_instance_valid(marco):
			continue
		marco.position.x = m + float(marco.get_meta("pp_desliz", 0.0))
		marco.size = DISENO
		# los hijos a pantalla completa (fondos oscuros, vídeo) cubren todo el ancho
		for n in marco.get_children():
			var c := n as Control
			if c != null and c.anchor_left == 0.0 and c.anchor_right == 1.0:
				if c.offset_left != -m or c.offset_right != m:
					c.offset_left = -m
					c.offset_right = m

func _tiene_fondo(marco: Control) -> bool:
	if not marco.is_visible_in_tree():
		return false
	for n in marco.get_children():
		var t := n as TextureRect
		if t != null and t.visible and t.texture != null and not t.is_queued_for_deletion() \
				and t.position.x <= 1.0 and t.size.x >= DISENO.x - 2.0 and t.size.y >= DISENO.y - 2.0:
			return true
	return false
