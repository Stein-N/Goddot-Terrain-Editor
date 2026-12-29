extends SceneTree
## Checks the update button against a test server on this machine. Never goes online.
## Usage: godot --headless --path . --script res://tests/test_updater.gd

const Updater := preload("res://addons/terrain_editor/updater.gd")
const SPACE := "user://update_test"

var _error := 0
var _count := 0
var _server := TCPServer.new()
var _open: Array = []
var _responses := {} ## Path -> [code, extra header, content]
var _basis := ""
var _a: Updater


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_server.listen(0, "127.0.0.1")
	_basis = "http://127.0.0.1:%d" % _server.get_local_port()
	process_frame.connect(_serve)
	Updater._clear_out(SPACE)
	_a = Updater.new()
	_a.api = _basis + "/latest"
	_a.package_source = _basis + "/download/"
	_a.target = SPACE + "/project_dir/addons/terrain_editor"
	_a.work = SPACE + "/work"
	root.add_child(_a)
	_check_versions()
	_check_paths()
	_check_packages()
	await _check_queries()
	await _check_download()
	await _check_web_page()
	_check_installation()
	_a.queue_free()
	await process_frame
	Updater._clear_out(SPACE)
	print("%d of %d checks passed" % [_count - _error, _count])
	quit(1 if _error else 0)


func _check(good: bool, what: String) -> void:
	_count += 1
	if not good:
		_error += 1
	print("  %s  %s" % ["ok    " if good else "ERROR", what])


#region Test server

func _serve() -> void:
	while _server.is_connection_available():
		_open.append([_server.take_connection(), ""])
	for v: Array in _open.duplicate():
		var s: StreamPeerTCP = v[0]
		s.poll()
		if s.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_open.erase(v)
			continue
		if s.get_available_bytes() > 0:
			v[1] += s.get_utf8_string(s.get_available_bytes())
		if not v[1].contains("\r\n\r\n"):
			continue
		var path: String = v[1].get_slice(" ", 1)
		var a: Array = _responses.get(path, [404, [], "{}".to_utf8_buffer()])
		var head := "HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n" % [a[0], a[2].size()]
		for z: String in a[1]:
			head += z + "\r\n"
		s.put_data((head + "\r\n").to_utf8_buffer())
		s.put_data(a[2])
		_open.erase(v)


func _release(version: String, more := {}) -> void:
	var package := { name = "godot_terrain_editor.zip", browser_download_url = _basis + "/download/godot_terrain_editor.zip" }
	package.merge(more, true)
	_responses["/latest"] = [200, [], JSON.stringify({ tag_name = version, body = "Fresh: everything", assets = [{ name = "Source code" }, package] }).to_utf8_buffer()]

#endregion

func _zip(files: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(SPACE)
	var path := SPACE + "/test.zip"
	var z := ZIPPacker.new()
	z.open(path)
	for name_: String in files:
		z.start_file(name_)
		z.write_file(files[name_] if files[name_] is PackedByteArray else str(files[name_]).to_utf8_buffer())
		z.close_file()
	z.close()
	return path


func _content(version: String, more := {}) -> Dictionary:
	var d := {
		"addons/terrain_editor/plugin.cfg": "[plugin]\nname=\"x\"\nversion=\"%s\"\nscript=\"plugin.gd\"\n" % version,
		"addons/terrain_editor/plugin.gd": "@tool\nextends EditorPlugin\n",
		"addons/terrain_editor/below/create_new.txt": "new " + "x".repeat(4000),
	}
	d.merge(more, true)
	return d


func _check_versions() -> void:
	print("Versions")
	_check(Updater.is_newer("1.10", "1.9") and not Updater.is_newer("1.9", "1.10"), "1.10 is newer than 1.9")
	_check(Updater.is_newer("v2.0.0", "1.99.99") and Updater.is_newer("1.5.1", "1.5") and not Updater.is_newer("1.5.0", "1.5"), "v2.0.0 > 1.99.99, 1.5.1 > 1.5, 1.5.0 = 1.5")
	_check(Updater.read_version("v1.2.3") == "1.2.3" and Updater.read_version("new") == "" and Updater.read_version("1.2; rm") == "", "Only real version numbers count")


func _check_paths() -> void:
	print("Paths")
	var good := ["addons/", "addons/terrain_editor/", "addons/terrain_editor/plugin.cfg", "addons/terrain_editor/icons/a.svg.import"]
	var bad := ["", "/", "project.godot", "terrain_objects/x.tres", "addons/other_item/x.gd", "addons/terrain_editor", "addons/terrain_editor/../../project.godot", "addons/terrain_editor/..", "addons/terrain_editor/a/../../b", "/addons/terrain_editor/x", "C:/addons/terrain_editor/x", "addons/terrain_editor/C:x", "addons\\terrain_editor\\x", "addons/terrain_editor/..\\..\\x", "addons/terrain_editor//x", "addons/terrain_editor/./x", "addons/terrain_editor/x.gd ", "addons/terrain_editor/x.gd.", "addons/terrain_editor/.. /x", "addons/terrain_editor/NUL.txt", "addons/terrain_editor/com1", "addons/terrain_editor/a\nb", "addons/terrain_editor_boese/x", "ADDONS/terrain_editor/x"]
	_check(good.all(Updater.is_path_allowed), "Normal paths are allowed")
	var through := bad.filter(Updater.is_path_allowed)
	_check(through.is_empty(), "%d dangerous paths are rejected %s" % [bad.size(), through if through else ""])


func _check_packages() -> void:
	print("Packages")
	var p := Updater.check_package(_zip(_content("1.6.0")), "1.6.0")
	_check(p.error == "" and p.files.size() == 3 and p.files["below/create_new.txt"].get_string_from_utf8().begins_with("new"), "A good package passes")
	for drop: Array in [["project.godot", "foreign file"], ["addons/terrain_editor/../../boese.gd", "escape with .."], ["terrain_objects/custom_one.tres", "terrain_objects"], ["addons/terrain_editor/PLUGIN.GD", "duplicate file in different spelling"]]:
		p = Updater.check_package(_zip(_content("1.6.0", { drop[0]: "x" })), "1.6.0")
		_check(p.error != "" and not p.has("files"), "Rejected: %s" % drop[1])
	_check(Updater.check_package(_zip(_content("1.4.0")), "1.6.0").error.contains("1.4.0 instead of 1.6.0"), "Rejected: wrong version in the package")
	var without := _content("1.6.0")
	without.erase("addons/terrain_editor/plugin.gd")
	_check(Updater.check_package(_zip(without), "1.6.0").error.contains("complete add-on"), "Rejected: plugin.gd is missing")
	var good := FileAccess.get_file_as_bytes(_zip(_content("1.6.0")))
	var through := 0
	# Flip one byte in many places: either it is noticed or the content is unchanged anyway.
	var target_value: Dictionary = Updater.check_package(_write_zip(good), "1.6.0").files
	Engine.print_error_messages = false
	for i in range(0, good.size(), 3):
		var broken := good.duplicate()
		broken[i] ^= 0x5a
		p = Updater.check_package(_write_zip(broken), "1.6.0")
		if p.error == "" and p.files != target_value:
			through += 1
	Engine.print_error_messages = true
	_check(through == 0, "No flipped byte changes the content unnoticed (%d places)" % (good.size() / 3))
	_check(Updater.check_package(_write_zip(good.slice(0, good.size() / 2)), "1.6.0").error != "", "Rejected: truncated file")
	_check(Updater.check_package(_write_zip("<html>Error</html>".to_utf8_buffer()), "1.6.0").error != "", "Rejected: not a ZIP at all")


func _write_zip(bytes: PackedByteArray) -> String:
	var path := SPACE + "/raw.zip"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return path


func _check_queries() -> void:
	print("Replies from GitHub")
	_responses.clear()
	var i := await _a.query_release()
	_check(i.error.contains("No release has been published"), "Missing release: " + i.error)
	_responses["/latest"] = [403, ["X-RateLimit-Remaining: 0", "X-RateLimit-Reset: 1800000000"], "{}".to_utf8_buffer()]
	i = await _a.query_release()
	_check(i.error.contains("work again from"), "Anfragelimit: " + i.error)
	_responses["/latest"] = [500, [], PackedByteArray()]
	i = await _a.query_release()
	_check(i.error.contains("500"), "Serverfehler: " + i.error)
	_responses["/latest"] = [200, [], "not json".to_utf8_buffer()]
	i = await _a.query_release()
	_check(i.error.contains("could not be read"), "Unreadable reply: " + i.error)
	_release("v1.6.0", { name = "other_item.zip" })
	i = await _a.query_release()
	_check(i.error.contains("does not contain a package"), "Package missing: " + i.error)
	_release("v1.6.0", { browser_download_url = "http://boese.example/godot_terrain_editor.zip" })
	i = await _a.query_release()
	_check(i.error.contains("unexpected address"), "Foreign address: " + i.error)
	_release("v1.6.0")
	i = await _a.query_release()
	_check(i.error == "" and i.version == "1.6.0" and i.notes == "Fresh: everything", "New release is read")
	var real := _a.api
	_a.api = "http://127.0.0.1:1/latest"
	i = await _a.query_release()
	_check(i.error.contains("internet connection"), "No network: " + i.error)
	_a.api = real


func _check_download() -> void:
	print("Download")
	var bytes := FileAccess.get_file_as_bytes(_zip(_content("1.6.0")))
	_responses["/download/godot_terrain_editor.zip"] = [200, [], bytes]
	var hasher := FileAccess.get_sha256(SPACE + "/test.zip")
	_release("v1.6.0", { size = bytes.size(), digest = "sha256:" + hasher })
	var l := await _a.load_up(await _a.query_release())
	_check(l.error == "" and FileAccess.get_file_as_bytes(l.path) == bytes, "Package arrives unchanged")
	_release("v1.6.0", { size = bytes.size(), digest = "sha256:" + "0".repeat(64) })
	l = await _a.load_up(await _a.query_release())
	_check(l.error.contains("checksum"), "Wrong checksum: " + l.error)
	_release("v1.6.0", { size = bytes.size() + 5 })
	l = await _a.load_up(await _a.query_release())
	_check(l.error.contains("incomplete"), "Wrong size: " + l.error)
	_responses.erase("/download/godot_terrain_editor.zip")
	l = await _a.load_up(await _a.query_release())
	_check(l.error.contains("404"), "Package not there: " + l.error)


## The page for the tablet must match the installed version, not the latest one.
func _check_web_page() -> void:
	print("Page for the tablet")
	_create_old_version()
	_a.web_page = SPACE + "/web_page"
	_a.development = SPACE + "/does_not_exist"
	var bytes := FileAccess.get_file_as_bytes(_zip({ "index.html": "<h1>MapSide</h1>" }))
	var asset := { name = Updater.WEB_PACKAGE, browser_download_url = _basis + "/download/" + Updater.WEB_PACKAGE, size = bytes.size(), digest = "sha256:" + FileAccess.get_sha256(SPACE + "/test.zip") }
	var l := await _a.load_web_page()
	_check(l.error != "", "No release for this version: " + l.error)
	_responses["/tags/v1.5.0"] = [200, [], JSON.stringify({ tag_name = "v1.5.0", assets = [{ name = Updater.PACKAGE }, asset] }).to_utf8_buffer()]
	_responses["/download/" + Updater.WEB_PACKAGE] = [200, [], "broken".to_utf8_buffer()]
	l = await _a.load_web_page()
	_check(l.error != "" and not FileAccess.file_exists(_a.web_page + "/1.5.0.zip"), "A broken download is not left behind: " + l.error)
	_responses["/download/" + Updater.WEB_PACKAGE] = [200, [], bytes]
	_a._write(_a.web_page + "/1.4.0.zip", "old".to_utf8_buffer())
	l = await _a.load_web_page()
	_check(l.error == "" and FileAccess.get_file_as_bytes(l.path) == bytes, "Loads the page for the installed version %s" % l.error)
	_check(not FileAccess.file_exists(_a.web_page + "/1.4.0.zip"), "Pages of older versions are gone")
	_responses.erase("/tags/v1.5.0")
	l = await _a.load_web_page()
	_check(l.error == "", "The second time it works without a network")
	_responses.clear()


func _create_old_version() -> void:
	Updater._clear_out(SPACE + "/project_dir")
	for file: Array in [["plugin.cfg", "[plugin]\nversion=\"1.5.0\"\n"], ["plugin.gd", "old"], ["stale.gd", "get rid of it"], ["old_folder/x.txt", "get rid of it"]]:
		_a._write(_a.target.path_join(file[0]), file[1].to_utf8_buffer())
	_a._write(SPACE + "/project_dir/terrain_objects/custom_one.tres", "meins".to_utf8_buffer())
	_a._write(SPACE + "/project_dir/map.res", "map".to_utf8_buffer())


func _state() -> Dictionary:
	var out := {}
	for file in Updater._list(SPACE + "/project_dir"):
		out[file] = FileAccess.get_file_as_string(SPACE + "/project_dir/" + file)
	return out


func _check_installation() -> void:
	print("Installing")
	_create_old_version()
	var files: Dictionary = Updater.check_package(_zip(_content("1.6.0")), "1.6.0").files
	_check(_a.version() == "1.5.0" and _a.install(files) == "" and _a.version() == "1.6.0", "1.5.0 becomes 1.6.0")
	var now := _state()
	_check(not now.has("addons/terrain_editor/stale.gd") and not DirAccess.dir_exists_absolute(_a.target + "/old_folder"), "Obsolete files and empty folders are gone")
	_check(now["terrain_objects/custom_one.tres"] == "meins" and now["map.res"] == "map", "terrain_objects and maps are untouched")
	_check(FileAccess.get_file_as_string(_a.work + "/backup/plugin.gd") == "old", "The old version is in the backup")

	_create_old_version()
	var previous := _state()
	# A folder with content is in the way of a file, so writing fails halfway through.
	_a._write(_a.target + "/zz_blockiert.gd/x", "x".to_utf8_buffer())
	previous = _state()
	var with_block := files.duplicate()
	with_block["zz_blockiert.gd"] = "new".to_utf8_buffer()
	var error := _a.install(with_block)
	_check(error.contains("has been restored") and _state() == previous and _a.version() == "1.5.0", "After a write error everything is as before")

	_a.development = SPACE + "/project_dir/map.res"
	_check(_a.is_development_project(), "The development project is recognized")
	_a.development = "res://tools/does_not_exist.gd"
	_check(not _a.is_development_project(), "Normal projects are not")
	_check(Updater.REPO == "Stein-N/Goddot-Terrain-Editor", "The real address points to the right repository")
