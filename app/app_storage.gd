extends RefCounted
## Remembers custom models and images on the device. Each part is a file named after the checksum of its
## content, see terrain_store.gd. Whatever has the same name is the same and is never loaded twice.

const Store := preload("res://addons/terrain_editor/terrain_store.gd")
const MAX_COUNT := 1024 * 1024 * 1024 ## Above this, whatever has gone unused the longest is thrown out.

var folder := "user://parts"


func _init(where := "") -> void:
	if where:
		folder = where
	DirAccess.make_dir_recursive_absolute(folder)


func has(name_: String) -> bool:
	return FileAccess.file_exists(_path(name_))


func missing(parts: Dictionary) -> PackedStringArray:
	return PackedStringArray(parts.keys().filter(func(k: Variant) -> bool: return _is_name(k) and not has(k)))


## Only accepts what matches its name. The file gets that name only once fully written, so a half-written one never remains.
func write(name_: String, content: PackedByteArray) -> bool:
	if not _is_name(name_) or Store.sum_total(content) != name_:
		return false
	var create_new := _path(name_) + ".new"
	var file := FileAccess.open(create_new, FileAccess.WRITE)
	if file == null or not file.store_buffer(content):
		return false
	file.close()
	return DirAccess.rename_absolute(create_new, _path(name_)) == OK


func read(name_: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_path(name_)) if _is_name(name_) and has(name_) else PackedByteArray()


## Cleans up. "needed" always stays; of everything else, the oldest goes first.
func tidy_up(needed: Dictionary, max_count := MAX_COUNT) -> void:
	var big := 0
	var other := []
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		if file.ends_with(".new"):
			DirAccess.remove_absolute(path)
			continue
		var size := FileAccess.get_size(path)
		big += size
		if not needed.has(file):
			other.append([FileAccess.get_modified_time(path), size, path])
	other.sort()
	for e: Array in other:
		if big <= max_count:
			break
		if DirAccess.remove_absolute(e[2]) == OK:
			big -= e[1]


func _path(name_: String) -> String:
	return folder.path_join(name_)


## The name comes from the network and becomes the file name.
static func _is_name(name_: Variant) -> bool:
	return name_ is String and name_.length() == 64 and name_.is_valid_hex_number()
