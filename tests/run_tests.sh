#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	printf 'GATE++ tests: Godot executable not found: %s\n' "$GODOT_BIN" >&2
	printf 'Set GODOT_BIN to your Godot executable, for example: GODOT_BIN=godot-mono bash tests/run_tests.sh\n' >&2
	exit 127
fi

run_test() {
	local test_script="$1"
	shift
	printf '\n=== Running %s ===\n' "$test_script"
	"$GODOT_BIN" --headless --path "$ROOT_DIR" --script "res://tests/$test_script" -- "$@"
}

run_test "test_function_converter.gd"
run_test "test_incomplete_function_converter.gd"
run_test "test_incomplete_function_build.gd"
run_test "test_explicit_converter.gd"
run_test "test_access_modifier_converter.gd"
run_test "test_autoinit_converter.gd"
run_test "test_block_converter.gd"
run_test "test_strict_equality_converter.gd"
run_test "test_big_int.gd"
run_test "test_big_int_literal_converter.gd"
run_test "test_multi_value_dictionary_converter.gd"
run_test "test_builder.gd"
run_test "test_error_annotations.gd"
run_test "test_resource_loader.gd" "disabled_load"
run_test "test_editor_integration.gd"

# Language-server protocol, document lifecycle, diagnostics and @multi overlays.
run_test "test_lsp_documents.gd"
run_test "test_diagnostics.gd"
run_test "test_lsp_protocol.gd"
run_test "test_lsp_server.gd"
run_test "test_lsp_multi_overlays.gd"
run_test "test_lsp_features.gd"
run_test "test_feature_defaults.gd"
run_test "test_feature_compilation.gd"

printf '\n=== Running editor restart smoke test ===\n'
GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"

printf '\nGATE++: all test suites passed.\n'
