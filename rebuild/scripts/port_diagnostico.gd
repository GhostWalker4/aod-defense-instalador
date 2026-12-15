extends Node
## Port: registro de diagnóstico y rendimiento para revisar después cómo va el juego en el teléfono.
## Todo queda en user://Registros (en iPhone: app Archivos > En mi iPhone > AOD Defense > Registros).
## Nada se envía por internet.
##   sesion_<fecha>.log       dispositivo, errores con su pila, tirones, toques, pausas, avisos de memoria.
##   rendimiento_<fecha>.csv  una fila cada 5 s: estado, FPS, peor fotograma, memoria, vídeo, draw calls...
##   diagnostico_<hora>.txt   lo que se está dibujando (nodos visibles, texturas, rectángulos) + captura .png.
##                            Automático al empezar cada oleada y en los primeros errores; manual tocando con
##                            CUATRO dedos (F3 en el PC).
## Tocar con TRES dedos (F2 en el PC) muestra u oculta un contador en pantalla.

const CARPETA := "user://Registros"
const INTERVALO := 5.0
const MAX_SESIONES := 20
const MAX_LINEAS := 20000        # tope de líneas por sesion_*.log
const MAX_TOQUES := 300
const MAX_TIRONES := 300
const TIRON_MS := 100.0          # fotograma que se anota uno a uno en el log
const LENTO_MS := 1000.0 / 30.0  # fotograma por debajo de 30 FPS (se cuenta en el CSV)
const MAX_VOLCADOS_AUTO := 6
const MAX_NODOS_VOLCADO := 4000

var _mutex := Mutex.new()
var _log: FileAccess
var _csv: FileAccess
var _lineas := 0
var _sello := ""
var _inicio_ms := 0
var _tiempos: PackedFloat32Array = []
var _bloque := 0.0
var _ultimo_us := 0
var _toques := 0
var _tirones := 0
var _errores := 0
var _avisos := 0
var _volcados_auto := 0
var _volcado_pendiente := ""
var _dedos := {}
var _ultima_oleada := -1
var _ultimo_estado := ""
var _overlay: CanvasLayer
var _overlay_txt: Label
var _registrador: RegistroLogger


class RegistroLogger extends Logger:
	var dueno: Node

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var tipo: String = ["ERROR", "AVISO", "ERROR DE SCRIPT", "ERROR DE SHADER"][clampi(error_type, 0, 3)]
		var txt := "[%s] %s" % [tipo, rationale if rationale != "" else code]
		if rationale != "" and code != "":
			txt += "  (%s)" % code
		txt += "\n    en %s:%d %s()" % [file, line, function]
		for bt in script_backtraces:
			if bt != null and not bt.is_empty():
				txt += "\n    pila " + bt.get_language_name() + ":"
				for i in bt.get_frame_count():
					txt += "\n      %s:%d %s()" % [bt.get_frame_file(i), bt.get_frame_line(i),
						bt.get_frame_function(i)]
		dueno.call_thread_safe("_anotar_error", txt, error_type == Logger.ERROR_TYPE_WARNING)

	func _log_message(message: String, error: bool) -> void:
		dueno.call_thread_safe("_escribir", ("[stderr] " if error else "[print] ") + message.strip_edges(false, true))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_inicio_ms = Time.get_ticks_msec()
	_sello = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	DirAccess.make_dir_recursive_absolute(CARPETA)
	_limpiar_antiguas()
	_log = FileAccess.open("%s/sesion_%s.log" % [CARPETA, _sello], FileAccess.WRITE)
	_csv = FileAccess.open("%s/rendimiento_%s.csv" % [CARPETA, _sello], FileAccess.WRITE)
	if _csv != null:
		_csv.store_line("t_s,estado,oleada,fps,peor_ms,lentos,mem_MB,mem_libre_sistema_MB,video_MB," +
			"texturas_MB,draw_calls,primitivas,objetos,nodos,huerfanos,unidades,errores")
		_csv.flush()
	_escribir_dispositivo()
	_registrador = RegistroLogger.new()
	_registrador.dueno = self
	OS.add_logger(_registrador)
	_crear_overlay()


func _exit_tree() -> void:
	if _registrador != null:
		OS.remove_logger(_registrador)
	_escribir("Fin de la sesión (%.1f s)." % _t())
	if _log != null:
		_log.flush()


# ---------------------------------------------------------------- escritura

func _t() -> float:
	return (Time.get_ticks_msec() - _inicio_ms) / 1000.0


func _escribir(txt: String) -> void:
	_mutex.lock()
	if _log != null and _lineas < MAX_LINEAS:
		_lineas += 1
		_log.store_line("%8.2f  %s" % [_t(), txt])
		if _lineas == MAX_LINEAS:
			_log.store_line("(se alcanzó el tope de líneas de esta sesión)")
		_log.flush()
	_mutex.unlock()


func _anotar_error(txt: String, es_aviso: bool) -> void:
	if es_aviso:
		_avisos += 1
	else:
		_errores += 1
		if _errores <= 3 and _volcado_pendiente == "":
			_volcado_pendiente = "error%d" % _errores
	_escribir(txt + "\n    estado: " + _estado())


func _limpiar_antiguas() -> void:
	var d := DirAccess.open(CARPETA)
	if d == null:
		return
	var sesiones: Array[String] = []
	for f in d.get_files():
		if f.begins_with("sesion_") and f.ends_with(".log"):
			sesiones.append(f.trim_prefix("sesion_").trim_suffix(".log"))
	sesiones.sort()
	# se borran las sesiones más antiguas con su CSV y sus volcados (todos llevan el sello en el nombre)
	while sesiones.size() >= MAX_SESIONES:
		var viejo: String = sesiones.pop_front()
		for f in d.get_files():
			if f.contains(viejo):
				d.remove(f)


func _escribir_dispositivo() -> void:
	var mem := OS.get_memory_info()
	var ventana := DisplayServer.window_get_size()
	var escala := "sin parche de mejoras"
	var gs: Script = load("res://scripts/granny_actor_3d.gd")
	if gs != null and "render_scale" in gs.get_script_method_list().map(func(m): return m.name):
		escala = "%dx" % gs.call("render_scale")
	var v := Engine.get_version_info()
	var lineas := [
		"AoD Defense (fan rebuild) — registro de diagnóstico",
		"Fecha: " + Time.get_datetime_string_from_system(false, true),
		"Godot: %s (%s)" % [v.string, "depuración" if OS.is_debug_build() else "release"],
		"Dispositivo: %s | %s %s | %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(),
			OS.get_processor_name()],
		"Núcleos: %d | Memoria física: %s | disponible: %s" % [OS.get_processor_count(),
			_mb(mem.get("physical", -1)), _mb(mem.get("available", -1))],
		"GPU: %s / %s | API %s | método: %s" % [RenderingServer.get_video_adapter_vendor(),
			RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(),
			RenderingServer.get_current_rendering_method()],
		"Pantalla: %s a %.0f Hz | ventana %s | escala %.2f | idioma %s" % [
			DisplayServer.screen_get_size(), DisplayServer.screen_get_refresh_rate(), ventana,
			DisplayServer.screen_get_scale(), OS.get_locale()],
		"V-Sync: %d | FPS máx: %d | 120 Hz iOS permitido: %s" % [DisplayServer.window_get_vsync_mode(),
			Engine.max_fps, ProjectSettings.get_setting("display/window/ios/allow_high_refresh_rate", false)],
		"Personajes 3D: factor de resolución %s" % escala,
		"Lienzo: %.0f x 640 (diseño 960) | zona segura izq %.0f / der %.0f | zona segura del sistema %s" % [
			PortPantalla.ancho(), PortPantalla.seguro_izq(), PortPantalla.seguro_der(),
			DisplayServer.get_display_safe_area()],
		"Carpeta de datos: " + OS.get_user_data_dir(),
		"Argumentos: %s" % [OS.get_cmdline_user_args()],
		"",
	]
	for l in lineas:
		_escribir(l)


func _mb(bytes: float) -> String:
	return "?" if bytes < 0 else "%.0f MB" % (bytes / 1048576.0)


# ---------------------------------------------------------------- estado del juego

func _main() -> Node:
	var s := get_tree().current_scene
	return s if s != null and s.get("units_layer") != null else null


func _estado() -> String:
	var m := _main()
	if m == null:
		return "cargando"
	var partes: Array[String] = []
	var menus: Variant = m.get("menus")
	if menus != null and is_instance_valid(menus) and str(menus.get("state")) != "":
		partes.append("menú:" + str(menus.get("state")))
	elif m.get("wave_over"):
		partes.append("fin de oleada")
	else:
		partes.append("batalla")
	if m.get("endless_mode"):
		partes.append("infinito")
	if get_tree().paused:
		partes.append("pausa")
	return " ".join(partes)


func _unidades() -> int:
	var m := _main()
	if m == null:
		return 0
	var capa: Variant = m.get("units_layer")
	return (capa as Node).get_child_count() if capa != null and is_instance_valid(capa) else 0


func _oleada() -> int:
	var gs := get_node_or_null("/root/GameState")
	return int(gs.get("current_wave")) if gs != null else -1


# ---------------------------------------------------------------- bucle

func _process(_delta: float) -> void:
	# tiempo REAL del fotograma: delta va escalado por Engine.time_scale
	var ahora_us := Time.get_ticks_usec()
	var ms := (ahora_us - _ultimo_us) / 1000.0 if _ultimo_us > 0 else 0.0
	_ultimo_us = ahora_us
	if ms <= 0.0:
		return
	_tiempos.append(ms)
	if ms >= TIRON_MS and _tiempos.size() > 1 and _tirones < MAX_TIRONES:
		_tirones += 1
		_escribir("[Tirón] fotograma de %.0f ms | %s | unidades %d" % [ms, _estado(), _unidades()])

	var estado := _estado()
	if estado != _ultimo_estado:
		_escribir("[Estado] " + estado)
		_ultimo_estado = estado
	var oleada := _oleada()
	if oleada != _ultima_oleada:
		if _ultima_oleada != -1:
			_escribir("[Oleada] %d" % oleada)
		_ultima_oleada = oleada
	if estado.begins_with("batalla") and _volcado_pendiente == "" and _volcados_auto < MAX_VOLCADOS_AUTO \
			and not get_meta("oleada_volcada_%d" % oleada, false):
		set_meta("oleada_volcada_%d" % oleada, true)
		_volcado_pendiente = "oleada%d" % oleada

	if _volcado_pendiente != "":
		var motivo := _volcado_pendiente
		_volcado_pendiente = ""
		_volcados_auto += 1
		if _volcados_auto <= MAX_VOLCADOS_AUTO:
			_volcar.call_deferred(motivo)

	_bloque += ms / 1000.0
	if _bloque >= INTERVALO:
		_fila_rendimiento()
		_bloque = 0.0
		_tiempos.clear()
	if _overlay.visible and Engine.get_process_frames() % 15 == 0:
		_actualizar_overlay()


func _fila_rendimiento() -> void:
	if _csv == null or _tiempos.is_empty():
		return
	var peor := 0.0
	var suma := 0.0
	var lentos := 0
	for x in _tiempos:
		peor = maxf(peor, x)
		suma += x
		if x > LENTO_MS:
			lentos += 1
	var fps := 1000.0 * _tiempos.size() / maxf(suma, 0.001)
	var mem := OS.get_memory_info()
	var P := Performance
	var fila := [
		"%.1f" % _t(), "\"%s\"" % _estado(), _oleada(), "%.1f" % fps, "%.1f" % peor, lentos,
		"%.1f" % (P.get_monitor(P.MEMORY_STATIC) / 1048576.0),
		"%.0f" % (float(mem.get("available", -1048576)) / 1048576.0),
		"%.1f" % (P.get_monitor(P.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"%.1f" % (P.get_monitor(P.RENDER_TEXTURE_MEM_USED) / 1048576.0),
		int(P.get_monitor(P.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(P.get_monitor(P.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(P.get_monitor(P.OBJECT_COUNT)), int(P.get_monitor(P.OBJECT_NODE_COUNT)),
		int(P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT)), _unidades(), _errores,
	]
	_csv.store_line(",".join(fila.map(func(x): return str(x))))
	_csv.flush()


# ---------------------------------------------------------------- toques y teclas

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_dedos[t.index] = true
			if _toques < MAX_TOQUES:
				_toques += 1
				_escribir("[Toque] %s -> %s | %s" % [t.position.round(), _control_en(t.position), _estado()])
			if _dedos.size() == 4:
				_volcar.call_deferred("manual")
			elif _dedos.size() == 3:
				_alternar_overlay()
		else:
			_dedos.erase(t.index)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			_volcar.call_deferred("manual")
		elif event.keycode == KEY_F2:
			_alternar_overlay()


func _control_en(pos: Vector2) -> String:
	var mejor: Control = null
	for n in get_tree().root.find_children("*", "Control", true, false):
		var c := n as Control
		if c.is_visible_in_tree() and c.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and c.get_global_rect().has_point(pos):
			mejor = c
	if mejor == null:
		return "(ningún control: mundo del juego)"
	return "%s %s" % [mejor.get_class(), get_tree().root.get_path_to(mejor)]


# ---------------------------------------------------------------- volcado de lo que se dibuja

func _volcar(motivo: String) -> void:
	var hora := Time.get_time_string_from_system().replace(":", "-")
	var base := "%s/diagnostico_%s__%s_%s" % [CARPETA, _sello, hora, motivo]
	_escribir("[Diagnóstico] volcado '%s' -> %s.txt" % [motivo, base.get_file()])
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		# guardar el PNG de la pantalla del iPhone tarda ~0,6 s: se hace en otro hilo para no
		# congelar el juego (antes cada volcado salía en el propio registro como «tirón»)
		WorkerThreadPool.add_task(img.save_png.bind(base + ".png"), false, "volcado png")
	var f := FileAccess.open(base + ".txt", FileAccess.WRITE)
	if f == null:
		return
	f.store_line("Motivo: %s | t=%.1f s | %s | oleada %d | unidades %d" % [motivo, _t(), _estado(), _oleada(),
		_unidades()])
	f.store_line("Ventana %s | FPS %d | draw calls %d | vídeo %.0f MB | errores %d | avisos %d" % [
		DisplayServer.window_get_size(), Engine.get_frames_per_second(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _errores, _avisos])
	f.store_line("")
	f.store_line("Nodos visibles (sangría = jerarquía):")
	var n := [0]
	_volcar_nodo(f, get_tree().root, 0, n)
	if n[0] >= MAX_NODOS_VOLCADO:
		f.store_line("... (recortado a %d nodos)" % MAX_NODOS_VOLCADO)
	f.close()


func _volcar_nodo(f: FileAccess, nodo: Node, nivel: int, n: Array) -> void:
	if n[0] >= MAX_NODOS_VOLCADO or nodo == _overlay:
		return
	if nodo is CanvasItem and not (nodo as CanvasItem).is_visible_in_tree():
		return
	if nodo is Node3D and not (nodo as Node3D).is_visible_in_tree():
		return
	n[0] += 1
	var info := ""
	if nodo is Control:
		var c := nodo as Control
		info = " rect=%s" % c.get_global_rect()
		if c is Label or c is Button:
			info += " texto=\"%s\"" % str(c.get("text")).left(40).replace("\n", " ")
		if c is TextureRect and (c as TextureRect).texture != null:
			info += " tex=" + _tex((c as TextureRect).texture)
	elif nodo is Node2D:
		var d := nodo as Node2D
		info = " pos=%s esc=%s" % [d.global_position.round(), d.global_scale.snapped(Vector2(0.01, 0.01))]
		if d is Sprite2D and (d as Sprite2D).texture != null:
			info += " tex=" + _tex((d as Sprite2D).texture)
		elif d is AnimatedSprite2D and (d as AnimatedSprite2D).sprite_frames != null:
			var a := d as AnimatedSprite2D
			info += " anim=%s fr=%d" % [a.animation, a.frame]
	elif nodo is SubViewport:
		var v := nodo as SubViewport
		info = " tamaño=%s msaa=%d" % [v.size, v.msaa_3d]
	elif nodo is MeshInstance3D:
		info = " malla=%s" % ((nodo as MeshInstance3D).mesh.resource_path.get_file()
			if (nodo as MeshInstance3D).mesh != null else "-")
	if nodo is CanvasItem and (nodo as CanvasItem).modulate.a < 1.0:
		info += " alfa=%.2f" % (nodo as CanvasItem).modulate.a
	f.store_line("%s%s %s%s" % ["  ".repeat(nivel), nodo.name, nodo.get_class(), info])
	for h in nodo.get_children():
		_volcar_nodo(f, h, nivel + 1, n)


func _tex(t: Texture2D) -> String:
	var ruta := t.resource_path.get_file()
	return "%s(%dx%d)" % [ruta if ruta != "" else t.get_class(), t.get_width(), t.get_height()]


# ---------------------------------------------------------------- avisos del sistema

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_escribir("[App] en segundo plano")
			_fila_rendimiento()
		NOTIFICATION_APPLICATION_RESUMED:
			_escribir("[App] vuelve al primer plano")
			_ultimo_us = 0
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_escribir("[App] pierde el foco (Centro de notificaciones, Centro de control, llamada...)")
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_escribir("[App] recupera el foco")
			_ultimo_us = 0  # el tiempo que la app estuvo en pausa no es un tirón
		NOTIFICATION_OS_MEMORY_WARNING:
			_escribir("[Memoria] AVISO DE MEMORIA BAJA del sistema | estática %s | vídeo %s | %s" % [
				_mb(Performance.get_monitor(Performance.MEMORY_STATIC)),
				_mb(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)), _estado()])
		NOTIFICATION_WM_CLOSE_REQUEST:
			_escribir("[App] cierre solicitado")
		NOTIFICATION_CRASH:
			_escribir("[App] CIERRE INESPERADO del motor")


# ---------------------------------------------------------------- contador en pantalla

func _crear_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 128
	_overlay.visible = false
	_overlay_txt = Label.new()
	_overlay_txt.position = Vector2(8, 8)
	_overlay_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_txt.add_theme_color_override("font_color", Color.YELLOW)
	_overlay_txt.add_theme_color_override("font_outline_color", Color.BLACK)
	_overlay_txt.add_theme_constant_override("outline_size", 4)
	_overlay_txt.add_theme_font_size_override("font_size", 14)
	_overlay.add_child(_overlay_txt)
	add_child(_overlay)


func _alternar_overlay() -> void:
	_overlay.visible = not _overlay.visible
	_escribir("[Diagnóstico] contador en pantalla " + ("visible" if _overlay.visible else "oculto"))
	if _overlay.visible:
		_actualizar_overlay()


func _actualizar_overlay() -> void:
	_overlay_txt.text = "%d FPS | %s | vídeo %s | %d draw calls | %d unidades | %d errores" % [
		Engine.get_frames_per_second(), _mb(Performance.get_monitor(Performance.MEMORY_STATIC)),
		_mb(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), _unidades(), _errores]
