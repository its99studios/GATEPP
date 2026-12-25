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

# Persist measured suite durations outside the repository. Estimates are keyed by
# suite filename and updated after each completed run.
DURATION_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/gatepp-test-durations.tsv"
mkdir -p "$(dirname -- "$DURATION_FILE")"
declare -A DURATION_ESTIMATES=()
if [[ -f "$DURATION_FILE" ]]; then
	while IFS=$'\t' read -r suite_name duration; do
		[[ -n "$suite_name" && "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] || continue
		DURATION_ESTIMATES["$suite_name"]="$duration"
	done < "$DURATION_FILE"
fi

suite_is_isolated() {
	grep -Eq '^const GATEPP_TEST_MODE := "isolated"$' "$ROOT_DIR/tests/$1"
}

record_duration() {
	local suite_name="$1"
	local elapsed="$2"
	DURATION_ESTIMATES["$suite_name"]="$elapsed"
	printf '%s\t%s\n' "$suite_name" "$elapsed" >> "$DURATION_FILE"
}

# LPT rounds: sort by historical duration, launch one suite per worker, and
# reserve the next suite for each worker as soon as it finishes. Reservations
# are held until every suite in the current round has completed.
run_batch() {
	local batch_jobs="$1"
	local batch_name="$2"
	shift 2
	local -a pending=()
	local -a sorted_lines=()
	local batch_failed=0

	if (( batch_jobs == 1 )); then
		# Preserve intentional ordering in serial integration batches.
		pending=( "$@" )
	else
		local sort_file
		sort_file="$(mktemp)"
		for entry in "$@"; do
			local suite_name="${entry%%|*}"
			local estimate="${DURATION_ESTIMATES[$suite_name]:-1}"
			printf '%s\t%s\n' "$estimate" "$entry" >> "$sort_file"
		done
		while IFS=
	local round_number=0
	while (( ${#pending[@]} > 0 )); do
		round_number=$(( round_number + 1 ))
		local -a round_entries=()
		local -a reserved_entries=()
		local first_script="${pending[0]%%|*}"

		# An isolated suite always occupies an exclusive round.
		if suite_is_isolated "$first_script"; then
			round_entries+=( "${pending[0]}" )
			pending=( "${pending[@]:1}" )
		else
			while (( ${#round_entries[@]} < batch_jobs && ${#pending[@]} > 0 )); do
				local candidate="${pending[0]}"
				local candidate_script="${candidate%%|*}"
				if suite_is_isolated "$candidate_script"; then
					break
				fi
				round_entries+=( "$candidate" )
				pending=( "${pending[@]:1}" )
			done
		fi

		local active_count=${#round_entries[@]}
		local -a pids=() names=() logs=() starts=() completed=()
		printf '\n=== %s: round %d, %d worker(s) (limit %s) ===\n' "$batch_name" "$round_number" "$active_count" "$batch_jobs"

		for (( i=0; i<active_count; i++ )); do
			local entry="${round_entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then test_argument="${entry#*|}"; fi
			local -a test_args=()
			[[ -n "$test_argument" ]] && test_args=( "$test_argument" )
			local log_file
			log_file="$(mktemp)"
			printf '  START %s\n' "$test_script"
			starts[i]="$(date +%s%N)"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids[i]=$!
			names[i]="$test_script"
			logs[i]="$log_file"
			completed[i]=0
		done

		local finished=0
		local round_failed=0
		while (( finished < active_count )); do
			for (( i=0; i<active_count; i++ )); do
				(( completed[i] == 0 )) || continue
				local process_state
				process_state="$(ps -o stat= -p "${pids[i]}" 2>/dev/null || true)"
				if [[ -z "$process_state" || "$process_state" == Z* ]] || ! kill -0 "${pids[i]}" 2>/dev/null; then
					local status=0
					wait "${pids[i]}" || status=$?
					completed[i]=1
					finished=$(( finished + 1 ))
					local end_ns
					end_ns="$(date +%s%N)"
					local elapsed
					elapsed="$(awk -v start="${starts[i]}" -v end="$end_ns" 'BEGIN { printf "%.3f", (end-start)/1000000000 }')"
					record_duration "${names[i]}" "$elapsed"
					printf '\n--- %s (%s, %ss) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')" "$elapsed"
					cat "${logs[i]}"
					rm -f "${logs[i]}"
					if (( status != 0 )); then
						round_failed=1
						batch_failed=1
					fi

					# Reserve, but never launch, the next LPT suite for this
					# newly free worker. An isolated suite blocks further
					# reservations and therefore becomes its own next round.
					if (( ${#pending[@]} > 0 && round_failed == 0 )); then
						local next_script="${pending[0]%%|*}"
						if ! suite_is_isolated "$next_script" || (( ${#reserved_entries[@]} == 0 )); then
							reserved_entries+=( "${pending[0]}" )
							pending=( "${pending[@]:1}" )
						fi
					fi
				fi
			done
			(( finished >= active_count )) || sleep 0.05
		done

		# A failed round is fully collected, but no reservations or later
		# suites are started.
		if (( round_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		if (( ${#reserved_entries[@]} > 0 )); then
			# Reservations made as workers finished form the next round.
			pending=( "${reserved_entries[@]}" "${pending[@]}" )
		fi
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
\t' read -r _ entry; do
			[[ -n "$entry" ]] && pending+=( "$entry" )
		done < <(sort -t 
	local round_number=0
	while (( ${#pending[@]} > 0 )); do
		round_number=$(( round_number + 1 ))
		local -a round_entries=()
		local -a reserved_entries=()
		local first_script="${pending[0]%%|*}"

		# An isolated suite always occupies an exclusive round.
		if suite_is_isolated "$first_script"; then
			round_entries+=( "${pending[0]}" )
			pending=( "${pending[@]:1}" )
		else
			while (( ${#round_entries[@]} < batch_jobs && ${#pending[@]} > 0 )); do
				local candidate="${pending[0]}"
				local candidate_script="${candidate%%|*}"
				if suite_is_isolated "$candidate_script"; then
					break
				fi
				round_entries+=( "$candidate" )
				pending=( "${pending[@]:1}" )
			done
		fi

		local active_count=${#round_entries[@]}
		local -a pids=() names=() logs=() starts=() completed=()
		printf '\n=== %s: round %d, %d worker(s) (limit %s) ===\n' "$batch_name" "$round_number" "$active_count" "$batch_jobs"

		for (( i=0; i<active_count; i++ )); do
			local entry="${round_entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then test_argument="${entry#*|}"; fi
			local -a test_args=()
			[[ -n "$test_argument" ]] && test_args=( "$test_argument" )
			local log_file
			log_file="$(mktemp)"
			printf '  START %s\n' "$test_script"
			starts[i]="$(date +%s%N)"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids[i]=$!
			names[i]="$test_script"
			logs[i]="$log_file"
			completed[i]=0
		done

		local finished=0
		local round_failed=0
		while (( finished < active_count )); do
			for (( i=0; i<active_count; i++ )); do
				(( completed[i] == 0 )) || continue
				local process_state
				process_state="$(ps -o stat= -p "${pids[i]}" 2>/dev/null || true)"
				if [[ -z "$process_state" || "$process_state" == Z* ]] || ! kill -0 "${pids[i]}" 2>/dev/null; then
					local status=0
					wait "${pids[i]}" || status=$?
					completed[i]=1
					finished=$(( finished + 1 ))
					local end_ns
					end_ns="$(date +%s%N)"
					local elapsed
					elapsed="$(awk -v start="${starts[i]}" -v end="$end_ns" 'BEGIN { printf "%.3f", (end-start)/1000000000 }')"
					record_duration "${names[i]}" "$elapsed"
					printf '\n--- %s (%s, %ss) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')" "$elapsed"
					cat "${logs[i]}"
					rm -f "${logs[i]}"
					if (( status != 0 )); then
						round_failed=1
						batch_failed=1
					fi

					# Reserve, but never launch, the next LPT suite for this
					# newly free worker. An isolated suite blocks further
					# reservations and therefore becomes its own next round.
					if (( ${#pending[@]} > 0 && round_failed == 0 )); then
						local next_script="${pending[0]%%|*}"
						if ! suite_is_isolated "$next_script" || (( ${#reserved_entries[@]} == 0 )); then
							reserved_entries+=( "${pending[0]}" )
							pending=( "${pending[@]:1}" )
						fi
					fi
				fi
			done
			(( finished >= active_count )) || sleep 0.05
		done

		# A failed round is fully collected, but no reservations or later
		# suites are started.
		if (( round_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		if (( ${#reserved_entries[@]} > 0 )); then
			# Reservations made as workers finished form the next round.
			pending=( "${reserved_entries[@]}" "${pending[@]}" )
		fi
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
\t' -k1,1nr -k2,2 "$sort_file")
		rm -f "$sort_file"
	fi

	local round_number=0
	while (( ${#pending[@]} > 0 )); do
		round_number=$(( round_number + 1 ))
		local -a round_entries=()
		local -a reserved_entries=()
		local first_script="${pending[0]%%|*}"

		# An isolated suite always occupies an exclusive round.
		if suite_is_isolated "$first_script"; then
			round_entries+=( "${pending[0]}" )
			pending=( "${pending[@]:1}" )
		else
			while (( ${#round_entries[@]} < batch_jobs && ${#pending[@]} > 0 )); do
				local candidate="${pending[0]}"
				local candidate_script="${candidate%%|*}"
				if suite_is_isolated "$candidate_script"; then
					break
				fi
				round_entries+=( "$candidate" )
				pending=( "${pending[@]:1}" )
			done
		fi

		local active_count=${#round_entries[@]}
		local -a pids=() names=() logs=() starts=() completed=()
		printf '\n=== %s: round %d, %d worker(s) (limit %s) ===\n' "$batch_name" "$round_number" "$active_count" "$batch_jobs"

		for (( i=0; i<active_count; i++ )); do
			local entry="${round_entries[i]}"
			local test_script="${entry%%|*}"
			local test_argument=""
			if [[ "$entry" == *'|'* ]]; then test_argument="${entry#*|}"; fi
			local -a test_args=()
			[[ -n "$test_argument" ]] && test_args=( "$test_argument" )
			local log_file
			log_file="$(mktemp)"
			printf '  START %s\n' "$test_script"
			starts[i]="$(date +%s%N)"
			run_one "$test_script" "$log_file" "${test_args[@]}" &
			pids[i]=$!
			names[i]="$test_script"
			logs[i]="$log_file"
			completed[i]=0
		done

		local finished=0
		local round_failed=0
		while (( finished < active_count )); do
			for (( i=0; i<active_count; i++ )); do
				(( completed[i] == 0 )) || continue
				local process_state
				process_state="$(ps -o stat= -p "${pids[i]}" 2>/dev/null || true)"
				if [[ -z "$process_state" || "$process_state" == Z* ]] || ! kill -0 "${pids[i]}" 2>/dev/null; then
					local status=0
					wait "${pids[i]}" || status=$?
					completed[i]=1
					finished=$(( finished + 1 ))
					local end_ns
					end_ns="$(date +%s%N)"
					local elapsed
					elapsed="$(awk -v start="${starts[i]}" -v end="$end_ns" 'BEGIN { printf "%.3f", (end-start)/1000000000 }')"
					record_duration "${names[i]}" "$elapsed"
					printf '\n--- %s (%s, %ss) ---\n' "${names[i]}" "$([[ $status -eq 0 ]] && printf 'PASS' || printf 'FAIL')" "$elapsed"
					cat "${logs[i]}"
					rm -f "${logs[i]}"
					if (( status != 0 )); then
						round_failed=1
						batch_failed=1
					fi

					# Reserve, but never launch, the next LPT suite for this
					# newly free worker. An isolated suite blocks further
					# reservations and therefore becomes its own next round.
					if (( ${#pending[@]} > 0 && round_failed == 0 )); then
						local next_script="${pending[0]%%|*}"
						if ! suite_is_isolated "$next_script" || (( ${#reserved_entries[@]} == 0 )); then
							reserved_entries+=( "${pending[0]}" )
							pending=( "${pending[@]:1}" )
						fi
					fi
				fi
			done
			(( finished >= active_count )) || sleep 0.05
		done

		# A failed round is fully collected, but no reservations or later
		# suites are started.
		if (( round_failed != 0 )); then
			printf '\nGATE++ tests: stopping after failures in %s.\n' "$batch_name" >&2
			return 1
		fi
		if (( ${#reserved_entries[@]} > 0 )); then
			# Reservations made as workers finished form the next round.
			pending=( "${reserved_entries[@]}" "${pending[@]}" )
		fi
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
