extends RefCounted

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true

const Diagnostics := preload("res://addons/gatepp/compiler/diagnostics.gd")

const FIXTURE_DIR := "res://tests/lsp_multi_overlay_fixture"
const PRIMARY := FIXTURE_DIR + "/primary.gatepp"
const CONTRIBUTOR := FIXTURE_DIR + "/contributor.gatepp"


func run() -> int:
	var failures := 0
	failures += int(not _test_unsaved_contributor_overlay())
	failures += int(not _test_document_group_paths())
	_fail_cleanup()
	if failures == 0:
		print("GATE++ LSP @multi overlays: all tests passed.")
		return 0
	else:
		push_error("GATE++ LSP @multi overlays: %d test(s) failed." % failures)
		return 1


func _test_unsaved_contributor_overlay() -> bool:
	var absolute_dir := ProjectSettings.globalize_path(FIXTURE_DIR)
	var make_error := DirAccess.make_dir_recursive_absolute(absolute_dir)
	if make_error != OK:
		return _report("creates @multi diagnostic fixture", false)
	var primary_file := FileAccess.open(PRIMARY, FileAccess.WRITE)
	if primary_file == null:
		return _report("creates @multi primary fixture", false)
	primary_file.store_string("extends RefCounted\nclass_name LspOverlayFixture\n@multi\n")
	primary_file.close()
	var contributor_file := FileAccess.open(CONTRIBUTOR, FileAccess.WRITE)
	if contributor_file == null:
		return _report("creates @multi contributor fixture", false)
	contributor_file.store_string("class_name LspOverlayFixture\nvar health = 100\n")
	contributor_file.close()

	var overlays := {
		CONTRIBUTOR: "class_name LspOverlayFixture\n@explicit\nvar health = 100\n"
	}
	var diagnostics := Diagnostics.of_document(PRIMARY, overlays)
	var mapped := false
	for diagnostic in diagnostics:
		if String(diagnostic.get("code", "")) == "GATEPP_EXPLICIT":
			mapped = String(diagnostic.get("path", "")) == CONTRIBUTOR \
				and int(diagnostic.get("line", 0)) == 3
			break
	return _report(
		"uses unsaved @multi contributor text and maps its diagnostic to the contributor",
		mapped
	)


func _test_document_group_paths() -> bool:
	var paths := Diagnostics.document_paths(PRIMARY, {})
	return _report(
		"identifies every source file in the @multi diagnostic group",
		paths.size() == 2 and paths[0] == PRIMARY and paths[1] == CONTRIBUTOR
	)


func _fail_cleanup() -> void:
	for path in [PRIMARY, CONTRIBUTOR]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE_DIR))


func _report(description: String, passed: bool) -> bool:
	if passed:
		print("PASS: ", description)
	else:
		push_error("FAIL: ", description)
	return passed
