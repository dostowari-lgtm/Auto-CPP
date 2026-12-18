@tool
extends EditorPlugin

const BUILD_DIR := "res://.godot/auto_cpp"
const STAGE_DIR := "res://.godot/auto_cpp_export"
const USER_EXT := "res://addons/auto_cpp/user.gdextension"
const EXPORT_LIB_DIR := "res://addons/auto_cpp"
const EXPORT_LIB_BASENAME := "auto_cpp_user"

var cpp_builder
var btn_build: Button
var export_hook: AutoCppExport

func _enter_tree() -> void:
	if not ClassDB.class_exists("AutoCppPlugin"):
		push_error("[AutoCpp] AutoCppPlugin class not found. Is libauto_cpp built and auto_cpp.gdextension in place?")
		return

	print("[AutoCpp] Initializing C++ build plugin...")
	_register_cpp_extensions()

	cpp_builder = ClassDB.instantiate("AutoCppPlugin")
	cpp_builder.connect("build_started", _on_build_started)
	cpp_builder.connect("build_finished", _on_build_finished)
	add_child(cpp_builder)

	btn_build = Button.new()
	btn_build.text = "Build C++"
	btn_build.tooltip_text = "Compile all C++ files in the project"
	btn_build.pressed.connect(_on_build_pressed)
	add_control_to_container(CONTAINER_TOOLBAR, btn_build)

	export_hook = AutoCppExport.new()
	export_hook.builder = cpp_builder
	add_export_plugin(export_hook)

	print("[AutoCpp] Ready. Watching project for .cpp / .h changes.")

func _on_build_pressed() -> void:
	if cpp_builder == null:
		return
	print("[AutoCpp] Manual build triggered -> Scanning project & invoking Zig C++...")
	cpp_builder.build(true)

func _on_build_started() -> void:
	if is_instance_valid(btn_build):
		btn_build.text = "Building..."
		btn_build.disabled = true

func _on_build_finished(ok: bool, _log: String) -> void:
	if is_instance_valid(btn_build):
		btn_build.disabled = false
		btn_build.text = "Build C++" if ok else "Build C++ (failed)"

# Runs right before Play. The game process only loads extensions listed in extension_list.cfg,
# and the editor can rewrite that file without our entry, so make sure it's there at launch.
func _build() -> bool:
	var ext := "res://addons/auto_cpp/user.gdextension"
	var list_path := "res://.godot/extension_list.cfg"

	if not FileAccess.file_exists(ext):
		push_warning("[AutoCpp] user.gdextension doesn't exist yet - press Build C++ first.")
		return true

	var lines := PackedStringArray()
	if FileAccess.file_exists(list_path):
		var r := FileAccess.open(list_path, FileAccess.READ)
		while r and not r.eof_reached():
			var line := r.get_line().strip_edges()
			if not line.is_empty():
				lines.append(line)
	if ext in lines:
		return true

	lines.append(ext)
	var w := FileAccess.open(list_path, FileAccess.WRITE)
	if w == null:
		push_warning("[AutoCpp] Couldn't write " + list_path)
		return true
	for entry in lines:
		w.store_line(entry)
	w.close()
	return true

func _register_cpp_extensions() -> void:
	var settings := EditorInterface.get_editor_settings()
	var key := "docks/filesystem/textfile_extensions"
	if settings.has_setting(key):
		var current: String = settings.get_setting(key)
		var exts := current.split(",", false)
		var changed := false
		for ext in ["cpp", "h", "hpp", "cc"]:
			if not ext in exts:
				exts.append(ext)
				changed = true
		if changed:
			settings.set_setting(key, ",".join(exts))
			EditorInterface.get_resource_filesystem().scan()
			print("[AutoCpp] Registered .cpp, .h, .hpp, .cc in FileSystem dock.")

func _exit_tree() -> void:
	if export_hook:
		remove_export_plugin(export_hook)
		export_hook = null
	if btn_build:
		remove_control_from_container(CONTAINER_TOOLBAR, btn_build)
		btn_build.queue_free()
	if cpp_builder:
		cpp_builder.queue_free()
	print("[AutoCpp] Plugin disabled.")


# ---------------------------------------------------------------------------
# Export hook: ships the newest compiled user DLL next to the exe under a stable
# name and swaps user.gdextension (inside the export only) for one that points at it.
# libauto_cpp.dll gets shipped automatically through auto_cpp.gdextension.
# ---------------------------------------------------------------------------
class AutoCppExport extends EditorExportPlugin:
	var builder
	var staged_name := ""

	func _get_name() -> String:
		return "AutoCppExport"

	func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		staged_name = ""

		var target := ""
		var host := ""
		var src_prefix := ""
		var lib_prefix := ""
		var suffix := ""
		if features.has("windows"):
			target = "windows"
			host = "Windows"
			src_prefix = "autocpp_"
			lib_prefix = ""
			suffix = ".dll"
		elif features.has("linux"):
			target = "linux"
			host = "Linux"
			src_prefix = "libautocpp_"
			lib_prefix = "lib"
			suffix = ".so"
		else:
			push_warning("[AutoCpp] Export hook only supports Windows/Linux exports from the same OS. Your C++ DLL won't be included.")
			return

		if OS.get_name() != host:
			push_warning("[AutoCpp] The user DLL is built for %s, can't ship it in a %s export." % [OS.get_name(), target])
			return

		if builder and builder.has_method("is_building") and builder.is_building():
			push_warning("[AutoCpp] A C++ build is still running, exporting the last finished DLL.")

		# Newest compiled generation in .godot/auto_cpp
		var dir := DirAccess.open(BUILD_DIR)
		if dir == null:
			push_error("[AutoCpp] No build folder found. Press 'Build C++' before exporting.")
			return

		var newest := ""
		var newest_time := 0
		for f in dir.get_files():
			if not (f.begins_with(src_prefix) and f.ends_with(suffix)):
				continue
			var t := FileAccess.get_modified_time(BUILD_DIR.path_join(f))
			if newest.is_empty() or t >= newest_time:
				newest = f
				newest_time = t

		if newest.is_empty():
			push_error("[AutoCpp] No compiled user DLL found. Press 'Build C++' before exporting.")
			return

		# Copy to a stable name so the exported .gdextension can reference it
		var stage_abs := ProjectSettings.globalize_path(STAGE_DIR)
		DirAccess.make_dir_recursive_absolute(stage_abs)
		var final_name := lib_prefix + EXPORT_LIB_BASENAME + suffix
		var dst := stage_abs.path_join(final_name)
		var src := ProjectSettings.globalize_path(BUILD_DIR).path_join(newest)

		var err := DirAccess.copy_absolute(src, dst)
		if err != OK:
			push_error("[AutoCpp] Couldn't stage %s (error %d)." % [newest, err])
			return

		# Empty tags = always included, empty target = next to the executable
		add_shared_object(dst, PackedStringArray(), "")
		staged_name = final_name
		print("[AutoCpp] Export: shipping ", newest, " as ", final_name)

	func _export_file(path: String, _type: String, features: PackedStringArray) -> void:
		if staged_name.is_empty() or path != USER_EXT:
			return

		var target := "windows" if features.has("windows") else "linux"
		var lib_res := EXPORT_LIB_DIR.path_join(staged_name)

		var cfg := "[configuration]\n"
		cfg += "entry_symbol = \"user_library_init\"\n"
		cfg += "compatibility_minimum = \"4.3\"\n"
		cfg += "reloadable = false\n\n"
		cfg += "[libraries]\n"
		cfg += "%s.debug.x86_64 = \"%s\"\n" % [target, lib_res]
		cfg += "%s.release.x86_64 = \"%s\"\n" % [target, lib_res]

		# Replace the on-disk user.gdextension (pointing into .godot) with the export version
		skip()
		add_file(path, cfg.to_utf8_buffer(), false)

	func _export_end() -> void:
		staged_name = ""
