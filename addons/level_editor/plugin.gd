@tool
extends EditorPlugin

## Adds level-authoring actions to the editor toolbar.
##
## The .tscn is the visual development format; Export writes the shipped .txt.

const SRC_DIR := "res://levels_src"
const TXT_DIR := "res://assets/levels"

var _bar: HBoxContainer


func _enter_tree() -> void:
	_bar = HBoxContainer.new()
	_bar.name = "LevelAuthoringBar"
	_bar.add_theme_constant_override("separation", 4)

	_add_button("Play Level", _on_play)
	_add_button("Export TXT", _on_export_current)
	_add_button("Import TXT", _on_import_current)
	_add_button("Export All", _on_export_all)
	_add_button("Import All", _on_import_all)

	add_control_to_container(CONTAINER_TOOLBAR, _bar)


func _exit_tree() -> void:
	if _bar != null:
		remove_control_from_container(CONTAINER_TOOLBAR, _bar)
		_bar.queue_free()
		_bar = null


func _add_button(label: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.tooltip_text = _tooltip_for(label)
	button.pressed.connect(callback)
	_bar.add_child(button)


func _tooltip_for(label: String) -> String:
	match label:
		"Play Level":
			return "Run the currently edited levels_src scene through the game"
		"Export TXT":
			return "Write assets/levels/<name>.txt from this scene"
		"Import TXT":
			return "Rebuild this scene from assets/levels/<name>.txt"
		"Export All":
			return "Export every levels_src/*.tscn"
		"Import All":
			return "Rebuild every levels_src/*.tscn from assets/levels/*.txt"
	return ""


func _current_source() -> LevelSource:
	var root := EditorInterface.get_edited_scene_root()
	if root is LevelSource:
		return root
	return null


func _on_play() -> void:
	var source := _current_source()
	if source == null:
		_notify("Open a levels_src/*.tscn level first.", true)
		return
	var path := source.scene_file_path
	if path.is_empty():
		_notify("Save the level scene before playing.", true)
		return
	EditorInterface.play_custom_scene(path)


func _on_export_current() -> void:
	var source := _current_source()
	if source == null:
		_notify("Open a levels_src/*.tscn level first.", true)
		return
	var base := source.scene_file_path.get_file().get_basename()
	if base.is_empty():
		_notify("Save the level scene before exporting.", true)
		return
	var out := "%s/%s.txt" % [TXT_DIR, base]
	var err := LevelSceneIO.export_to_txt(source, out)
	if err == OK:
		_notify("Exported %s" % out)
		EditorInterface.get_resource_filesystem().scan()
	else:
		_notify("Export failed: %s" % error_string(err), true)


func _on_import_current() -> void:
	var source := _current_source()
	if source == null:
		_notify("Open a levels_src/*.tscn level first.", true)
		return
	var path := source.scene_file_path
	if path.is_empty():
		_notify("Save the level scene before importing.", true)
		return
	_import_one(path)


func _on_export_all() -> void:
	var files := _list(SRC_DIR, ".tscn")
	var count := 0
	for path in files:
		var base := path.get_file().get_basename()
		var data := LevelSceneIO.load_scene(path)
		var err := LevelCodec.write_file(data, "%s/%s.txt" % [TXT_DIR, base])
		if err == OK:
			count += 1
		else:
			_notify("Export failed for %s" % path, true)
	_notify("Exported %d level(s)." % count)
	EditorInterface.get_resource_filesystem().scan()


func _on_import_all() -> void:
	var files := _list(TXT_DIR, ".txt")
	var count := 0
	for path in files:
		var base := path.get_file().get_basename()
		var data := LevelCodec.parse(path)
		var err := LevelSceneIO.save_scene(data, "%s/%s.tscn" % [SRC_DIR, base], base)
		if err == OK:
			count += 1
		else:
			_notify("Import failed for %s" % path, true)
	_notify("Imported %d level(s)." % count)
	EditorInterface.get_resource_filesystem().scan()


func _import_one(tscn_path: String) -> void:
	var base := tscn_path.get_file().get_basename()
	var txt_path := "%s/%s.txt" % [TXT_DIR, base]
	if not FileAccess.file_exists(txt_path):
		_notify("Missing %s" % txt_path, true)
		return
	var data := LevelCodec.parse(txt_path)
	var err := LevelSceneIO.save_scene(data, tscn_path, base)
	if err != OK:
		_notify("Import failed: %s" % error_string(err), true)
		return
	_notify("Imported %s" % tscn_path)
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.open_scene_from_path(tscn_path)


func _list(dir: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	var handle := DirAccess.open(dir)
	if handle == null:
		return out
	for file in handle.get_files():
		if file.ends_with(ext):
			out.append("%s/%s" % [dir, file])
	out.sort()
	return out


func _notify(message: String, warning: bool = false) -> void:
	if warning:
		push_warning(message)
	else:
		print(message)
	var toaster := EditorInterface.get_editor_toaster()
	if toaster != null:
		var severity = EditorToaster.SEVERITY_WARNING if warning else EditorToaster.SEVERITY_INFO
		toaster.push_toast(message, severity)
