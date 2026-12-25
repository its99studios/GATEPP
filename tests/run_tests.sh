#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
DEFAULT_JOBS=4
FAILURE_LIMIT=3

usage() {
	printf 'Usage: GODOT_BIN=godot-mono bash tests/run_tests.sh [jobs]\n' >&2
	printf '       jobs must be a positive integer (default: %s).\n' "$DEFAULT_JOBS" >&2
}

if (( $# > 1 )); then usage; exit 2; fi
JOBS="${1:-$DEFAULT_JOBS}"
if [[ ! "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
	printf 'GATE++ tests: invalid job count: %s\n' "$JOBS" >&2
	usage
	exit 2
fi
if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	printf 'GATE++ tests: Godot executable not found: %s\n' "$GODOT_BIN" >&2
	exit 127
fi

SUITES=(
	"test_access_modifier_converter.gd"
	"test_string_name_converter.gd"
	"test_power_operator_converter.gd"
	"test_function_converter.gd"
	"test_incomplete_function_converter.gd"
	"test_parameter_type_grouping.gd"
	"test_inferred_variable_converter.gd"
	"test_vector_shorthands.gd"
	"test_function_specific_constant_converter.gd"
	"test_tick_function_converter.gd"
	"test_tick_cycle_api_converter.gd"
	"test_tick_cycle_declaration_parser.gd"
	"test_explicit_converter.gd"
	"test_autoinit_converter.gd"
	"test_export_stats_converter.gd"
	"test_block_converter.gd"
	"test_strict_equality_converter.gd"
	"test_big_int_literal_converter.gd"
	"test_big_int_expression_converter.gd"
	"test_big_int.gd"
	"test_multi_value_dictionary_converter.gd"
	"test_node_reference_shorthand.gd"
	"test_grouped_variable_converter.gd"
	"test_door_header_processor.gd"
	"test_uid_literal_converter.gd"
	"test_error_annotations.gd"
	"test_tick_scheduler.gd"
	"test_tick_cycle_registry.gd"
	"test_incomplete_function_build.gd"
	"test_big_int_integration.gd"
	"test_builder.gd"
	"test_resource_loader.gd|disabled_load"
	"test_editor_integration.gd"
	"test_lsp_documents.gd"
	"test_diagnostics.gd"
	"test_lsp_protocol.gd"
	"test_lsp_native_documentation.gd"
	"test_lsp_features.gd"
	"test_lsp_symbol_index.gd"
	"test_lsp_server.gd"
	"test_lsp_multi_overlays.gd"
	"test_feature_defaults.gd"
	"test_feature_compilation.gd"
)

suite_is_isolated() {
	grep -Eq '^const GATEPP_TEST_MODE := "isolated"
STATE_DIR="$(mktemp -d)"
trap 'rm -rf "$STATE_DIR"' EXIT
QUEUE="$STATE_DIR/queue.txt"
RESULTS="$STATE_DIR/results.txt"
FAILURES="$STATE_DIR/failures.txt"
: > "$QUEUE"
: > "$RESULTS"
WORKER_ERRORS="$STATE_DIR/worker_errors.txt"
: > "$WORKER_ERRORS"
printf '0' > "$FAILURES"

PARALLEL=()
SINGLE_WORKER=()
ISOLATED=()
for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if suite_is_isolated "$script"; then
		ISOLATED+=( "$entry" )
	elif suite_is_single_worker "$script"; then
		SINGLE_WORKER+=( "$entry" )
	else
		PARALLEL+=( "$entry" )
	fi
done

enqueue() {
	: > "$QUEUE"
	for entry in "$@"; do
		printf '%s\n' "$entry" >> "$QUEUE"
	done
}

run_workers() {
	local count="$1"
	local -a pids=() logs=()
	for (( i=0; i<count; i++ )); do
		local log="$STATE_DIR/worker_$i.log"
		: > "$log"
		"$GODOT_BIN" --headless --path "$ROOT_DIR" --script res://tests/test_worker.gd -- "$QUEUE" "$STATE_DIR" "$ROOT_DIR" "$GODOT_BIN" >"$log" 2>&1 &
		pids+=( "$!" )
		logs+=( "$log" )
	done
	local worker_failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		if (( status != 0 )); then worker_failed=1; fi
		printf '\n--- Worker %d (exit %d) ---\n' "$((i + 1))" "$status"
		cat "${logs[i]}"
		if grep -Eq 'Failed to load script "res://tests/test_worker.gd"|Parse Error.*test_worker.gd' "${logs[i]}"; then
			{
				printf '\n--- Worker %d bootstrap error ---\n' "$((i + 1))"
				cat "${logs[i]}"
			} >> "$WORKER_ERRORS"
		fi
	done
	return "$worker_failed"
}

printf 'GATE++ test runner: %s concurrent worker(s), stopping new assignments after %d failed suites.\n' "$JOBS" "$FAILURE_LIMIT"
enqueue "${PARALLEL[@]}"
run_workers "$JOBS" || true

# Single-worker suites run after parallel work, using one persistent worker.
# They do not require isolated execution and may reuse the worker engine.
if (( $(cat "$FAILURES") < FAILURE_LIMIT )) && (( ${#SINGLE_WORKER[@]} > 0 )); then
	printf '\\n=== Running single-worker test suites ===\\n'
	enqueue "${SINGLE_WORKER[@]}"
	run_workers 1 || true
fi

# Isolated suites run last, after both parallel and single-worker work. Each
# suite gets its own worker process and still observes the global failure limit.
for entry in "${ISOLATED[@]}"; do
	if (( $(cat "$FAILURES") >= FAILURE_LIMIT )); then break; fi
	enqueue "$entry"
	run_workers 1 || true
done

printf '\n=== Final test report ===\n'
failed=0
stopped=0

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'FAIL       %s\n' "$script"
		failed=$((failed + 1))
	fi
done

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fqx "START|$script" "$RESULTS" &&
		! grep -Fqx "PASS|$script" "$RESULTS" &&
		! grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'STOPPED    %s (started but did not report completion)\n' "$script"
		stopped=$((stopped + 1))
	fi
done

if (( failed == 0 && stopped == 0 )); then
	printf 'No failed or stopped test suites.\n'
else
	printf '\nFailed: %d | Stopped: %d\n' "$failed" "$stopped"
fi

if [[ -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Runner / worker bootstrap errors ===\n'
	cat "$WORKER_ERRORS"
fi

if (( failed == 0 && stopped == 0 )) && [[ ! -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Running editor restart smoke test ===\n'
	GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"
	printf '\nGATE++: all test suites passed.\n'
	exit 0
fi

printf '\nGATE++: test run incomplete or failed.\n' >&2
exit 1
 "$ROOT_DIR/tests/$1"
}

suite_is_single_worker() {
	grep -Eq '^const GATEPP_TEST_MAX_WORKERS := 1
STATE_DIR="$(mktemp -d)"
trap 'rm -rf "$STATE_DIR"' EXIT
QUEUE="$STATE_DIR/queue.txt"
RESULTS="$STATE_DIR/results.txt"
FAILURES="$STATE_DIR/failures.txt"
: > "$QUEUE"
: > "$RESULTS"
WORKER_ERRORS="$STATE_DIR/worker_errors.txt"
: > "$WORKER_ERRORS"
printf '0' > "$FAILURES"

PARALLEL=()
ISOLATED=()
for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if suite_is_isolated "$script"; then
		ISOLATED+=( "$entry" )
	else
		PARALLEL+=( "$entry" )
	fi
done

enqueue() {
	: > "$QUEUE"
	for entry in "$@"; do
		printf '%s\n' "$entry" >> "$QUEUE"
	done
}

run_workers() {
	local count="$1"
	local -a pids=() logs=()
	for (( i=0; i<count; i++ )); do
		local log="$STATE_DIR/worker_$i.log"
		: > "$log"
		"$GODOT_BIN" --headless --path "$ROOT_DIR" --script res://tests/test_worker.gd -- "$QUEUE" "$STATE_DIR" "$ROOT_DIR" "$GODOT_BIN" >"$log" 2>&1 &
		pids+=( "$!" )
		logs+=( "$log" )
	done
	local worker_failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		if (( status != 0 )); then worker_failed=1; fi
		printf '\n--- Worker %d (exit %d) ---\n' "$((i + 1))" "$status"
		cat "${logs[i]}"
		if grep -Eq 'Failed to load script "res://tests/test_worker.gd"|Parse Error.*test_worker.gd' "${logs[i]}"; then
			{
				printf '\n--- Worker %d bootstrap error ---\n' "$((i + 1))"
				cat "${logs[i]}"
			} >> "$WORKER_ERRORS"
		fi
	done
	return "$worker_failed"
}

printf 'GATE++ test runner: %s concurrent worker(s), stopping new assignments after %d failed suites.\n' "$JOBS" "$FAILURE_LIMIT"
enqueue "${PARALLEL[@]}"
run_workers "$JOBS" || true

# Isolated suites run only after all parallel workers have exited. Each is
# dispatched alone and still participates in the same global failure limit.
for entry in "${ISOLATED[@]}"; do
	if (( $(cat "$FAILURES") >= FAILURE_LIMIT )); then break; fi
	enqueue "$entry"
	run_workers 1 || true
done

printf '\n=== Final test report ===\n'
failed=0
stopped=0

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'FAIL       %s\n' "$script"
		failed=$((failed + 1))
	fi
done

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fqx "START|$script" "$RESULTS" &&
		! grep -Fqx "PASS|$script" "$RESULTS" &&
		! grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'STOPPED    %s (started but did not report completion)\n' "$script"
		stopped=$((stopped + 1))
	fi
done

if (( failed == 0 && stopped == 0 )); then
	printf 'No failed or stopped test suites.\n'
else
	printf '\nFailed: %d | Stopped: %d\n' "$failed" "$stopped"
fi

if [[ -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Runner / worker bootstrap errors ===\n'
	cat "$WORKER_ERRORS"
fi

if (( failed == 0 && stopped == 0 )) && [[ ! -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Running editor restart smoke test ===\n'
	GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"
	printf '\nGATE++: all test suites passed.\n'
	exit 0
fi

printf '\nGATE++: test run incomplete or failed.\n' >&2
exit 1
 "$ROOT_DIR/tests/$1"
}

STATE_DIR="$(mktemp -d)"
trap 'rm -rf "$STATE_DIR"' EXIT
QUEUE="$STATE_DIR/queue.txt"
RESULTS="$STATE_DIR/results.txt"
FAILURES="$STATE_DIR/failures.txt"
: > "$QUEUE"
: > "$RESULTS"
WORKER_ERRORS="$STATE_DIR/worker_errors.txt"
: > "$WORKER_ERRORS"
printf '0' > "$FAILURES"

PARALLEL=()
ISOLATED=()
for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if suite_is_isolated "$script"; then
		ISOLATED+=( "$entry" )
	else
		PARALLEL+=( "$entry" )
	fi
done

enqueue() {
	: > "$QUEUE"
	for entry in "$@"; do
		printf '%s\n' "$entry" >> "$QUEUE"
	done
}

run_workers() {
	local count="$1"
	local -a pids=() logs=()
	for (( i=0; i<count; i++ )); do
		local log="$STATE_DIR/worker_$i.log"
		: > "$log"
		"$GODOT_BIN" --headless --path "$ROOT_DIR" --script res://tests/test_worker.gd -- "$QUEUE" "$STATE_DIR" "$ROOT_DIR" "$GODOT_BIN" >"$log" 2>&1 &
		pids+=( "$!" )
		logs+=( "$log" )
	done
	local worker_failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		if (( status != 0 )); then worker_failed=1; fi
		printf '\n--- Worker %d (exit %d) ---\n' "$((i + 1))" "$status"
		cat "${logs[i]}"
		if grep -Eq 'Failed to load script "res://tests/test_worker.gd"|Parse Error.*test_worker.gd' "${logs[i]}"; then
			{
				printf '\n--- Worker %d bootstrap error ---\n' "$((i + 1))"
				cat "${logs[i]}"
			} >> "$WORKER_ERRORS"
		fi
	done
	return "$worker_failed"
}

printf 'GATE++ test runner: %s concurrent worker(s), stopping new assignments after %d failed suites.\n' "$JOBS" "$FAILURE_LIMIT"
enqueue "${PARALLEL[@]}"
run_workers "$JOBS" || true

# Isolated suites run only after all parallel workers have exited. Each is
# dispatched alone and still participates in the same global failure limit.
for entry in "${ISOLATED[@]}"; do
	if (( $(cat "$FAILURES") >= FAILURE_LIMIT )); then break; fi
	enqueue "$entry"
	run_workers 1 || true
done

printf '\n=== Final test report ===\n'
failed=0
stopped=0

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'FAIL       %s\n' "$script"
		failed=$((failed + 1))
	fi
done

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fqx "START|$script" "$RESULTS" &&
		! grep -Fqx "PASS|$script" "$RESULTS" &&
		! grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'STOPPED    %s (started but did not report completion)\n' "$script"
		stopped=$((stopped + 1))
	fi
done

if (( failed == 0 && stopped == 0 )); then
	printf 'No failed or stopped test suites.\n'
else
	printf '\nFailed: %d | Stopped: %d\n' "$failed" "$stopped"
fi

if [[ -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Runner / worker bootstrap errors ===\n'
	cat "$WORKER_ERRORS"
fi

if (( failed == 0 && stopped == 0 )) && [[ ! -s "$WORKER_ERRORS" ]]; then
	printf '\n=== Running editor restart smoke test ===\n'
	GODOT_BIN="$GODOT_BIN" bash "$ROOT_DIR/tests/test_editor_restart.sh"
	printf '\nGATE++: all test suites passed.\n'
	exit 0
fi

printf '\nGATE++: test run incomplete or failed.\n' >&2
exit 1
