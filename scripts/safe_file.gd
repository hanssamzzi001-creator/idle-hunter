class_name SafeFile
extends RefCounted
## Crash-safe JSON files.
##
## Writing straight over a save file loses everything if the app is killed
## half-way (battery dies, Android closes it). Here a save goes to
## "<path>.tmp" first; only once that copy is complete does the old file
## become "<path>.bak" and the new one take its name. Reading tries the
## main file, then a finished .tmp, then the .bak, so at worst the player
## goes back one autosave (10 s), never to a fresh start.
##
## Same file names as before, so old saves keep loading.

const TMP := ".tmp"
const BAK := ".bak"


## Writes data as JSON. Returns false (and keeps the old file) on failure.
static func write_json(path: String, data: Variant) -> bool:
	var text := JSON.stringify(data)
	var tmp := path + TMP
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("SafeFile: cannot write %s (%s)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	# Read it back: a short or broken copy must never replace a good save.
	if not ok or FileAccess.get_file_as_string(tmp) != text:
		push_warning("SafeFile: %s did not write fully" % tmp)
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + BAK):
			DirAccess.remove_absolute(path + BAK)
		DirAccess.rename_absolute(path, path + BAK)
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_warning("SafeFile: rename to %s failed (%d)" % [path, err])
		return false
	return true


## The newest readable copy parsed as a Dictionary, or null if none is.
static func read_json(path: String) -> Variant:
	for p in [path, path + TMP, path + BAK]:
		if not FileAccess.file_exists(p):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if parsed is Dictionary:
			if p != path:
				push_warning("SafeFile: %s unreadable, using %s" % [path, p])
			return parsed
	return null


## Whether any copy (main, .tmp or .bak) is on disk.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + TMP) \
		or FileAccess.file_exists(path + BAK)


static func remove(path: String) -> void:
	for p in [path, path + TMP, path + BAK]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
