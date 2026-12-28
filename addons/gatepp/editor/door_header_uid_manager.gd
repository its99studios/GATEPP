@tool
class_name GATEPPDoorHeaderUIDManager
extends RefCounted

const Builder := preload("res://addons/gatepp/compiler/builder.gd")


static func ensure_uid(path: String) -> int:
	var normalized_path := path.simplify_path()
	if not normalized_path.ends_with(".door") or not FileAccess.file_exists(normalized_path):
		return ResourceUID.INVALID_ID

	var sidecar_path := normalized_path + ".uid"
	var uid := ResourceUID.INVALID_ID
	if FileAccess.file_exists(sidecar_path):
		var sidecar := FileAccess.open(sidecar_path, FileAccess.READ)
		if sidecar != null:
			uid = ResourceUID.text_to_id(sidecar.get_as_text().strip_edges())
			sidecar.close()

	if uid != ResourceUID.INVALID_ID:
		if ResourceUID.has_id(uid):
			var registered_path := ResourceUID.get_id_path(uid).simplify_path()
			if registered_path != normalized_path:
				if FileAccess.file_exists(registered_path):
					uid = ResourceUID.INVALID_ID
				else:
					ResourceUID.remove_id(uid)
					ResourceUID.add_id(uid, normalized_path)
		else:
			ResourceUID.add_id(uid, normalized_path)

	if uid == ResourceUID.INVALID_ID:
		uid = ResourceUID.create_id()
		var sidecar := FileAccess.open(sidecar_path, FileAccess.WRITE)
		if sidecar == null:
			push_warning("GATE++: Could not create Door Header UID sidecar: %s" % sidecar_path)
			return ResourceUID.INVALID_ID
		sidecar.store_string(ResourceUID.id_to_text(uid) + "\n")
		sidecar.close()
		ResourceUID.add_id(uid, normalized_path)

	return uid


static func ensure_project_uids(root: String = "res://") -> Dictionary:
	var assigned := PackedStringArray()
	var failed := PackedStringArray()
	for path in Builder.find_door_files(root):
		var existed := FileAccess.file_exists(path + ".uid")
		var uid := ensure_uid(path)
		if uid == ResourceUID.INVALID_ID:
			failed.append(path)
		elif not existed:
			assigned.append(path)
	return {
		"success": failed.is_empty(),
		"assigned": assigned,
		"failed": failed
	}

