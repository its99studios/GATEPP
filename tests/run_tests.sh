#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
DEFAULT_JOBS=4
FAILURE_LIMIT=3

usage() {
	printf 'Usage: bash tests/run_tests.sh [jobs]\n' >&2
	printf '       GATEPP_PROFILE=1 enables per-suite timing output.\n' >&2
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
	"test_transformer_converter.gd"
	"test_versioning.gd"
	"test_function_converter.gd"
	"test_incomplete_function_converter.gd"
	"test_parameter_type_grouping.gd"
	"test_inferred_variable_converter.gd"
	"test_vector_shorthands.gd"
	"test_vector_n.gd"
	"test_vector_n_converter.gd"
	"test_vector_n_indexing_converter.gd"
	"test_vector_n_compatibility.gd"
	"test_vector_n_api_parity.gd"
	"test_vector_n_exhaustive.gd"
	"test_vector_n_compiler_edge_cases.gd"
	"test_vector_n_operator_converter.gd"
	"test_function_specific_constant_converter.gd"
	"test_tick_function_converter.gd"
	"test_tick_cycle_api_converter.gd"
	"test_tick_cycle_declaration_parser.gd"
	"test_explicit_converter.gd"
	"test_autoinit_converter.gd"
	"test_autoload_annotations.gd"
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
	grep -Eq '^const GATEPP_TEST_MODE := "isolated"$' "$ROOT_DIR/tests/$1"
}

suite_is_single_worker() {
	grep -Eq '^const GATEPP_TEST_MAX_WORKERS := 1$' "$ROOT_DIR/tests/$1"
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
SCRIPT_ERRORS="$STATE_DIR/script_errors.txt"
: > "$SCRIPT_ERRORS"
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

WORKER_RUN=0
FAILED_WORKER_LOGS=()
BOOTSTRAP_FAILED=0

run_workers() {
	local count="$1"
	local -a pids=() logs=()
	WORKER_RUN=$((WORKER_RUN + 1))
	for (( i=0; i<count; i++ )); do
		local log="$STATE_DIR/worker_${WORKER_RUN}_$i.log"
		: > "$log"
		"$GODOT_BIN" --headless --path "$ROOT_DIR" --script res://tests/test_worker.gd -- "$QUEUE" "$STATE_DIR" "$ROOT_DIR" "$GODOT_BIN" >"$log" 2>&1 &
		pids+=( "$!" )
		logs+=( "$log" )
	done
	local worker_failed=0
	for (( i=0; i<${#pids[@]}; i++ )); do
		local status=0
		wait "${pids[i]}" || status=$?
		if (( status != 0 )); then
			worker_failed=1
			FAILED_WORKER_LOGS+=( "${logs[i]}" )
		fi
		if grep -Eq 'Failed to load script "res://tests/test_worker.gd"|Parse Error.*test_worker.gd' "${logs[i]}"; then
			BOOTSTRAP_FAILED=1
			if [[ ! -s "$WORKER_ERRORS" ]]; then
				{
					printf '\n--- Worker bootstrap error ---\n'
					cat "${logs[i]}"
				} >> "$WORKER_ERRORS"
			fi
		fi
	done
	return "$worker_failed"
}

printf 'GATE++ test runner: %s concurrent worker(s), stopping new assignments after %d failed suites.\n' "$JOBS" "$FAILURE_LIMIT"
if (( ${#PARALLEL[@]} > 0 )); then
	enqueue "${PARALLEL[@]}"
	run_workers "$JOBS" || true
fi

# Single-worker suites run after parallel work, using one worker process.
# They do not require isolation and may reuse that worker's engine.
if (( BOOTSTRAP_FAILED == 0 && $(cat "$FAILURES") < FAILURE_LIMIT )) && (( ${#SINGLE_WORKER[@]} > 0 )); then
	printf '\n=== Running single-worker test suites ===\n'
	enqueue "${SINGLE_WORKER[@]}"
	run_workers 1 || true
fi

# Isolated suites run last, after parallel and single-worker work. Each suite
# is dispatched in its own worker process and observes the global failure limit.
for entry in "${ISOLATED[@]}"; do
	if (( BOOTSTRAP_FAILED != 0 || $(cat "$FAILURES") >= FAILURE_LIMIT )); then break; fi
	enqueue "$entry"
	run_workers 1 || true
done

printf '\n=== Final test report ===\n'
passed=0
failed=0
stopped=0
started_stopped=0

for entry in "${SUITES[@]}"; do
	script="${entry%%|*}"
	if grep -Fqx "PASS|$script" "$RESULTS"; then
		passed=$((passed + 1))
	elif grep -Fq "FAIL|$script|" "$RESULTS"; then
		printf 'FAIL       %s\n' "$script"
		failed=$((failed + 1))
	else
		stopped=$((stopped + 1))
		if grep -Fqx "START|$script" "$RESULTS"; then
			printf 'STOPPED    %s (started but did not report completion)\n' "$script"
			started_stopped=$((started_stopped + 1))
		fi
	fi
done

printf '\nPassed: %d | Failed: %d | Stopped: %d\n' "$passed" "$failed" "$stopped"

if [[ "${GATEPP_PROFILE:-0}" == "1" ]]; then
	printf '\n=== Suite timings (slowest first) ===\n'
	awk -F'|' '$1 == "TIME" { printf "%10.2f ms  %s\n", $3 / 1000, $2 }' "$RESULTS" | sort -nr
fi

if [[ -s "$SCRIPT_ERRORS" ]]; then
	printf '\n=== Script error locations ===\n'
	awk -F'|' '
		{
			message = $2
			if (!(message in count)) order[++groups] = message
			count[message]++
			suite = $1
			if ($3 != "") {
				n = split($3, lines, ",")
				for (i = 1; i <= n; i++) {
					if (lines[i] != "" && !seen[message SUBSEP suite SUBSEP lines[i]]++) {
						suite_lines[message SUBSEP suite] = suite_lines[message SUBSEP suite] (suite_lines[message SUBSEP suite] == "" ? "" : ", ") lines[i]
					}
				}
			}
			if (!suite_seen[message SUBSEP suite]++) suite_order[message] = suite_order[message] (suite_order[message] == "" ? "" : "\n") suite
		}
		END {
			for (i = 1; i <= groups; i++) {
				message = order[i]
				printf "\n%s\n", message
				n = split(suite_order[message], suites, "\n")
				for (j = 1; j <= n; j++) {
					suite = suites[j]
					key = message SUBSEP suite
					printf "%s", suite
					if (suite_lines[key] != "") printf " (%s)", suite_lines[key]
					printf "\n"
				}
			}
		}' "$SCRIPT_ERRORS"
fi
if [[ "${GATEPP_VERBOSE_ERRORS:-0}" == "1" ]] && (( ${#FAILED_WORKER_LOGS[@]} > 0 )); then
	printf '\n=== Verbose failure details ===\n'
	for log in "${FAILED_WORKER_LOGS[@]}"; do
		printf '\n--- %s ---\n' "${log##*/}"
		cat "$log"
	done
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
