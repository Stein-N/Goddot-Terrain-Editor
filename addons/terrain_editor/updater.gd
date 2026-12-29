@tool
extends Node
## Looks for a new version at the press of a button and replaces the add-on folder.
##
## The add-on only goes online through start_up(). Nothing is written until the whole package has been checked,
## and then only to addons/terrain_editor. This script never touches your own content in terrain_objects or your maps.

## New text for the button and whether something is running right now.
signal status(text: String, busy: bool)
signal _decided(yes: bool)

const REPO := "Stein-N/Goddot-Terrain-Editor"
const PACKAGE := "godot_terrain_editor.zip"
const WEB_PACKAGE := "godot_terrain_editor_web.zip" ## The page for the tablet. At 13 MB it is too big to ship inside the add-on.
const FOLDER := "addons/terrain_editor/"
const IDENT := "User-Agent: goddot-terrain-editor-updater"
const MAX_PACKAGE := 64 * 1024 * 1024
const MAX_UNPACKED := 256 * 1024 * 1024
const MAX_FILES := 5000

var api := "https://api.github.com/repos/%s/releases/latest" % REPO
var package_source := "https://github.com/%s/releases/download/" % REPO ## Packages are only downloaded from here.
var target := "res://addons/terrain_editor"
var work := "res://.godot/terrain_editor_update" ## For the package and the backup. Godot ignores .godot.
var web_page := "res://.godot/terrain_editor_web" ## The downloaded page for the tablet is stored here.
var web_page_built := "res://release/" + WEB_PACKAGE ## In the development project it is built by tools/build_web.gd.
var development := "res://tools/build_release.gd" ## If this file exists, this is the development project.

var _running := false


#region Workflow in the editor

func button_text() -> String:
	return "Version %s · Check for updates" % version()


func start_up() -> void:
	if _running:
		return
	_running = true
	await _flow()
	_running = false
	status.emit(button_text(), false)


func _flow() -> void:
	status.emit("Checking for updates …", true)
	var info := await query_release()
	if info.error:
		await _show(info.error)
		return
	if not is_newer(info.version, version()):
		await _show("You already have the latest version (%s)." % version())
		return
	if is_development_project():
		await _show("Version %s is available.\n\nThis is the add-on's development project though, so nothing will be overwritten." % info.version)
		return
	if not await _ask(info):
		return
	if _has_unnamed_scenes():
		await _show("At least one open scene has never been saved. Save it first so nothing is lost when Godot restarts.")
		return
	status.emit("Downloading version %s …" % info.version, true)
	var loaded := await load_up(info)
	if loaded.error:
		await _show(loaded.error)
		return
	status.emit("Checking the package …", true)
	await get_tree().process_frame
	var package := check_package(loaded.path, info.version)
	if package.error:
		await _show("The downloaded package is damaged or invalid:\n%s\n\nNothing was changed." % package.error)
		return
	status.emit("Installing …", true)
	await get_tree().process_frame
	EditorInterface.save_all_scenes() # Save beforehand in case something goes wrong while replacing.
	var error := install(package.files)
	if error:
		await _show(error)
		return
	EditorInterface.save_all_scenes()
	EditorInterface.restart_editor(true)


## Returns the page for the tablet that matches the add-on version: { error, path }.
func load_web_page() -> Dictionary:
	if is_development_project():
		var folder := DirAccess.open(target.get_base_dir())
		if folder and folder.is_link(target): # The add-on is only linked, the page sits next to the original.
			web_page_built = folder.read_link(target).get_base_dir().get_base_dir().path_join("release/" + WEB_PACKAGE)
		return { error = "" if FileAccess.file_exists(web_page_built) else "The tablet page has not been built yet, see tools/build_web.gd.", path = web_page_built }
	var path := web_page.path_join("%s.zip" % version())
	if FileAccess.file_exists(path):
		return { error = "", path = path }
	if _running:
		return { error = "A download is already in progress." }
	_running = true
	status.emit("Downloading the tablet page …", true)
	var info := await query_release(api.trim_suffix("latest") + "tags/v" + version(), WEB_PACKAGE)
	var loaded: Dictionary = info if info.error else await load_up(info, WEB_PACKAGE)
	_running = false
	status.emit(button_text(), false)
	if loaded.error:
		return { error = loaded.error }
	var zip := ZIPReader.new()
	if zip.open(loaded.path) != OK or not zip.file_exists("index.html"):
		return { error = "The downloaded tablet page is damaged. Please try again." }
	zip.close()
	_clear_out(web_page) # Pages of older versions no longer fit.
	DirAccess.make_dir_recursive_absolute(web_page)
	if DirAccess.rename_absolute(loaded.path, path) != OK:
		return { error = "The tablet page could not be saved." }
	return { error = "", path = path }


func is_development_project() -> bool:
	var folder := DirAccess.open(target.get_base_dir())
	return FileAccess.file_exists(development) or (folder != null and folder.is_link(target))


func _has_unnamed_scenes() -> bool:
	for root_node in EditorInterface.get_open_scene_roots():
		if root_node.scene_file_path.is_empty():
			return true
	return false


func _show(text: String) -> void:
	var d := AcceptDialog.new()
	d.title = "Goddot Terrain Editor"
	d.dialog_text = text
	d.dialog_autowrap = true
	d.get_label().custom_minimum_size.x = 420 * EditorInterface.get_editor_scale()
	d.ok_button_text = "Close"
	await _open_up(d)


## Shows the new version and its release notes. The notes appear as plain text.
func _ask(info: Dictionary) -> bool:
	var scaling := EditorInterface.get_editor_scale()
	var d := ConfirmationDialog.new()
	d.title = "Update available"
	d.ok_button_text = "Update and restart"
	d.cancel_button_text = "Not now"
	var column := VBoxContainer.new()
	d.add_child(column)
	var head := Label.new()
	head.text = "Version %s is available. You have %s." % [info.version, version()]
	column.add_child(head)
	var notes := TextEdit.new()
	notes.text = info.notes if info.notes else "There are no notes for this version."
	notes.editable = false
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.custom_minimum_size = Vector2(520, 220) * scaling
	notes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(notes)
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 520 * scaling # Without a fixed width the dialog would get enormously tall.
	hint.text = "Only addons/terrain_editor is replaced; your own changes in that folder will be lost. Maps and terrain_objects are not touched. Open scenes are saved, then Godot restarts."
	column.add_child(hint)
	return await _open_up(d)


func _open_up(d: AcceptDialog) -> bool:
	d.confirmed.connect(func() -> void: _decided.emit(true))
	d.canceled.connect(func() -> void: _decided.emit(false))
	EditorInterface.popup_dialog_centered(d)
	var yes: bool = await _decided
	d.queue_free()
	return yes

#endregion

#region Network

## Queries the latest release, or a specific one if requested: { error, version, notes, url, size, sha256 }.
func query_release(address := api, package := PACKAGE) -> Dictionary:
	var response := await _fetch(address, "", 1024 * 1024)
	if response.error:
		return { error = response.error }
	match response.code:
		200:
			pass
		404:
			return { error = "No release has been published yet." }
		403, 429:
			return { error = _limit_text(response.head) }
		_:
			return { error = "GitHub is not responding as expected right now (code %d). Please try again later." % response.code }
	var reader := JSON.new()
	var data: Variant = reader.data if reader.parse(response.content.get_string_from_utf8()) == OK else null
	if not data is Dictionary:
		return { error = "GitHub's response could not be read. Please try again later." }
	var create_new := read_version(str(data.get("tag_name", "")))
	if create_new.is_empty():
		return { error = "The latest release has no valid version number." }
	var files: Variant = data.get("assets")
	if files is Array:
		for file: Variant in files:
			if not file is Dictionary or file.get("name") != package:
				continue
			var url := str(file.get("browser_download_url", ""))
			if not url.begins_with(package_source) or url.contains(".."):
				return { error = "The package is at an unexpected address and will not be downloaded." }
			var checksum := str(file.get("digest", ""))
			return {
				error = "", version = create_new, notes = str(data.get("body", "") if data.get("body") else ""), url = url,
				size = int(file.get("size", 0)),
				sha256 = checksum.trim_prefix("sha256:") if checksum.begins_with("sha256:") else "",
			}
	return { error = "Version %s does not contain a package named %s." % [create_new, package] }


## Downloads the package into the working folder: { error, path }.
func load_up(info: Dictionary, package := PACKAGE) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(work)
	var path := work.path_join(package)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var response := await _fetch(info.url, path, MAX_PACKAGE)
	if response.error:
		return { error = response.error }
	if response.code != 200:
		return { error = "The package could not be downloaded (code %d)." % response.code }
	var size := FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	if size <= 0 or (info.size > 0 and size != info.size):
		return { error = "The download is incomplete. Nothing was changed, please try again." }
	if info.sha256 and FileAccess.get_sha256(path) != info.sha256:
		return { error = "The checksum of the download does not match. Nothing was changed, please try again." }
	return { error = "", path = path }


func _fetch(url: String, file: String, max_count: int) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 20.0 if file.is_empty() else 180.0
	request.body_size_limit = max_count
	request.download_file = file
	add_child(request)
	var response := { error = "", code = 0, head = PackedStringArray(), content = PackedByteArray() }
	if request.request(url, [IDENT, "Accept: application/vnd.github+json" if file.is_empty() else "Accept: application/octet-stream"]) != OK:
		response.error = "The request to GitHub could not be started."
	else:
		var result: Array = await request.request_completed
		response.code = result[1]
		response.head = result[2]
		response.content = result[3]
		match result[0]:
			HTTPRequest.RESULT_SUCCESS:
				pass
			HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
				response.error = "The file is unexpectedly large and will not be downloaded."
			HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
				response.error = "The package could not be saved. Is the disk full or write-protected?"
			HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
				response.error = "The secure connection to GitHub failed. Check the date and time on your computer."
			_:
				response.error = "No connection to GitHub. Check your internet connection and try again."
	request.queue_free()
	return response


func _limit_text(head: PackedStringArray) -> String:
	for text_row in head:
		if text_row.to_lower().begins_with("x-ratelimit-reset:"):
			var at_time := text_row.get_slice(":", 1).strip_edges().to_int()
			if at_time > 0:
				var clock := Time.get_datetime_dict_from_unix_time(at_time + Time.get_time_zone_from_system().bias * 60)
				return "GitHub is not accepting any more requests right now. It will work again from %02d:%02d." % [clock.hour, clock.minute]
	return "GitHub is not accepting any more requests right now. Try again in an hour."

#endregion

#region Versions

func version() -> String:
	var cfg := ConfigFile.new()
	return str(cfg.get_value("plugin", "version", "?")) if cfg.load(target.path_join("plugin.cfg")) == OK else "?"


## Turns "v1.10.0" into the version "1.10.0". Empty if it is not one.
static func read_version(text: String) -> String:
	var pattern := RegEx.create_from_string("^v?(\\d{1,6}(?:\\.\\d{1,6}){0,3})$")
	var hit := pattern.search(text.strip_edges())
	return hit.get_string(1) if hit else ""


## Compares number by number: 1.10 is newer than 1.9.
static func is_newer(create_new: String, old: String) -> bool:
	var a := read_version(create_new).split(".")
	var b := read_version(old).split(".")
	for i in maxi(a.size(), b.size()):
		var x := a[i].to_int() if i < a.size() else 0
		var y := b[i].to_int() if i < b.size() else 0
		if x != y:
			return x > y
	return false

#endregion

#region Check package

## Checks a package entirely in memory: { error, files }. "files" are paths in the add-on folder with their content.
## Exactly this checked content gets installed, the ZIP file is not read again afterwards.
static func check_package(path: String, expected: String) -> Dictionary:
	var directory := _read_directory(path)
	if directory.error:
		return { error = directory.error }
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return { error = "The ZIP file could not be opened." }
	var files := {}
	var seen := {}
	for entry_line: Dictionary in directory.entries:
		var name_: String = entry_line.name
		if not is_path_allowed(name_):
			zip.close()
			return { error = "Forbidden path in the package: %s" % name_.left(120).c_escape() }
		if name_.ends_with("/"):
			continue
		if seen.has(name_.to_lower()):
			zip.close()
			return { error = "Duplicate file in the package: %s" % name_ }
		seen[name_.to_lower()] = true
		var content := zip.read_file(name_)
		if content.size() != entry_line.size or _crc32(content) != entry_line.crc:
			zip.close()
			return { error = "Damaged file in the package: %s" % name_ }
		files[name_.trim_prefix(FOLDER)] = content
	zip.close()
	if not files.has("plugin.cfg") or not files.has("plugin.gd"):
		return { error = "The package does not contain the complete add-on." }
	var cfg := ConfigFile.new()
	if cfg.parse(files["plugin.cfg"].get_string_from_utf8()) != OK:
		return { error = "The plugin.cfg in the package could not be read." }
	var inside := read_version(str(cfg.get_value("plugin", "version", "")))
	if inside.is_empty() or is_newer(inside, expected) or is_newer(expected, inside):
		return { error = "The package contains version %s instead of %s." % [inside if inside else "?", expected] }
	return { error = "", files = files }


## Only simple paths below addons/terrain_editor/ are allowed.
static func is_path_allowed(name_: String) -> bool:
	if name_ in ["addons/", FOLDER]:
		return true
	if not name_.begins_with(FOLDER) or name_.length() > 240:
		return false
	for i in name_.length():
		if name_.unicode_at(i) < 32 or name_[i] in ["\\", ":", "*", "?", "\"", "<", ">", "|"]:
			return false
	for part in name_.trim_suffix("/").split("/"):
		# Windows strips trailing dots and spaces and has reserved names.
		if part.is_empty() or part.ends_with(".") or part.ends_with(" ") or part.begins_with(" "):
			return false
		var stem := part.get_slice(".", 0).to_upper()
		if stem in ["CON", "PRN", "AUX", "NUL"] or (stem.length() == 4 and stem.left(3) in ["COM", "LPT"] and stem[3].is_valid_int()):
			return false
	return true


## Reads the central directory at the end of the ZIP file itself to see names and checksums unaltered.
static func _read_directory(path: String) -> Dictionary:
	var broken := { error = "The ZIP file is damaged." }
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 22 or b.size() > MAX_PACKAGE:
		return broken
	var end_point := -1
	for i in range(b.size() - 22, maxi(b.size() - 65558, -1), -1):
		if b[i] == 0x50 and b.decode_u32(i) == 0x06054b50:
			end_point = i
			break
	if end_point < 0:
		return broken
	var count := b.decode_u16(end_point + 10)
	var here := b.decode_u32(end_point + 16)
	if count == 0 or count > MAX_FILES or here >= end_point:
		return broken
	var entries: Array[Dictionary] = []
	var sum_total := 0
	for k in count:
		if here + 46 > end_point or b.decode_u32(here) != 0x02014b50:
			return broken
		var length_m := b.decode_u16(here + 28)
		var further := here + 46 + length_m + b.decode_u16(here + 30) + b.decode_u16(here + 32)
		if further > end_point or b.decode_u16(here + 8) & 1:
			return broken # Truncated or encrypted.
		# Every file states its name twice. Checksums do not cover it, so compare both.
		var head := b.decode_u32(here + 42)
		if head + 30 + length_m > end_point or b.decode_u32(head) != 0x04034b50 or b.decode_u16(head + 26) != length_m \
				or b.slice(head + 30, head + 30 + length_m) != b.slice(here + 46, here + 46 + length_m):
			return broken
		var size := b.decode_u32(here + 24)
		sum_total += size
		if sum_total > MAX_UNPACKED:
			return { error = "The package is unexpectedly large when unpacked." }
		entries.append({
			name = b.slice(here + 46, here + 46 + length_m).get_string_from_utf8(),
			size = size, crc = b.decode_u32(here + 16),
		})
		here = further
	return { error = "", entries = entries }


static func _crc32(data: PackedByteArray) -> int:
	var lookup := PackedInt64Array()
	lookup.resize(256)
	for i in 256:
		var w := i
		for k in 8:
			w = (w >> 1) ^ 0xEDB88320 if w & 1 else w >> 1
		lookup[i] = w
	var crc := 0xFFFFFFFF
	for byte in data:
		crc = lookup[(crc ^ byte) & 0xFF] ^ (crc >> 8)
	return crc ^ 0xFFFFFFFF

#endregion

#region Install

## Replaces the add-on folder with the checked files. Empty text means success.
## If something fails, the old version is restored from the backup.
func install(files: Dictionary) -> String:
	var old := _list(target)
	var safe_copy := work.path_join("backup")
	_clear_out(safe_copy)
	for file in old:
		if not _write(safe_copy.path_join(file), FileAccess.get_file_as_bytes(target.path_join(file))):
			return "The old version could not be backed up. Nothing was changed."
	var succeeded := true
	var order := files.keys()
	# The version number comes last so that an aborted update does not count as finished.
	order.erase("plugin.cfg")
	order.append("plugin.cfg")
	for file: String in order:
		if not _write(target.path_join(file), files[file]):
			succeeded = false
			break
	if succeeded:
		for file in old:
			if not files.has(file) and DirAccess.remove_absolute(target.path_join(file)) != OK:
				succeeded = false
				break
	if succeeded:
		_remove_empty_folders(target)
		return ""
	if _restore_backup(old, safe_copy):
		return "The update could not be written; the old version has been restored. Check whether the folder addons/terrain_editor is write-protected or open in another program."
	return "The update failed, and the old version could not be fully restored. Close Godot and copy the contents of\n%s\nto addons/terrain_editor." % ProjectSettings.globalize_path(safe_copy)


func _restore_backup(old: PackedStringArray, safe_copy: String) -> bool:
	var good := true
	for file in _list(target):
		if not old.has(file):
			good = DirAccess.remove_absolute(target.path_join(file)) == OK and good
	for file in old:
		var content := FileAccess.get_file_as_bytes(safe_copy.path_join(file))
		if FileAccess.get_file_as_bytes(target.path_join(file)) != content or not FileAccess.file_exists(target.path_join(file)):
			good = _write(target.path_join(file), content) and good
	_remove_empty_folders(target)
	return good


## Writes a file and reads it back to verify it.
func _write(path: String, content: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(content)
	var good := file.get_error() == OK
	file.close()
	return good and FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) == content


## All files of a folder with relative paths. Links are not followed.
static func _list(folder: String, within := "") -> PackedStringArray:
	var out := PackedStringArray()
	var here := DirAccess.open(folder.path_join(within))
	if here == null:
		return out
	here.include_hidden = true
	for file in here.get_files():
		out.append(within.path_join(file))
	for below in here.get_directories():
		if not here.is_link(below):
			out.append_array(_list(folder, within.path_join(below)))
	return out


static func _remove_empty_folders(folder: String) -> void:
	for below in DirAccess.get_directories_at(folder):
		var path := folder.path_join(below)
		_remove_empty_folders(path)
		if DirAccess.get_files_at(path).is_empty() and DirAccess.get_directories_at(path).is_empty():
			DirAccess.remove_absolute(path)


static func _clear_out(folder: String) -> void:
	for file in _list(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	if DirAccess.dir_exists_absolute(folder):
		_remove_empty_folders(folder)

#endregion
