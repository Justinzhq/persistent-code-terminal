#!/usr/bin/env bats

setup() {
  export REPO_ROOT
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export BIN_DIR="$REPO_ROOT/bin"

  export TEST_DIR
  TEST_DIR="$(mktemp -d)"
  cd "$TEST_DIR"
  export STATE_FILE="$TEST_DIR/.pct-state.json"
}

teardown() {
  run "$BIN_DIR/persistent-code-terminal-kill.sh"
  rm -rf "$TEST_DIR"
}

wait_for_output() {
  local expected="$1"
  local i

  for i in $(seq 1 20); do
    run "$BIN_DIR/persistent-code-terminal-read.sh"
    if [[ "$output" == *"$expected"* ]]; then
      return 0
    fi
    sleep 0.2
  done

  return 1
}

@test "start creates then reuses the same session" {
  run "$BIN_DIR/persistent-code-terminal-start.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Created session:"* ]]

  run "$BIN_DIR/persistent-code-terminal-start.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Using existing session:"* ]]
}

@test "send auto-creates session and runs command" {
  run "$BIN_DIR/persistent-code-terminal-send.sh" "echo __PCT_SENTINEL__"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Created session:"* ]]

  wait_for_output "__PCT_SENTINEL__"
  wait_for_output "__PCT_EXIT_CODE__0"
  [ -f "$STATE_FILE" ]
  run grep -n '"lastExitCode":[[:space:]]*0' "$STATE_FILE"
  [ "$status" -eq 0 ]
}

@test "send timeout returns after sentinel is found" {
  run "$BIN_DIR/persistent-code-terminal-send.sh" --timeout 3 "echo __PCT_TMO__"
  [ "$status" -eq 0 ]
  [[ "$output" == *"__PCT_TMO__"* ]]
  [[ "$output" == *"__PCT_EXIT_CODE__0"* ]]
}

@test "send dry-run prints wrapped command and does not require session" {
  run "$BIN_DIR/persistent-code-terminal-send.sh" --dry-run "echo hi"
  [ "$status" -eq 0 ]
  [[ "$output" == *"bash -lc"* ]]
  [[ "$output" == *"__PCT_EXIT_CODE__"* ]]

  run "$BIN_DIR/persistent-code-terminal-kill.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"No session found:"* ]]
}

@test "status shows key fields" {
  expected_session="$(basename "$TEST_DIR" | tr -cs '[:alnum:]' '-')-code-session"

  run "$BIN_DIR/persistent-code-terminal-start.sh"
  [ "$status" -eq 0 ]

  run "$BIN_DIR/persistent-code-terminal-status.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Project:"* ]]
  [[ "$output" == *"Session:"* ]]
  [[ "$output" == *"$expected_session"* ]]
  [[ "$output" == *"Last command:"* ]]
  [[ "$output" == *"Last exit code:"* ]]
}

@test "read auto-creates session if missing" {
  run "$BIN_DIR/persistent-code-terminal-read.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Created session:"* ]]
}

@test "kill returns friendly message when no session exists" {
  run "$BIN_DIR/persistent-code-terminal-kill.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"No session found:"* ]]
}
