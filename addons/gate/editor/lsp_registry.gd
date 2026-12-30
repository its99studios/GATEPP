@tool
extends RefCounted

## Optional language-dialect providers registered by extensions such as GATE++.
## GATE owns the LSP transport; providers own the language-specific intelligence.

static var _providers: Dictionary = {}


static func register_provider(extension: String, provider: Object) -> bool:
	var key := extension.trim_prefix(".").to_lower()
	if key.is_empty() or key == "gate" or provider == null:
		return false
	_providers[key] = weakref(provider)
	return true


static func unregister_provider(extension: String, provider: Object) -> void:
	var key := extension.trim_prefix(".").to_lower()
	if not _providers.has(key):
		return
	var reference: WeakRef = _providers[key]
	var current: Object = reference.get_ref()
	if current == null or current == provider:
		_providers.erase(key)


static func has_provider(extension: String) -> bool:
	return provider_for_extension(extension) != null


static func provider_for_path(path: String) -> Object:
	return provider_for_extension(path.get_extension())


static func provider_for_extension(extension: String) -> Object:
	var key := extension.trim_prefix(".").to_lower()
	if not _providers.has(key):
		return null
	var reference: WeakRef = _providers[key]
	var provider: Object = reference.get_ref()
	if provider == null:
		_providers.erase(key)
	return provider
