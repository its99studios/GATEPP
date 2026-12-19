#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	printf 'GATE++ editor restart test: Godot executable not found: %s\n' "$GODOT_BIN" >&2
	exit 127
fi

run_editor_session() {
	local session="$1"
	local output

	printf '\n=== Godot editor session %s ===\n' "$session"
	output="$("$GODOT_BIN" --headless --editor --path "$ROOT_DIR" --quit-after 2 2>&1)" || {
		printf '%s\n' "$output"
		return 1
	}
	printf '%s\n' "$output"

	if ! grep -Fq 'GATE++ enabled.' <<<"$output"; then
		printf 'GATE++ plugin did not report successful startup in editor session %s.\n' "$session" >&2
		return 1
	fi
	if ! grep -Fq 'GATE++ disabled.' <<<"$output"; then
		printf 'GATE++ plugin did not report clean shutdown in editor session %s.\n' "$session" >&2
		return 1
	fi

	printf 'PASS: GATE++ plugin started and stopped in editor session %s.\n' "$session"
}

run_editor_session 1
run_editor_session 2
printf '\nGATE++ editor restart test: all sessions passed.\n'
