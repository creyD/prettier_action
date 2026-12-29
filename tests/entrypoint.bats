#!/usr/bin/env bats

load test_helper

setup() {
  setup_sandbox
}

teardown() {
  teardown_sandbox
}

@test "default run commits and pushes prettified changes" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  add_remote
  export FAKE_PRETTIER_WRITE_TARGET=script.js

  run run_action

  [ "$status" -eq 0 ]
  [[ "$output" == *"Changes pushed successfully."* ]]
  [ "$(git -C "$TEST_REPO" status --porcelain)" = "" ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 2 ]
  [ "$(git --git-dir="$TEST_ROOT/remote.git" rev-list --count main)" -eq 2 ]
  grep -q '^formatted$' "$TEST_REPO/script.js"
}

@test "no_commit leaves changes unstaged and does not commit" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  export INPUT_NO_COMMIT=true
  export FAKE_PRETTIER_WRITE_TARGET=script.js

  run run_action

  [ "$status" -eq 0 ]
  [ -n "$(git -C "$TEST_REPO" diff --name-only)" ]
  [ -z "$(git -C "$TEST_REPO" diff --cached --name-only)" ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 1 ]
  [ ! -f "$TEST_HOME/.netrc" ]
  grep -q '^formatted$' "$TEST_REPO/script.js"
}

@test "dry mode fails with diff when changes would be committed" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  export INPUT_DRY=true
  export FAKE_PRETTIER_WRITE_TARGET=script.js

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"Unpretty Files Changes:"* ]]
  [[ "$output" == *"diff --git"* ]]
  [ -n "$(git -C "$TEST_REPO" diff --name-only)" ]
  [ -z "$(git -C "$TEST_REPO" diff --cached --name-only)" ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 1 ]
}

@test "dry mode with no_commit exits successfully and leaves changes unstaged" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  export INPUT_DRY=true
  export INPUT_NO_COMMIT=true
  export FAKE_PRETTIER_WRITE_TARGET=script.js

  run run_action

  [ "$status" -eq 0 ]
  [ -n "$(git -C "$TEST_REPO" diff --name-only)" ]
  [ -z "$(git -C "$TEST_REPO" diff --cached --name-only)" ]
}

@test "prettier nonzero exit fails with summary message" {
  export FAKE_PRETTIER_FAIL=true

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"[error] simulated prettier failure"* ]]
  grep -qF 'Problem running prettier with --write **/*.js' "$TEST_SUMMARY"
}

@test "prettier [error] output fails even when prettier exits 0" {
  export FAKE_PRETTIER_EXIT0_ERROR=true

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"[error] No parser could be inferred"* ]]
  grep -qF 'Problem running prettier with --write **/*.js' "$TEST_SUMMARY"
}

@test "only_show_changed suppresses prettier output on success" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  export INPUT_ONLY_SHOW_CHANGED=true
  export INPUT_NO_COMMIT=true
  export FAKE_PRETTIER_WRITE_TARGET=script.js

  run run_action

  [ "$status" -eq 0 ]
  [[ "$output" == *"Changed files:"* ]]
  [[ "$output" == *" M script.js"* ]]
  [[ "$output" != *"Files:"* ]]
}

@test "only_show_changed shows prettier log on failure" {
  export INPUT_ONLY_SHOW_CHANGED=true
  export FAKE_PRETTIER_WARN=true

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"[warn] simulated formatting warning"* ]]
  grep -qF 'Problem running prettier with' "$TEST_SUMMARY"
}

@test "invalid plugin name fails validation" {
  export INPUT_PRETTIER_PLUGINS="not-a-prettier-plugin"

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"does not seem to be a valid @prettier/plugin-x plugin"* ]]
}
