extends Node
## Pantalla panorámica del port (autoload «PortPantalla»).
##
## El rebuild está diseñado a 960x640 (3:2, el iPhone 4 del original). Con
## `window/stretch/aspect="expand"` el lienzo sigue midiendo 640 de alto, pero en un
## iPhone actual (19,5:9) pasa a medir unos 1390 de ancho. Este módulo reparte ese
## espacio extra:
## - la cámara de la batalla ve más campo (main.gd usa `extra_camara()`);
## - el HUD pega sus grupos a los bordes, dentro de la zona segura (Dynamic Island):
##   `anclar_hijos()` cada fotograma;
## - los menús y la pausa quedan centrados en un «marco» de 960x640 (`registrar_marco()`)
##   y, si el menú tiene un fondo a pantalla completa, los lados se rellenan con ese
##   mismo fondo ampliado, oscurecido y difuminado.
##
## En una pantalla 3:2 todos los desplazamientos son 0 y el juego queda como antes.

signal cambio  # el tamaño del lienzo o la zona segura cambiaron

const DISENO := Vector2(960.0, 640.0)

var _ancho := 960.0
var _seguro_izq := 0.0
var _seguro_der := 0.0
var _marcos: Array[Control] = []
var _rellenos := {}  # marco -> TextureRect de relleno

var _sombreador_difuso: Shader

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100  # después de que los menús y el HUD coloquen sus cosas
	_sombreador_difuso = Shader.new()
	_sombreador_difuso.code = """
shader_type canvas_item;
// relleno lateral de los menús: el fondo ampliado, difuminado y oscurecido
uniform float oscuro = 0.45;
void fragment() {
	vec2 d = vec2(0.012, 0.018);
	vec4 c = vec4(0.0);
	float w = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			float k = 1.0 / (1.0 + float(x * x + y * y));
			c += textureLod(TEXTURE, UV + vec2(float(x), float(y)) * d, 2.0) * k;
			w += k;
		}
	}
	c /= w;
	COLOR = vec4(c.rgb * oscuro, 1.0);
}
"""
	get_viewport().size_changed.connect(_recalcular)
	_recalcular()

func _recalcular() -> void:
	var antes := Vector3(_ancho, _seguro_izq, _seguro_der)
	var vis := get_viewport().get_visible_rect().size
	_ancho = maxf(vis.x, DISENO.x)
	# zona segura del sistema (Dynamic Island / notch), de píxeles de pantalla a unidades del lienzo
	_seguro_izq = 0.0
	_seguro_der = 0.0
	var ventana := DisplayServer.window_get_size()
	if ventana.x > 0 and ventana.y > 0 and OS.has_feature("mobile"):
		var segura := DisplayServer.get_display_safe_area()
		var f := vis.y / float(ventana.y)
		_seguro_izq = maxf(0.0, float(segura.position.x)) * f
		_seguro_der = maxf(0.0, float(ventana.x - segura.end.x)) * f
	# prueba en el PC: --zona-segura=N simula N unidades por lado
	var dbg := get_node_or_null("/root/Dbg")
	if dbg != null:
		if dbg.args.has("zona-segura"):
			_seguro_izq = float(str(dbg.args["zona-segura"]))
			_seguro_der = _seguro_izq
	# nunca más de lo que sobra: en 3:2 el diseño ya llega al borde
	_seguro_izq = minf(_seguro_izq, margen())
	_seguro_der = minf(_seguro_der, margen())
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
			if _rellenos.has(marco):
				if is_instance_valid(_rellenos[marco]):
					_rellenos[marco].queue_free()
				_rellenos.erase(marco))

func _process(_dt: float) -> void:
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
		_actualizar_relleno(marco, m)

func _actualizar_relleno(marco: Control, m: float) -> void:
	var fondo: TextureRect = null
	if m > 0.5 and marco.is_visible_in_tree():
		for n in marco.get_children():
			var t := n as TextureRect
			if t != null and t.visible and t.texture != null and not t.is_queued_for_deletion() \
					and t.position.x <= 1.0 and t.size.x >= DISENO.x - 2.0 and t.size.y >= DISENO.y - 2.0:
				fondo = t
				break
	var relleno: TextureRect = _rellenos.get(marco, null)
	if fondo == null:
		if relleno != null and is_instance_valid(relleno):
			relleno.visible = false
		return
	if relleno == null or not is_instance_valid(relleno):
		relleno = TextureRect.new()
		relleno.name = "RellenoLateral"
		relleno.mouse_filter = Control.MOUSE_FILTER_IGNORE
		relleno.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		relleno.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		relleno.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var mat := ShaderMaterial.new()
		mat.shader = _sombreador_difuso
		relleno.material = mat
		var padre := marco.get_parent()
		padre.add_child(relleno)
		padre.move_child(relleno, marco.get_index())  # justo detrás del marco
		_rellenos[marco] = relleno
	relleno.texture = fondo.texture
	relleno.position = Vector2(0.0, 0.0)
	relleno.size = Vector2(_ancho, DISENO.y)
	relleno.visible = true
