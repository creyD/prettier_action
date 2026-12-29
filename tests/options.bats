#!/usr/bin/env bats

load test_helper

setup() {
  setup_sandbox
}

teardown() {
  teardown_sandbox
}

@test "working_directory runs prettier in that directory" {
  mkdir -p "$TEST_REPO/app"
  printf 'original\n' > "$TEST_REPO/app/script.js"
  commit_repo "initial"
  export INPUT_WORKING_DIRECTORY="app"
  export INPUT_PRETTIER_OPTIONS="--write ."
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  grep -q "^cwd=$TEST_REPO/app$" "$FAKE_PRETTIER_INFO_LOG"
  grep -qx -- '--write' "$FAKE_PRETTIER_ARGS_LOG"
  grep -qx -- '.' "$FAKE_PRETTIER_ARGS_LOG"
}

@test "missing working_directory fails with clear error" {
  export INPUT_WORKING_DIRECTORY="missing"

  run run_action

  [ "$status" -eq 1 ]
  [[ "$output" == *"Working directory not found: missing"* ]]
}

@test "use_repo_config defaults prettier options to --write ." {
  export INPUT_USE_REPO_CONFIG=true
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  grep -qx -- '--write' "$FAKE_PRETTIER_ARGS_LOG"
  grep -qx -- '.' "$FAKE_PRETTIER_ARGS_LOG"
  ! grep -q '\*\*/\*\.js' "$FAKE_PRETTIER_ARGS_LOG"
}

@test "use_repo_config preserves custom prettier options" {
  export INPUT_USE_REPO_CONFIG=true
  export INPUT_PRETTIER_OPTIONS="--check src"
  export INPUT_DRY=true

  run run_action

  [ "$status" -eq 0 ]
  grep -qx -- 'src' "$FAKE_PRETTIER_ARGS_LOG"
  ! grep -qx -- '.' "$FAKE_PRETTIER_ARGS_LOG"
}

@test "dotglob includes hidden files only when enabled" {
  mkdir -p "$TEST_REPO/.github/workflows"
  printf 'x\n' > "$TEST_REPO/visible.yml"
  printf 'x\n' > "$TEST_REPO/.github/workflows/ci.yml"
  commit_repo "initial"
  export INPUT_PRETTIER_OPTIONS="--check **/*.yml"
  export INPUT_CLEAN_NODE_FOLDER=false

  run run_action
  [ "$status" -eq 0 ]
  grep -qx 'visible.yml' "$FAKE_PRETTIER_ARGS_LOG"
  ! grep -qx '.github/workflows/ci.yml' "$FAKE_PRETTIER_ARGS_LOG"

  export INPUT_DOTGLOB=true
  run run_action
  [ "$status" -eq 0 ]
  grep -qx 'visible.yml' "$FAKE_PRETTIER_ARGS_LOG"
  grep -qx '.github/workflows/ci.yml' "$FAKE_PRETTIER_ARGS_LOG"
}

@test "only_changed limits prettier input without GITHUB_BASE_REF" {
  printf 'old\n' > "$TEST_REPO/old.js"
  commit_repo "base"
  printf 'changed\n' > "$TEST_REPO/changed.js"
  commit_repo "change"
  export INPUT_ONLY_CHANGED=true
  export INPUT_DRY=true
  export INPUT_PRETTIER_OPTIONS="--check **/*.js"

  run run_action

  [ "$status" -eq 0 ]
  grep -qx 'old.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
  ! grep -qx 'changed.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
}

@test "only_changed preserves .prettierignore" {
  printf 'old\n' > "$TEST_REPO/old.js"
  printf 'ignored.js\n' > "$TEST_REPO/.prettierignore"
  printf 'ignored\n' > "$TEST_REPO/ignored.js"
  commit_repo "base"
  printf 'changed\n' > "$TEST_REPO/changed.js"
  commit_repo "change"
  export INPUT_ONLY_CHANGED=true
  export INPUT_DRY=true
  export INPUT_PRETTIER_OPTIONS="--check **/*.js"

  run run_action

  [ "$status" -eq 0 ]
  grep -qx 'old.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
  grep -qx 'ignored.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
  ! grep -qx 'changed.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
}

@test "only_changed_pr limits prettier input against GITHUB_BASE_REF" {
  printf 'old\n' > "$TEST_REPO/old.js"
  commit_repo "base"
  git -C "$TEST_REPO" update-ref refs/remotes/origin/main HEAD
  printf 'changed\n' > "$TEST_REPO/changed.js"
  commit_repo "change"
  export GITHUB_BASE_REF=main
  export INPUT_ONLY_CHANGED_PR=true
  export INPUT_DRY=true
  export INPUT_PRETTIER_OPTIONS="--check **/*.js"

  run run_action

  [ "$status" -eq 0 ]
  grep -qx 'old.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
  ! grep -qx 'changed.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
}

@test "only_changed works with working_directory" {
  mkdir -p "$TEST_REPO/app"
  printf 'old\n' > "$TEST_REPO/app/old.js"
  commit_repo "base"
  printf 'changed\n' > "$TEST_REPO/app/changed.js"
  commit_repo "change"
  export INPUT_WORKING_DIRECTORY=app
  export INPUT_ONLY_CHANGED=true
  export INPUT_DRY=true
  export INPUT_PRETTIER_OPTIONS="--check **/*.js"

  run run_action

  [ "$status" -eq 0 ]
  grep -q "^cwd=$TEST_REPO/app$" "$FAKE_PRETTIER_INFO_LOG"
  grep -qx 'old.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
  ! grep -qx 'changed.js' "$FAKE_PRETTIER_IGNORE_CAPTURE"
}

@test "prettier_plugins are linked into working directory and cleaned up" {
  add_fake_plugin "@prettier/plugin-xml"
  export INPUT_PRETTIER_PLUGINS="@prettier/plugin-xml@3.4.2"
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  grep -q '^plugin_link=yes$' "$FAKE_PRETTIER_INFO_LOG"
  [ ! -e "$TEST_REPO/node_modules" ]
}

@test "existing repo node_modules is preserved when linking plugins" {
  add_fake_plugin "@prettier/plugin-xml"
  mkdir -p "$TEST_REPO/node_modules"
  printf 'keep\n' > "$TEST_REPO/node_modules/keep.txt"
  export INPUT_PRETTIER_PLUGINS="@prettier/plugin-xml"
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  grep -q '^plugin_link=yes$' "$FAKE_PRETTIER_INFO_LOG"
  [ -f "$TEST_REPO/node_modules/keep.txt" ]
  [ ! -e "$TEST_REPO/node_modules/@prettier" ]
}

@test "clean_node_folder removes action node_modules but not repo node_modules" {
  mkdir -p "$TEST_REPO/node_modules"
  printf 'keep\n' > "$TEST_REPO/node_modules/keep.txt"
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  [ ! -e "$TEST_ACTION/node_modules" ]
  [ -f "$TEST_REPO/node_modules/keep.txt" ]
}

@test "clean_node_folder false keeps action node_modules" {
  mkdir -p "$TEST_REPO/node_modules"
  printf 'keep\n' > "$TEST_REPO/node_modules/keep.txt"
  export INPUT_CLEAN_NODE_FOLDER=false
  export INPUT_NO_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  [ -x "$TEST_ACTION/node_modules/.bin/prettier" ]
  [ -f "$TEST_REPO/node_modules/keep.txt" ]
  [[ "$output" != *"Deleting node_modules"* ]]
}

@test "same_commit amends and force-pushes current commit" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  add_remote
  export FAKE_PRETTIER_WRITE_TARGET=script.js
  export INPUT_SAME_COMMIT=true

  run run_action

  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 1 ]
  [ "$(git --git-dir="$TEST_ROOT/remote.git" rev-list --count main)" -eq 1 ]
  [ "$(git -C "$TEST_REPO" log -1 --format=%s)" = "initial" ]
  git --git-dir="$TEST_ROOT/remote.git" show main:script.js | grep -q '^formatted$'
}

@test "add_options are passed to git add" {
  printf 'original\n' > "$TEST_REPO/script.js"
  commit_repo "initial"
  add_remote
  printf 'new\n' > "$TEST_REPO/new.js"
  export FAKE_PRETTIER_WRITE_TARGET=script.js
  export INPUT_ADD_OPTIONS="--update"

  run run_action

  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 2 ]
  git -C "$TEST_REPO" show --name-only --format= HEAD | grep -qx 'script.js'
  ! git -C "$TEST_REPO" show --name-only --format= HEAD | grep -qx 'new.js'
  [ "$(git -C "$TEST_REPO" status --porcelain new.js)" = "?? new.js" ]
}

@test "file_pattern limits staged files" {
  mkdir -p "$TEST_REPO/src"
  printf 'a\n' > "$TEST_REPO/src/a.js"
  printf 'root\n' > "$TEST_REPO/root.js"
  commit_repo "initial"
  add_remote
  printf 'changed\n' > "$TEST_REPO/root.js"
  export FAKE_PRETTIER_WRITE_TARGET=src/a.js
  export INPUT_FILE_PATTERN="src/*.js"

  run run_action

  [ "$status" -eq 0 ]
  [ "$(git -C "$TEST_REPO" rev-list --count HEAD)" -eq 2 ]
  git -C "$TEST_REPO" show --name-only --format= HEAD | grep -qx 'src/a.js'
  ! git -C "$TEST_REPO" show --name-only --format= HEAD | grep -qx 'root.js'
  [ "$(git -C "$TEST_REPO" status --porcelain root.js)" = " M root.js" ]
}
