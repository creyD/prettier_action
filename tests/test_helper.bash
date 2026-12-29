#!/usr/bin/env bash

setup_sandbox() {
  TEST_ROOT="$(mktemp -d)"
  TEST_ACTION="$TEST_ROOT/action"
  TEST_REPO="$TEST_ROOT/repo"
  TEST_HOME="$TEST_ROOT/home"
  TEST_BIN="$TEST_ROOT/bin"
  TEST_SUMMARY="$TEST_ROOT/summary"
  export TEST_ROOT TEST_ACTION TEST_REPO TEST_HOME TEST_BIN TEST_SUMMARY

  mkdir -p "$TEST_ACTION/node_modules/.bin" "$TEST_REPO" "$TEST_HOME" "$TEST_BIN"
  : > "$TEST_SUMMARY"
  cp "$BATS_TEST_DIRNAME/../entrypoint.sh" "$TEST_ACTION/entrypoint.sh"
  chmod +x "$TEST_ACTION/entrypoint.sh"

  cat > "$TEST_BIN/npm" <<'EOF'
#!/usr/bin/env bash
[ -n "${FAKE_NPM_ARGS_LOG:-}" ] && printf '%s\n' "$@" >> "$FAKE_NPM_ARGS_LOG"
exit 0
EOF
  chmod +x "$TEST_BIN/npm"

  cat > "$TEST_ACTION/node_modules/.bin/prettier" <<'EOF'
#!/usr/bin/env bash
[ -n "${FAKE_PRETTIER_ARGS_LOG:-}" ] && printf '%s\n' "$@" > "$FAKE_PRETTIER_ARGS_LOG"

if [ -n "${FAKE_PRETTIER_IGNORE_CAPTURE:-}" ]; then
  previous=""
  for arg in "$@"; do
    if [ "$previous" = "--ignore-path" ]; then
      cp "$arg" "$FAKE_PRETTIER_IGNORE_CAPTURE"
    fi
    previous="$arg"
  done
fi

if [ -n "${FAKE_PRETTIER_INFO_LOG:-}" ]; then
  {
    printf 'cwd=%s\n' "$PWD"
    if [ -L node_modules/@prettier/plugin-xml ]; then
      printf 'plugin_link=yes\n'
    else
      printf 'plugin_link=no\n'
    fi
  } > "$FAKE_PRETTIER_INFO_LOG"
fi

if [ "${FAKE_PRETTIER_EXIT0_ERROR:-false}" = "true" ]; then
  echo "[error] No parser could be inferred for file: test.xyz"
  exit 0
fi
if [ "${FAKE_PRETTIER_FAIL:-false}" = "true" ]; then
  echo "[error] simulated prettier failure" >&2
  exit "${FAKE_PRETTIER_EXIT_CODE:-2}"
fi
if [ "${FAKE_PRETTIER_WARN:-false}" = "true" ]; then
  echo "[warn] simulated formatting warning"
  exit 1
fi
if [ -n "${FAKE_PRETTIER_WRITE_TARGET:-}" ]; then
  printf 'formatted\n' >> "$FAKE_PRETTIER_WRITE_TARGET"
fi
EOF
  chmod +x "$TEST_ACTION/node_modules/.bin/prettier"

  export FAKE_NPM_ARGS_LOG="$TEST_ROOT/npm-args"
  export FAKE_PRETTIER_ARGS_LOG="$TEST_ROOT/prettier-args"
  export FAKE_PRETTIER_IGNORE_CAPTURE="$TEST_ROOT/prettier-ignore"
  export FAKE_PRETTIER_INFO_LOG="$TEST_ROOT/prettier-info"
  : > "$FAKE_NPM_ARGS_LOG"
  : > "$FAKE_PRETTIER_ARGS_LOG"
  : > "$FAKE_PRETTIER_IGNORE_CAPTURE"
  : > "$FAKE_PRETTIER_INFO_LOG"

  git -C "$TEST_REPO" init -q -b main
}

teardown_sandbox() {
  if [ -n "${TEST_ROOT:-}" ] && [ -d "$TEST_ROOT" ]; then
    rm -rf "$TEST_ROOT"
  fi
}

add_fake_plugin() {
  local package="$1"
  mkdir -p "$TEST_ACTION/node_modules/$package"
  printf 'module.exports = {};\n' > "$TEST_ACTION/node_modules/$package/index.js"
}

commit_repo() {
  git -C "$TEST_REPO" add -A
  git -C "$TEST_REPO" -c user.name="Test User" -c user.email="test@example.com" commit -qm "$1"
}

add_remote() {
  git init --bare -q "$TEST_ROOT/remote.git"
  git -C "$TEST_REPO" remote add origin "$TEST_ROOT/remote.git"
  git -C "$TEST_REPO" push -qu origin main
}

run_action() {
  local env_args=(
    "PATH=$TEST_ACTION/node_modules/.bin:$TEST_BIN:/usr/local/bin:/usr/bin:/bin"
    "HOME=$TEST_HOME"
    "GIT_CONFIG_GLOBAL=$TEST_HOME/.gitconfig"
    "GITHUB_ACTOR=test-actor"
    "GITHUB_ACTOR_ID=12345"
    "GITHUB_ACTION_PATH=$TEST_ACTION"
    "GITHUB_STEP_SUMMARY=$TEST_SUMMARY"
    "INPUT_COMMIT_MESSAGE=${INPUT_COMMIT_MESSAGE:-Prettified Code!}"
    "INPUT_COMMIT_DESCRIPTION=${INPUT_COMMIT_DESCRIPTION-}"
    "INPUT_SAME_COMMIT=${INPUT_SAME_COMMIT:-false}"
    "INPUT_ADD_OPTIONS=${INPUT_ADD_OPTIONS-}"
    "INPUT_COMMIT_OPTIONS=${INPUT_COMMIT_OPTIONS-}"
    "INPUT_PUSH_OPTIONS=${INPUT_PUSH_OPTIONS-}"
    "INPUT_FILE_PATTERN=${INPUT_FILE_PATTERN:-*}"
    "INPUT_PRETTIER_OPTIONS=${INPUT_PRETTIER_OPTIONS:---write **/*.js}"
    "INPUT_DRY=${INPUT_DRY:-false}"
    "INPUT_NO_COMMIT=${INPUT_NO_COMMIT:-false}"
    "INPUT_PRETTIER_VERSION=${INPUT_PRETTIER_VERSION:-3.6.2}"
    "INPUT_ONLY_CHANGED=${INPUT_ONLY_CHANGED:-false}"
    "INPUT_ONLY_CHANGED_PR=${INPUT_ONLY_CHANGED_PR:-false}"
    "INPUT_ONLY_SHOW_CHANGED=${INPUT_ONLY_SHOW_CHANGED:-false}"
    "INPUT_PRETTIER_PLUGINS=${INPUT_PRETTIER_PLUGINS:-}"
    "INPUT_WORKING_DIRECTORY=${INPUT_WORKING_DIRECTORY-}"
    "INPUT_GITHUB_TOKEN=${INPUT_GITHUB_TOKEN:-test-token}"
    "INPUT_CLEAN_NODE_FOLDER=${INPUT_CLEAN_NODE_FOLDER:-true}"
    "INPUT_GIT_IDENTITY=${INPUT_GIT_IDENTITY:-actions}"
    "INPUT_ALLOW_OTHER_PLUGINS=${INPUT_ALLOW_OTHER_PLUGINS:-false}"
    "INPUT_DOTGLOB=${INPUT_DOTGLOB:-false}"
    "INPUT_USE_REPO_CONFIG=${INPUT_USE_REPO_CONFIG:-false}"
    "FAKE_NPM_ARGS_LOG=$FAKE_NPM_ARGS_LOG"
    "FAKE_PRETTIER_ARGS_LOG=$FAKE_PRETTIER_ARGS_LOG"
    "FAKE_PRETTIER_IGNORE_CAPTURE=$FAKE_PRETTIER_IGNORE_CAPTURE"
    "FAKE_PRETTIER_INFO_LOG=$FAKE_PRETTIER_INFO_LOG"
    "FAKE_PRETTIER_EXIT0_ERROR=${FAKE_PRETTIER_EXIT0_ERROR:-false}"
    "FAKE_PRETTIER_FAIL=${FAKE_PRETTIER_FAIL:-false}"
    "FAKE_PRETTIER_EXIT_CODE=${FAKE_PRETTIER_EXIT_CODE:-2}"
    "FAKE_PRETTIER_WARN=${FAKE_PRETTIER_WARN:-false}"
    "FAKE_PRETTIER_WRITE_TARGET=${FAKE_PRETTIER_WRITE_TARGET:-}"
  )

  if [ "${GITHUB_BASE_REF+x}" = "x" ]; then
    env_args+=("GITHUB_BASE_REF=$GITHUB_BASE_REF")
  fi

  (
    cd "$TEST_REPO" || exit 1
    env -i "${env_args[@]}" bash "$TEST_ACTION/entrypoint.sh"
  ) 2>&1
}
