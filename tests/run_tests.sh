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
	local log_file
	log_file="$(mktemp)"
	"$GODOT_BIN" --headless --path "$ROOT_DIR" --script "res://tests/$test_script" -- "$@" >"$log_file" 2>&1 &
	local godot_pid=$!

	# Godot can flood the terminal after a GDScript stack failure. Watch its
	# output and terminate the test process on the first overflow/underflow.
	while kill -0 "$godot_pid" 2>/dev/null; do
		if grep -Eq 'Stack overflow|Stack underflow' "$log_file"; then
			kill -TERM "$godot_pid" 2>/dev/null || true
			wait "$godot_pid" 2>/dev/null || true
			cat "$log_file"
			rm -f "$log_file"
			printf '\nGATE++ tests: stopped %s after the first stack error.\n' "$test_script" >&2
			return 1
		fi
		sleep 0.05
	done

	local status=0
	wait "$godot_pid" || status=$?
	cat "$log_file"
	rm -f "$log_file"
	return "$status"
}

run_test "test_function_converter.gd"
run_test "test_incomplete_function_converter.gd"
run_test "test_parameter_type_grouping.gd"
run_test "test_inferred_variable_converter.gd"
run_test "test_vector_shorthands.gd"
run_test "test_node_reference_shorthand.gd"
run_test "test_grouped_variable_converter.gd"
run_test "test_function_specific_constant_converter.gd"
run_test "test_door_header_processor.gd"
run_test "test_uid_literal_converter.gd"
run_test "test_tick_function_converter.gd"
run_test "test_tick_scheduler.gd"
run_test "test_tick_cycle_api_converter.gd"
run_test "test_tick_cycle_registry.gd"
run_test "test_tick_cycle_declaration_parser.gd"
run_test "test_incomplete_function_build.gd"
run_test "test_explicit_converter.gd"
run_test "test_access_modifier_converter.gd"
run_test "test_autoinit_converter.gd"
run_test "test_export_stats_converter.gd"
run_test "test_block_converter.gd"
run_test "test_strict_equality_converter.gd"
run_test "test_string_name_converter.gd"
run_test "test_power_operator_converter.gd"
run_test "test_float_division_converter.gd"
run_test "test_big_int.gd"
run_test "test_big_int_literal_converter.gd"
run_test "test_big_int_expression_converter.gd"
run_test "test_big_int_integration.gd"
run_test "test_multi_value_dictionary_converter.gd"
run_test "test_builder.gd"
run_test "test_error_annotations.gd"
run_test "test_resource_loader.gd" "disabled_load"
run_test "test_editor_integration.gd"

# Language-server protocol, document lifecycle, diagnostics and @multi overlays.
run_test "test_lsp_documents.gd"
run_test "test_diagnostics.gd"
run_test "test_lsp_protocol.gd"
run_test "test_lsp_native_documentation.gd"
run_test "test_lsp_server.gd"
run_test "test_lsp_multi_overlays.gd"
run_test "test_lsp_features.gd"
run_test "test_lsp_symbol_index.gd"
run_test "test_feature_defaults.gd"
run_test "test_feature_compilation.gd"

printf '\n=== Running editor restart smoke test ===\n'
GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"

printf '\nGATE++: all test suites passed.\n'
