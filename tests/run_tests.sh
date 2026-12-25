#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
DEFAULT_JOBS=4

usage() {
	printf 'Usage: GODOT_BIN=godot-mono bash tests/run_tests.sh [jobs]\n' >&2
	printf '       jobs must be a positive integer (default: %s).\n' "$DEFAULT_JOBS" >&2
}

if (( $# > 1 )); then
	usage
	exit 2
fi

JOBS="${1:-$DEFAULT_JOBS}"
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
	printf 'GATE++ tests: invalid job count: %s\n' "$JOBS" >&2
	usage
	exit 2
fi

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	printf 'GATE++ tests: Godot executable not found: %s\n' "$GODOT_BIN" >&2
	printf 'Set GODOT_BIN to your Godot executable, for example: GODOT_BIN=godot-mono bash tests/run_tests.sh\n' >&2
	exit 127
fi

# The monitor preserves the existing stack-overflow safeguard for both legacy
# and persistent-worker processes without allowing one failed suite to hide other
# failures in the same batch.
run_one() {
	local test_script="$1"
	local log_file="$2"
	shift 2

	"$GODOT_BIN" --headless --path "$ROOT_DIR" --script "res://tests/$test_script" -- "$@" >>"$log_file" 2>&1 &
	local godot_pid=$!

	while kill -0 "$godot_pid" 2>/dev/null; do
		if grep -Eq 'Stack overflow|Stack underflow' "$log_file"; then
			kill -TERM "$godot_pid" 2>/dev/null || true
			wait "$godot_pid" 2>/dev/null || true
			printf '\nGATE++ tests: stopped %s after the first stack error.\n' "$test_script" >>"$log_file"
			return 1
		fi
		sleep 0.05
	done

	local status=0
	wait "$godot_pid" || status=$?
	return "$status"
}

# Arguments after the label are suite entries. Each entry is a script name,
# optionally followed by | and its single test argument.
run_batch() {
	local batch_jobs="$1"
	local batch_name="$2"
	shift 2
	local -a entries=( "$@" )
	local start=0
	local batch_failed=0

	while (( start < ${#entries[@]} )); do
		local -a pids=()
		local -a names=()
		local -a logs=()
		local end=$(( start + batch_jobs ))
		if (( end > ${#entries[@]} )); then
			end=${#entries[@]}
		fi

		# Suites may request an exclusive round with GATEPP_TEST_MODE := "isolated".
		# Suites without metadata retain the existing batch behavior.
		local current_script="${entries[start]%%|*}"
		if grep -Eq '^const GATEPP_TEST_MODE := "isolated"$' "$ROOT_DIR/tests/$current_script"; then
			end=$(( start + 1 ))
		else
			for (( i=start+1; i<end; i++ )); do
				local candidate="${entries[i]%%|*}"
				if grep -Eq '^const GATEPP_TEST_MODE := "isolated"$' "$ROOT_DIR/tests/$candidate"; then
					end=$i
					break
				fi
			done
		fi
		printf '\n=== %s: launching %d Godot instance(s) (limit %s) ===\n' "$batch_name" "$(( end - start ))" "$batch_jobs"

		for (( i=start; i<end; i++ )); do
			local entry="${entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then
				test_argument="${entry#*|}"
			fi
			local log_file
			log_file="$(mktemp)"
			local -a test_args=()
			if [[ -n "$test_argument" ]]; then
				test_args=( "$test_argument" )
			fi

			printf '  START %s\n' "$test_script"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids+=( "$!" )
			names+=( "$test_script" )
			logs+=( "$log_file" )
		done

		# Wait for every suite in this wave before deciding whether to continue.
		local wave_failed=0
		for (( i=0; i<${#pids[@]}; i++ )); do
			local status=0
			wait "${pids[i]}" || status=$?
			printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
			cat "${logs[i]}"
			rm -f "${logs[i]}"
			if (( status != 0 )); then
				wave_failed=1
				batch_failed=1
			fi
		done

		if (( wave_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		start=$end
	done

	return "$batch_failed"
}

printf 'GATE++ test runner: %s concurrent job(s) maximum.\n' "$JOBS"

# Persistent workers keep one Godot process alive while it executes multiple
# compatible suites. Each worker receives a lane of suites and stops its lane
# on the first failure; the runner waits for every worker before continuing.
run_persistent_batch() {
	local batch_name="$1"
	shift
	local -a entries=( "$@" )
	local worker_count="$JOBS"
	if (( worker_count > ${#entries[@]} )); then
		worker_count=${#entries[@]}
	fi
	if (( worker_count > 1 )); then
		local reuse_limit=$(( (${#entries[@]} + 1) / 2 ))
		if (( worker_count > reuse_limit )); then worker_count=$reuse_limit; fi
	fi
	local -a lanes=()
	for (( i=0; i<worker_count; i++ )); do lanes[i]=""; done
	for (( i=0; i<${#entries[@]}; i++ )); do
		local lane=$(( i % worker_count ))
		lanes[lane]+="${lanes[lane]:+ }${entries[i]}"
	done

	local -a pids=() names=() logs=()
	printf '\n=== %s: launching %d persistent worker(s) ===\n' "$batch_name" "$worker_count"
	for (( i=0; i<worker_count; i++ )); do
		local log_file
		log_file="$(mktemp)"
		local -a lane_args=()
		read -r -a lane_args <<< "${lanes[i]}"
		printf '  START worker %d (%d suite(s))\n' "$((i + 1))" "${#lane_args[@]}"
		run_one "test_worker.gd" "$log_file" "${lane_args[@]}" &
		pids+=( "$!" ); names+=( "worker $((i + 1))" ); logs+=( "$log_file" )
	done

	local failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
		cat "${logs[i]}"; rm -f "${logs[i]}"
		if (( status != 0 )); then failed=1; fi
	done
	if (( failed != 0 )); then
		printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
		return 1
	fi
}

# Initial persistent-worker suites. Their RefCounted run() interface allows
# multiple suites to execute in one Godot process.
run_persistent_batch "Persistent compiler unit tests" \
	"test_access_modifier_converter.gd" \
	"test_string_name_converter.gd" \
	"test_power_operator_converter.gd"

# Pure converter/unit suites: these operate on in-memory source and are safe
# to run concurrently in separate Godot processes.
run_batch "$JOBS" "Compiler unit tests" \
	"test_function_converter.gd" \
	"test_incomplete_function_converter.gd" \
	"test_parameter_type_grouping.gd" \
	"test_inferred_variable_converter.gd" \
	"test_vector_shorthands.gd" \
	"test_node_reference_shorthand.gd" \
	"test_grouped_variable_converter.gd" \
	"test_function_specific_constant_converter.gd" \
	"test_door_header_processor.gd" \
	"test_uid_literal_converter.gd" \
	"test_tick_function_converter.gd" \
	"test_tick_cycle_api_converter.gd" \
	"test_tick_cycle_declaration_parser.gd" \
	"test_explicit_converter.gd" \
	"test_autoinit_converter.gd" \
	"test_export_stats_converter.gd" \
	"test_block_converter.gd" \
	"test_strict_equality_converter.gd" \
	"test_big_int.gd" \
	"test_big_int_literal_converter.gd" \
	"test_big_int_expression_converter.gd" \
	"test_multi_value_dictionary_converter.gd" \
	"test_error_annotations.gd"

# These suites touch shared project/user:// files or exercise integration
# behavior, so they still get fresh Godot instances but run one at a time.
run_batch 1 "Stateful compiler and builder tests" \
	"test_tick_scheduler.gd" \
	"test_tick_cycle_registry.gd" \
	"test_incomplete_function_build.gd" \
	"test_big_int_integration.gd" \
	"test_builder.gd"

run_batch 1 "Resource and editor integration tests" \
	"test_resource_loader.gd|disabled_load" \
	"test_editor_integration.gd"

# LSP suites are isolated as well. Keep them serial until their fixture and
# port usage has been explicitly proven safe for parallel execution.
run_batch 1 "Language-server tests" \
	"test_lsp_documents.gd" \
	"test_diagnostics.gd" \
	"test_lsp_protocol.gd" \
	"test_lsp_native_documentation.gd" \
	"test_lsp_server.gd" \
	"test_lsp_multi_overlays.gd" \
	"test_lsp_features.gd" \
	"test_lsp_symbol_index.gd" \
	"test_feature_defaults.gd" \
	"test_feature_compilation.gd"

printf '\n=== Running editor restart smoke test ===\n'
GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"

printf '\nGATE++: all test suites passed.\n'
 "$ROOT_DIR/tests/$current_script"; then
			end=$(( start + 1 ))
		else
			for (( i=start+1; i<end; i++ )); do
				local candidate="${entries[i]%%|*}"
				if grep -Eq '^const GATEPP_TEST_MODE := "isolated"

		printf '\n=== %s: launching %d Godot instance(s) (limit %s) ===\n' "$batch_name" "$(( end - start ))" "$batch_jobs"

		for (( i=start; i<end; i++ )); do
			local entry="${entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then
				test_argument="${entry#*|}"
			fi
			local log_file
			log_file="$(mktemp)"
			local -a test_args=()
			if [[ -n "$test_argument" ]]; then
				test_args=( "$test_argument" )
			fi

			printf '  START %s\n' "$test_script"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids+=( "$!" )
			names+=( "$test_script" )
			logs+=( "$log_file" )
		done

		# Wait for every suite in this wave before deciding whether to continue.
		local wave_failed=0
		for (( i=0; i<${#pids[@]}; i++ )); do
			local status=0
			wait "${pids[i]}" || status=$?
			printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
			cat "${logs[i]}"
			rm -f "${logs[i]}"
			if (( status != 0 )); then
				wave_failed=1
				batch_failed=1
			fi
		done

		if (( wave_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		start=$end
	done

	return "$batch_failed"
}

printf 'GATE++ test runner: %s concurrent job(s) maximum.\n' "$JOBS"

# Persistent workers keep one Godot process alive while it executes multiple
# compatible suites. Each worker receives a lane of suites and stops its lane
# on the first failure; the runner waits for every worker before continuing.
run_persistent_batch() {
	local batch_name="$1"
	shift
	local -a entries=( "$@" )
	local worker_count="$JOBS"
	if (( worker_count > ${#entries[@]} )); then
		worker_count=${#entries[@]}
	fi
	local -a lanes=()
	for (( i=0; i<worker_count; i++ )); do lanes[i]=""; done
	for (( i=0; i<${#entries[@]}; i++ )); do
		local lane=$(( i % worker_count ))
		lanes[lane]+="${lanes[lane]:+ }${entries[i]}"
	done

	local -a pids=() names=() logs=()
	printf '\n=== %s: launching %d persistent worker(s) ===\n' "$batch_name" "$worker_count"
	for (( i=0; i<worker_count; i++ )); do
		local log_file
		log_file="$(mktemp)"
		local -a lane_args=()
		read -r -a lane_args <<< "${lanes[i]}"
		printf '  START worker %d (%d suite(s))\n' "$((i + 1))" "${#lane_args[@]}"
		run_one "test_worker.gd" "$log_file" "${lane_args[@]}" &
		pids+=( "$!" ); names+=( "worker $((i + 1))" ); logs+=( "$log_file" )
	done

	local failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
		cat "${logs[i]}"; rm -f "${logs[i]}"
		if (( status != 0 )); then failed=1; fi
	done
	if (( failed != 0 )); then
		printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
		return 1
	fi
}

# Initial persistent-worker suites. Their RefCounted run() interface allows
# multiple suites to execute in one Godot process.
run_persistent_batch "Persistent compiler unit tests" \\
	"test_power_operator_converter.gd"

# Pure converter/unit suites: these operate on in-memory source and are safe
# to run concurrently in separate Godot processes.
run_batch "$JOBS" "Compiler unit tests" \
	"test_function_converter.gd" \
	"test_incomplete_function_converter.gd" \
	"test_parameter_type_grouping.gd" \
	"test_inferred_variable_converter.gd" \
	"test_vector_shorthands.gd" \
	"test_node_reference_shorthand.gd" \
	"test_grouped_variable_converter.gd" \
	"test_function_specific_constant_converter.gd" \
	"test_door_header_processor.gd" \
	"test_uid_literal_converter.gd" \
	"test_tick_function_converter.gd" \
	"test_tick_cycle_api_converter.gd" \
	"test_tick_cycle_declaration_parser.gd" \
	"test_explicit_converter.gd" \
	"test_autoinit_converter.gd" \
	"test_export_stats_converter.gd" \
	"test_block_converter.gd" \
	"test_strict_equality_converter.gd" \
	"test_big_int.gd" \
	"test_big_int_literal_converter.gd" \
	"test_big_int_expression_converter.gd" \
	"test_multi_value_dictionary_converter.gd" \
	"test_error_annotations.gd"

# These suites touch shared project/user:// files or exercise integration
# behavior, so they still get fresh Godot instances but run one at a time.
run_batch 1 "Stateful compiler and builder tests" \
	"test_tick_scheduler.gd" \
	"test_tick_cycle_registry.gd" \
	"test_incomplete_function_build.gd" \
	"test_big_int_integration.gd" \
	"test_builder.gd"

run_batch 1 "Resource and editor integration tests" \
	"test_resource_loader.gd|disabled_load" \
	"test_editor_integration.gd"

# LSP suites are isolated as well. Keep them serial until their fixture and
# port usage has been explicitly proven safe for parallel execution.
run_batch 1 "Language-server tests" \
	"test_lsp_documents.gd" \
	"test_diagnostics.gd" \
	"test_lsp_protocol.gd" \
	"test_lsp_native_documentation.gd" \
	"test_lsp_server.gd" \
	"test_lsp_multi_overlays.gd" \
	"test_lsp_features.gd" \
	"test_lsp_symbol_index.gd" \
	"test_feature_defaults.gd" \
	"test_feature_compilation.gd"

printf '\n=== Running editor restart smoke test ===\n'
GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"

printf '\nGATE++: all test suites passed.\n'
 "$ROOT_DIR/tests/$candidate"; then
					end=$i
					break
				fi
			done
		fi

		printf '\n=== %s: launching %d Godot instance(s) (limit %s) ===\n' "$batch_name" "$(( end - start ))" "$batch_jobs"

		for (( i=start; i<end; i++ )); do
			local entry="${entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then
				test_argument="${entry#*|}"
			fi
			local log_file
			log_file="$(mktemp)"
			local -a test_args=()
			if [[ -n "$test_argument" ]]; then
				test_args=( "$test_argument" )
			fi

			printf '  START %s\n' "$test_script"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids+=( "$!" )
			names+=( "$test_script" )
			logs+=( "$log_file" )
		done

		# Wait for every suite in this wave before deciding whether to continue.
		local wave_failed=0
		for (( i=0; i<${#pids[@]}; i++ )); do
			local status=0
			wait "${pids[i]}" || status=$?
			printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
			cat "${logs[i]}"
			rm -f "${logs[i]}"
			if (( status != 0 )); then
				wave_failed=1
				batch_failed=1
			fi
		done

		if (( wave_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		start=$end
	done

	return "$batch_failed"
}

printf 'GATE++ test runner: %s concurrent job(s) maximum.\n' "$JOBS"

# Persistent workers keep one Godot process alive while it executes multiple
# compatible suites. Each worker receives a lane of suites and stops its lane
# on the first failure; the runner waits for every worker before continuing.
run_persistent_batch() {
	local batch_name="$1"
	shift
	local -a entries=( "$@" )
	local worker_count="$JOBS"
	if (( worker_count > ${#entries[@]} )); then
		worker_count=${#entries[@]}
	fi
	local -a lanes=()
	for (( i=0; i<worker_count; i++ )); do lanes[i]=""; done
	for (( i=0; i<${#entries[@]}; i++ )); do
		local lane=$(( i % worker_count ))
		lanes[lane]+="${lanes[lane]:+ }${entries[i]}"
	done

	local -a pids=() names=() logs=()
	printf '\n=== %s: launching %d persistent worker(s) ===\n' "$batch_name" "$worker_count"
	for (( i=0; i<worker_count; i++ )); do
		local log_file
		log_file="$(mktemp)"
		local -a lane_args=()
		read -r -a lane_args <<< "${lanes[i]}"
		printf '  START worker %d (%d suite(s))\n' "$((i + 1))" "${#lane_args[@]}"
		run_one "test_worker.gd" "$log_file" "${lane_args[@]}" &
		pids+=( "$!" ); names+=( "worker $((i + 1))" ); logs+=( "$log_file" )
	done

	local failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		printf '\n--- %s (%s) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')"
		cat "${logs[i]}"; rm -f "${logs[i]}"
		if (( status != 0 )); then failed=1; fi
	done
	if (( failed != 0 )); then
		printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
		return 1
	fi
}

# Initial persistent-worker suites. Their RefCounted run() interface allows
# multiple suites to execute in one Godot process.
run_persistent_batch "Persistent compiler unit tests" \\
	"test_power_operator_converter.gd"

# Pure converter/unit suites: these operate on in-memory source and are safe
# to run concurrently in separate Godot processes.
run_batch "$JOBS" "Compiler unit tests" \
	"test_function_converter.gd" \
	"test_incomplete_function_converter.gd" \
	"test_parameter_type_grouping.gd" \
	"test_inferred_variable_converter.gd" \
	"test_vector_shorthands.gd" \
	"test_node_reference_shorthand.gd" \
	"test_grouped_variable_converter.gd" \
	"test_function_specific_constant_converter.gd" \
	"test_door_header_processor.gd" \
	"test_uid_literal_converter.gd" \
	"test_tick_function_converter.gd" \
	"test_tick_cycle_api_converter.gd" \
	"test_tick_cycle_declaration_parser.gd" \
	"test_explicit_converter.gd" \
	"test_access_modifier_converter.gd" \
	"test_autoinit_converter.gd" \
	"test_export_stats_converter.gd" \
	"test_block_converter.gd" \
	"test_strict_equality_converter.gd" \
	"test_string_name_converter.gd" \
	"test_big_int.gd" \
	"test_big_int_literal_converter.gd" \
	"test_big_int_expression_converter.gd" \
	"test_multi_value_dictionary_converter.gd" \
	"test_error_annotations.gd"

# These suites touch shared project/user:// files or exercise integration
# behavior, so they still get fresh Godot instances but run one at a time.
run_batch 1 "Stateful compiler and builder tests" \
	"test_tick_scheduler.gd" \
	"test_tick_cycle_registry.gd" \
	"test_incomplete_function_build.gd" \
	"test_big_int_integration.gd" \
	"test_builder.gd"

run_batch 1 "Resource and editor integration tests" \
	"test_resource_loader.gd|disabled_load" \
	"test_editor_integration.gd"

# LSP suites are isolated as well. Keep them serial until their fixture and
# port usage has been explicitly proven safe for parallel execution.
run_batch 1 "Language-server tests" \
	"test_lsp_documents.gd" \
	"test_diagnostics.gd" \
	"test_lsp_protocol.gd" \
	"test_lsp_native_documentation.gd" \
	"test_lsp_server.gd" \
	"test_lsp_multi_overlays.gd" \
	"test_lsp_features.gd" \
	"test_lsp_symbol_index.gd" \
	"test_feature_defaults.gd" \
	"test_feature_compilation.gd"

printf '\n=== Running editor restart smoke test ===\n'
GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"

printf '\nGATE++: all test suites passed.\n'
