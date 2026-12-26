extends Control
## Top-level app shell (Milestone 4): level select <-> level screen <-> Vault
## screen. Owns the shared SaveStore, active LevelCatalog and Progression;
## LevelScreen still renders Core state/events only.

const SaveStore = preload("res://src/app/save_store.gd")
const Palette = preload("res://src/themes/default_palette.gd")
const LevelCatalog = preload("res://src/app/level_catalog.gd")
const Progression = preload("res://src/app/progression.gd")
const LevelSelectView = preload("res://src/presentation/level_select_view.gd")
const LevelLoadingView = preload("res://src/presentation/loading_view.gd")
const GameState = preload("res://src/core/game_state.gd")

const LEVEL_SCREEN_SCENE: String = "res://src/presentation/level_screen.tscn"

var save_path: String = SaveStore.DEFAULT_PATH
var pack_id_override: String = ""
var save_store: RefCounted = null
var catalog: RefCounted = null
var progression: RefCounted = null
var current_view: Control = null
var level_screen: Control = null
var active_level_id: String = ""
var _open_serial: int = 0
var _theme_poll_elapsed: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_store = SaveStore.new(save_path)
	save_store.load_save()
	Palette.apply_settings(save_store.get_settings())
	set_process(true)
	catalog = LevelCatalog.new(pack_id_override)
	if not catalog.ok:
		push_error("AppRoot catalog failed: " + str(catalog.errors))
		return
	progression = Progression.new(catalog, save_store)
	_show_level_select()


func _process(delta: float) -> void:
	if save_store == null:
		return
	_theme_poll_elapsed += maxf(delta, 0.0)
	if _theme_poll_elapsed < 0.25:
		return
	_theme_poll_elapsed = 0.0
	if Palette.apply_settings(save_store.get_settings()):
		Palette.redraw_tree(self)


func _clear_current() -> void:
	if current_view != null and is_instance_valid(current_view):
		if current_view.get_parent() == self:
			remove_child(current_view)
		current_view.queue_free()
	current_view = null
	level_screen = null


func _show_level_select() -> void:
	_open_serial += 1
	_clear_current()
	active_level_id = ""
	var view = LevelSelectView.new()
	current_view = view
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.bind(catalog, progression, false, save_store)
	view.level_selected.connect(_open_level)
	view.vault_requested.connect(_show_vault)
	view.idle_timeout.connect(_show_demo)


func _show_vault() -> void:
	_open_serial += 1
	_clear_current()
	active_level_id = ""
	var view = LevelSelectView.new()
	current_view = view
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.bind(catalog, progression, true, save_store)
	view.level_selected.connect(_open_level)
	view.back_requested.connect(_show_level_select)
	view.idle_timeout.connect(_show_demo)


func _open_level(level_id: String) -> void:
	if catalog == null or not catalog.has_level(level_id):
		return
	_open_serial += 1
	var serial: int = _open_serial
	_clear_current()
	active_level_id = ""
	var loading: Control = LevelLoadingView.new()
	current_view = loading
	add_child(loading)
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Two frames guarantee the transition is rendered at least once before the
	# synchronous LevelScreen construction blocks the main thread.
	await get_tree().process_frame
	if serial != _open_serial or not is_inside_tree():
		return
	await get_tree().process_frame
	if serial != _open_serial or not is_inside_tree():
		return
	_clear_current()
	var scene: Control = load(LEVEL_SCREEN_SCENE).instantiate()
	scene.level_path = catalog.level_path(level_id)
	scene.save_store_override = save_store
	scene.progression_override = progression
	level_screen = scene
	current_view = scene
	active_level_id = level_id
	add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.run_finished.connect(_on_run_finished.bind(level_id))
	scene.next_level_requested.connect(_open_level)
	scene.level_select_requested.connect(_show_level_select)
	scene.vault_screen_requested.connect(_show_vault)
	scene.level_vaulted.connect(_on_level_vaulted)
	scene.idle_timeout.connect(_show_demo)


func _show_demo() -> void:
	## Solver-driven attract/auto-play mode triggered by level-select idleness:
	## plays level-0001 using the exact witness with no save/progress/score
	## writes; player can exit at any time via Android Back/restart/settings.
	if catalog == null:
		return
	_open_serial += 1
	var demo_id: String = "level-0001"
	if not catalog.has_level(demo_id):
		var first: Dictionary = catalog.level_entry_at(0)
		if first.is_empty():
			return
		demo_id = str(first["id"])
	_clear_current()
	var scene: Control = load(LEVEL_SCREEN_SCENE).instantiate()
	scene.level_path = catalog.level_path(demo_id)
	scene.save_store_override = save_store
	scene.progression_override = progression
	scene.demo_mode = true
	level_screen = scene
	current_view = scene
	active_level_id = ""
	add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scene.run_finished.connect(_on_run_finished.bind(demo_id))
	scene.next_level_requested.connect(_open_level)
	scene.level_select_requested.connect(_show_level_select)
	scene.vault_screen_requested.connect(_show_vault)
	scene.level_vaulted.connect(_on_level_vaulted)
	scene.idle_timeout.connect(_show_demo)


func _on_run_finished(outcome: int, level_id: String) -> void:
	if level_screen == null or not is_instance_valid(level_screen):
		return
	if outcome == GameState.OUTCOME_WIN:
		var next_entry: Dictionary = progression.next_after(level_id)
		level_screen.set_next_level(str(next_entry["id"]) if not next_entry.is_empty() else "")


func _on_level_vaulted(level_id: String) -> void:
	if catalog == null or progression == null:
		return
	var next_entry: Dictionary = progression.next_after(level_id)
	if not next_entry.is_empty():
		_open_level(str(next_entry["id"]))
	else:
		_show_level_select()
