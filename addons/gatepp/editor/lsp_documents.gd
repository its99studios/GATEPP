@tool
extends RefCounted

## Open .gatepp documents owned by one LSP connection.

const EXTENSIONS := ["gatepp", "door"]

class Document extends RefCounted:
	var uri: String
	var path: String
	var text: String
	var version: int

	func _init(p_uri: String, p_path: String, p_text: String, p_version: int) -> void:
		uri = p_uri
		path = p_path
		text = p_text
		version = p_version

var _open: Dictionary = {}

static func path_of(uri: String) -> Dictionary:
	if not uri.begins_with("file://"):
		return {"path": "", "fault": "Only file:// document URIs are supported."}
	var rest := uri.substr(7).uri_decode().replace("\\", "/")
	if rest.length() >= 3 and rest[0] == "/" and rest[2] == ":":
		rest = rest.substr(1)
	var full := rest.simplify_path()
	var root := ProjectSettings.globalize_path("res://").replace("\\", "/")
	if not root.ends_with("/"):
		root += "/"
	if full.length() < root.length() or full.substr(0, root.length()) != root:
		return {"path": "", "fault": "The document is outside the current Godot project."}
	var relative := full.substr(root.length())
	if relative.get_extension().to_lower() not in EXTENSIONS:
		return {"path": "", "fault": "GATE++ serves .gatepp and .door documents only."}
	return {"path": "res://" + relative, "fault": ""}

func open(uri: String, text: String, version: int) -> Dictionary:
	var found := path_of(uri)
	if found.fault != "":
		return found
	_open[found.path] = Document.new(uri, found.path, text, version)
	return found

func change(uri: String, text: String, version: int) -> Dictionary:
	var found := path_of(uri)
	if found.fault != "":
		return found
	if not _open.has(found.path):
		_open[found.path] = Document.new(uri, found.path, text, version)
	else:
		var doc: Document = _open[found.path]
		doc.text = text
		doc.version = version
	return found

func close(uri: String) -> Dictionary:
	var found := path_of(uri)
	if found.fault != "":
		return found
	_open.erase(found.path)
	return found

func is_open(path: String) -> bool:
	return _open.has(path)

func text_of(path: String) -> String:
	if _open.has(path):
		return (_open[path] as Document).text
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func uri_of(path: String) -> String:
	return (_open[path] as Document).uri if _open.has(path) else ""

func version_of(path: String) -> int:
	return (_open[path] as Document).version if _open.has(path) else 0

func paths() -> Array:
	return _open.keys()

func clear() -> void:
	_open.clear()
