@tool
class_name GATEPPAutoloadRegistry
extends RefCounted


static func get_autoload_name(source_path: String) -> String:
	return source_path.get_file().get_basename()


static func register_autoload(autoload_name: String, script_path: String, force: bool = false) -> Dictionary:
	if autoload_name.is_empty() or script_path.is_empty():
		return {"success": false, "changed": false, "message": "Autoload name and script path must not be empty."}

	var setting_path := "autoload/" + autoload_name
	if not ProjectSettings.has_setting(setting_path):
		var normalized_name := _normalize_autoload_name(autoload_name)
		var matching_settings := PackedStringArray()
		for property in ProjectSettings.get_property_list():
			var property_name := String(property.get("name", ""))
			if not property_name.begins_with("autoload/"):
				continue
			var existing_name := property_name.trim_prefix("autoload/")
			if _normalize_autoload_name(existing_name) == normalized_name:
				matching_settings.append(property_name)
		if matching_settings.size() > 1:
			return {
				"success": false,
				"changed": false,
				"message": "Multiple existing autoload names match '%s' when ignoring case and separators." % autoload_name
			}
		if matching_settings.size() == 1:
			setting_path = matching_settings[0]

	var requested_path := script_path.simplify_path()
	var existing_value := String(ProjectSettings.get_setting(setting_path, ""))
	var existing_path := existing_value.trim_prefix("*")

	var resolved_existing_path := _resolve_existing_path(existing_path)
	var stale_uid := existing_path.begins_with("uid://") and (
		resolved_existing_path.is_empty() or not FileAccess.file_exists(resolved_existing_path)
	)
	if not existing_value.is_empty() and resolved_existing_path != requested_path and not stale_uid:
		return {
			"success": false,
			"changed": false,
			"message": "The autoload name '%s' is already assigned to %s." % [autoload_name, existing_path]
		}

	var desired_value := requested_path
	if force or existing_value.begins_with("*"):
		desired_value = "*" + requested_path

	if existing_value == desired_value:
		return {"success": true, "changed": false, "message": ""}

	ProjectSettings.set_setting(setting_path, desired_value)
	return {"success": true, "changed": true, "message": ""}


static func _resolve_existing_path(path: String) -> String:
	if not path.begins_with("uid://"):
		return path.simplify_path()

	var uid := ResourceUID.text_to_id(path)
	if uid == ResourceUID.INVALID_ID or not ResourceUID.has_id(uid):
		return ""
	return ResourceUID.get_id_path(uid).simplify_path()


static func _normalize_autoload_name(value: String) -> String:
	return value.to_lower().replace("_", "").replace("-", "")
