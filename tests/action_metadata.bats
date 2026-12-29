#!/usr/bin/env bats

setup() {
  PROJECT_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test "every action input is mapped to an INPUT_* env variable" {
  inputs="$(awk '/^inputs:/{in_inputs=1;next} /^runs:/{in_inputs=0} in_inputs && /^  [a-z_]+:/{gsub(/:.*/,""); print $1}' "$PROJECT_ROOT/action.yml")"
  [ -n "$inputs" ]

  for input in $inputs; do
    env_name="INPUT_$(printf '%s' "$input" | tr '[:lower:]' '[:upper:]')"
    grep -q "^        ${env_name}:" "$PROJECT_ROOT/action.yml"
  done
}

@test "every INPUT_* env variable maps to a defined action input" {
  env_vars="$(grep -o 'INPUT_[A-Z_]*' "$PROJECT_ROOT/action.yml" | sort -u)"
  [ -n "$env_vars" ]

  for env_name in $env_vars; do
    input="$(printf '%s' "${env_name#INPUT_}" | tr '[:upper:]' '[:lower:]')"
    grep -q "^  ${input}:" "$PROJECT_ROOT/action.yml"
  done
}
