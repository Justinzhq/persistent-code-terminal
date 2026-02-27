#!/usr/bin/env bats

setup() {
  export REPO_ROOT
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export BIN_DIR="$REPO_ROOT/bin"

  export TEST_DIR
  TEST_DIR="$(mktemp -d)"
  mkdir -p "$TEST_DIR/project-a" "$TEST_DIR/project-b"
  export HOME="$TEST_DIR/home"
  mkdir -p "$HOME"
  cd "$TEST_DIR"
  git init >/dev/null 2>&1
  export OPENCLAW_CONFIG_DEV_AUTO_CODE_ROUTING=true
}

teardown() {
  rm -rf "$TEST_DIR"
}

@test "route parse-only detects two project tasks" {
  run "$BIN_DIR/persistent-code-terminal-route.sh" --parse-only --json "给 project-a 项目增加登录功能；给 project-b 项目修复测试失败并提交"
  [ "$status" -eq 0 ]
  [[ "$output" == *"\"detectedMultiProject\":true"* ]]
  [[ "$output" == *"\"project\":\"project-a\""* ]]
  [[ "$output" == *"\"project\":\"project-b\""* ]]
}

@test "route parse-only strips codex prefix and parses tasks" {
  run "$BIN_DIR/persistent-code-terminal-route.sh" --parse-only --json "用 codex 给 project-a 项目实现 xx；为 project-b 修复 yyyy 并提交"
  [ "$status" -eq 0 ]
  [[ "$output" == *"\"project\":\"project-a\""* ]]
  [[ "$output" == *"\"project\":\"project-b\""* ]]
}

@test "route parse-only marks unknown project invalid without blocking others" {
  run "$BIN_DIR/persistent-code-terminal-route.sh" --parse-only --json "给 project-a 项目修复构建；给 unknown-proj 项目修复测试"
  [ "$status" -eq 0 ]
  [[ "$output" == *"\"project\":\"project-a\""* ]]
  [[ "$output" == *"\"project\":\"unknown-proj\""* ]]
  [[ "$output" == *"\"valid\":false"* ]]
}

@test "route skips auto execution when not a git repo and no global skill" {
  NON_GIT_DIR="$TEST_DIR/non-git"
  mkdir -p "$NON_GIT_DIR"
  cd "$NON_GIT_DIR"

  run "$BIN_DIR/persistent-code-terminal-route.sh" "修复测试失败并提交"
  [ "$status" -eq 5 ]
  [[ "$output" == *"not a git repository"* ]]
}

@test "route bypasses when user says analyze only" {
  run "$BIN_DIR/persistent-code-terminal-route.sh" "不要执行，只分析这个项目"
  [ "$status" -eq 3 ]
  [[ "$output" == *"Bypass requested"* ]]
}

@test "route does not trigger for conceptual message without action verbs" {
  run "$BIN_DIR/persistent-code-terminal-route.sh" "解释一下微服务架构原理"
  [ "$status" -eq 4 ]
  [[ "$output" == *"No coding workflow intent detected."* ]]
}

@test "route multi-project execution report works with mixed success (stubbed e2e)" {
  ROUTE_BIN="$TEST_DIR/route-bin"
  mkdir -p "$ROUTE_BIN"
  cp "$BIN_DIR/persistent-code-terminal-route.sh" "$ROUTE_BIN/"
  cp "$BIN_DIR/persistent-code-terminal-lib.sh" "$ROUTE_BIN/"

  cat >"$ROUTE_BIN/persistent-code-terminal-start.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
exit 0
EOF

  cat >"$ROUTE_BIN/persistent-code-terminal-auto.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "$(basename "$PWD")" = "project-a" ]; then
  cat <<'JSON'
{"success":true,"attempts":1,"finalExitCode":0,"lastCommand":"ok","phase":"attempt-1"}
JSON
  exit 0
fi
cat <<'JSON'
{"success":false,"attempts":3,"finalExitCode":1,"lastCommand":"failed","phase":"attempt-3"}
JSON
exit 1
EOF

  cat >"$ROUTE_BIN/persistent-code-terminal-summary.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [ "$(basename "$PWD")" = "project-a" ]; then
  cat <<'JSON'
{"projectDir":"/tmp/project-a","session":"project-a-code-session","lastCommand":"ok","lastExitCode":0,"phase":"attempt-1","updatedAt":"2026-01-01T00:00:00Z","recentOutput":"ok","errorLines":[]}
JSON
  exit 0
fi
cat <<'JSON'
{"projectDir":"/tmp/project-b","session":"project-b-code-session","lastCommand":"failed","lastExitCode":1,"phase":"attempt-3","updatedAt":"2026-01-01T00:00:00Z","recentOutput":"failed","errorLines":["test failed"]}
JSON
exit 0
EOF

  chmod +x "$ROUTE_BIN"/persistent-code-terminal-*.sh

  run "$ROUTE_BIN/persistent-code-terminal-route.sh" "给 project-a 项目增加登录；给 project-b 项目修复测试失败并提交"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Multi-project execution report:"* ]]
  [[ "$output" == *"- project-a: success"* ]]
  [[ "$output" == *"- project-b: failure"* ]]
}
