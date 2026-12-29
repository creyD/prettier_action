#!/bin/bash
# e is for exiting the script automatically if a command fails, u is for exiting if a variable is not set
# x would be for showing the commands before they are executed
set -eu
shopt -s globstar
if [ "${INPUT_DOTGLOB:-false}" = "true" ]; then
  shopt -s dotglob
fi

# FUNCTIONS
# Function for setting up git env in the docker container (copied from https://github.com/stefanzweifel/git-auto-commit-action/blob/master/entrypoint.sh)
_git_setup ( ) {
    cat <<- EOF > "$HOME/.netrc"
      machine github.com
      login $GITHUB_ACTOR
      password $INPUT_GITHUB_TOKEN
      machine api.github.com
      login $GITHUB_ACTOR
      password $INPUT_GITHUB_TOKEN
EOF
    chmod 600 "$HOME/.netrc"

    # If GIT_IDENTITY="actor"
    if [ "$INPUT_GIT_IDENTITY" = "author" ]; then
      git config --global user.name "$GITHUB_ACTOR"
      git config --global user.email "$GITHUB_ACTOR_ID+$GITHUB_ACTOR@users.noreply.github.com"
    elif [ "$INPUT_GIT_IDENTITY" = "actions" ]; then
      git config --global user.email "actions@github.com"
      git config --global user.name "GitHub Action"
    else
      echo "GIT_IDENTITY must be either 'author' or 'actions'";
      exit 1;
    fi;
}

# Checks if any files are changed
_git_changed() {
    [[ -n "$(git status -s)" ]]
}

PRETTIER_CWD="${INPUT_WORKING_DIRECTORY:-.}"
PRETTIER_BIN="$GITHUB_ACTION_PATH/node_modules/.bin/prettier"

if [ ! -d "$PRETTIER_CWD" ]; then
  echo "Working directory not found: $PRETTIER_CWD"
  exit 1
fi

(
# Install prettier in the action directory so the repository stays clean
cd "$GITHUB_ACTION_PATH"

echo "Installing prettier..."

npm install --silent --no-save --no-package-lock "prettier@$INPUT_PRETTIER_VERSION"

# Install plugins
if [ -n "$INPUT_PRETTIER_PLUGINS" ]; then
    if [ "$INPUT_ALLOW_OTHER_PLUGINS" != "true" ]; then
        for plugin in $INPUT_PRETTIER_PLUGINS; do
            echo "Checking plugin: $plugin"
            # check regex against @prettier/xyz
            if ! echo "$plugin" | grep -Eq '(@prettier\/plugin-|(@[a-z\-]+\/)?prettier-plugin-){1}([a-z\-]+)'; then
                echo "$plugin does not seem to be a valid @prettier/plugin-x plugin. Exiting."
                exit 1
            fi
        done
    fi
    # shellcheck disable=SC2086 # allow multiple space-separated plugins
    npm install --silent --no-save --no-package-lock $INPUT_PRETTIER_PLUGINS
fi
)

# Prettier discovers config and .prettierignore from the working directory.
if [ "${INPUT_USE_REPO_CONFIG:-false}" = "true" ] && [ "$INPUT_PRETTIER_OPTIONS" = "--write **/*.js" ]; then
  INPUT_PRETTIER_OPTIONS="--write ."
fi

PRETTIER_IGNORE_ARGS=()
if [ "$INPUT_ONLY_CHANGED" = true ] || [ "$INPUT_ONLY_CHANGED_PR" = true ]; then
  if $INPUT_ONLY_CHANGED; then
    BASE_BRANCH=HEAD~1
  else
    BASE_BRANCH="origin/${GITHUB_BASE_REF:?GITHUB_BASE_REF is required for only_changed_pr}"
  fi

  PRETTIER_IGNORE_FILE=$(mktemp)
  PRETTIER_FILES=$(mktemp)
  PRETTIER_CHANGED=$(mktemp)
  ( cd "$PRETTIER_CWD" && git -c core.quotepath=off ls-files --cached --others --exclude-standard | sort -u ) > "$PRETTIER_FILES"
  ( cd "$PRETTIER_CWD" && git -c core.quotepath=off diff --name-only --relative "$BASE_BRANCH...HEAD" | sort -u ) > "$PRETTIER_CHANGED"
  {
    if [ -f "$PRETTIER_CWD/.prettierignore" ] && [[ "$INPUT_PRETTIER_OPTIONS" != *--ignore-path* ]]; then
      cat "$PRETTIER_CWD/.prettierignore"
      echo
    fi
    comm -23 "$PRETTIER_FILES" "$PRETTIER_CHANGED"
  } > "$PRETTIER_IGNORE_FILE"
  rm -f "$PRETTIER_FILES" "$PRETTIER_CHANGED"
  PRETTIER_IGNORE_ARGS=(--ignore-path "$PRETTIER_IGNORE_FILE")
fi

PLUGIN_LINKS=()
if [ -n "$INPUT_PRETTIER_PLUGINS" ]; then
  for plugin in $INPUT_PRETTIER_PLUGINS; do
    plugin_pkg=$(printf '%s\n' "$plugin" | sed -E 's/^(@[^/]+\/[^@]+|[^@]+).*/\1/')
    plugin_src="$GITHUB_ACTION_PATH/node_modules/$plugin_pkg"
    plugin_dest="$PRETTIER_CWD/node_modules/$plugin_pkg"
    [ -d "$plugin_src" ] || continue
    if [ -e "$plugin_dest" ] || [ -L "$plugin_dest" ]; then
      continue
    fi
    if mkdir -p "$(dirname "$plugin_dest")" 2>/dev/null && ln -s "$plugin_src" "$plugin_dest" 2>/dev/null; then
      PLUGIN_LINKS+=("$plugin_dest")
    fi
  done
fi

PRETTIER_RESULT=0
PRETTIER_LOG=$(mktemp)
echo "Prettifying files..."
if [ "$INPUT_ONLY_SHOW_CHANGED" = "true" ]; then
  # shellcheck disable=SC2086 # allow glob expansion and option word splitting
  ( cd "$PRETTIER_CWD" && "$PRETTIER_BIN" "${PRETTIER_IGNORE_ARGS[@]}" $INPUT_PRETTIER_OPTIONS 2>&1 ) | tee "$PRETTIER_LOG" >/dev/null
  PRETTIER_RESULT=${PIPESTATUS[0]}
else
  echo "Files:"
  # shellcheck disable=SC2086 # allow glob expansion and option word splitting
  ( cd "$PRETTIER_CWD" && "$PRETTIER_BIN" "${PRETTIER_IGNORE_ARGS[@]}" $INPUT_PRETTIER_OPTIONS 2>&1 ) | tee "$PRETTIER_LOG"
  PRETTIER_RESULT=${PIPESTATUS[0]}
fi

PRETTIER_HAS_ERROR=false
if grep -q '^\[error\]' "$PRETTIER_LOG"; then
  PRETTIER_HAS_ERROR=true
fi
if [ "$INPUT_ONLY_SHOW_CHANGED" = "true" ] && { [ "$PRETTIER_RESULT" -ne 0 ] || [ "$PRETTIER_HAS_ERROR" = true ]; }; then
  cat "$PRETTIER_LOG"
fi
rm -f "$PRETTIER_LOG"
if [ -n "${PRETTIER_IGNORE_FILE:-}" ]; then
  rm -f "$PRETTIER_IGNORE_FILE"
fi
if [ "${#PLUGIN_LINKS[@]}" -gt 0 ]; then
  for plugin_link in "${PLUGIN_LINKS[@]}"; do
    rm -f "$plugin_link"
  done
  for plugin_link in "${PLUGIN_LINKS[@]}"; do
    rmdir "$(dirname "$plugin_link")" 2>/dev/null || true
  done
  rmdir "$PRETTIER_CWD/node_modules" 2>/dev/null || true
fi

if [ "$PRETTIER_RESULT" -ne 0 ] || [ "$PRETTIER_HAS_ERROR" = true ]; then
  echo "Problem running prettier with $INPUT_PRETTIER_OPTIONS" >> "$GITHUB_STEP_SUMMARY"
  exit 1
fi

echo "Prettier result: $PRETTIER_RESULT"

# Removing the node_modules folder installed by the action
if $INPUT_CLEAN_NODE_FOLDER; then
  echo "Deleting node_modules/ folder..."
  if [ -d "$GITHUB_ACTION_PATH/node_modules" ]; then
    rm -r "$GITHUB_ACTION_PATH/node_modules"
  else
    echo "No node_modules/ folder."
  fi
fi

if [ "$INPUT_ONLY_SHOW_CHANGED" = "true" ] && _git_changed; then
  echo "Changed files:"
  git status --short | tee -a "$GITHUB_STEP_SUMMARY"
fi

# To keep runtime good, just continue if something was changed
if _git_changed; then
  # case when --write is used with dry-run so if something is unpretty there will always have _git_changed
  if $INPUT_DRY; then
    echo "Unpretty Files Changes:"
    git diff
    if $INPUT_NO_COMMIT; then
        echo "There are changes that won't be committed, you can use an external job to do so."
    else
        echo "Finishing dry-run. Exiting before committing."
        exit 1
    fi
  else
    if $INPUT_NO_COMMIT; then
      echo "There are changes that won't be committed, you can use an external job to do so."
      exit 0
    fi

    # Calling method to configure the git environment
    _git_setup

    # Add changes to git
    git add ${INPUT_ADD_OPTIONS:+"$INPUT_ADD_OPTIONS"} "${INPUT_FILE_PATTERN}" || echo -e "Problem adding your files via 'git add':\n  flags: ${INPUT_ADD_OPTIONS:+"$INPUT_ADD_OPTIONS"}\n  pattern: ${INPUT_FILE_PATTERN}"

    # Commit and push changes back
    if $INPUT_SAME_COMMIT; then
      echo "Amending the current commit..."
      git pull
      git commit --amend --no-edit --allow-empty
      git push origin -f
    else
      if [ "$INPUT_COMMIT_DESCRIPTION" != "" ]; then
          git commit -m "$INPUT_COMMIT_MESSAGE" -m "$INPUT_COMMIT_DESCRIPTION" --author="$GITHUB_ACTOR <$GITHUB_ACTOR@users.noreply.github.com>" ${INPUT_COMMIT_OPTIONS:+"$INPUT_COMMIT_OPTIONS"} || echo "No files added to commit"
      else
          git commit -m "$INPUT_COMMIT_MESSAGE" --author="$GITHUB_ACTOR <$GITHUB_ACTOR@users.noreply.github.com>" ${INPUT_COMMIT_OPTIONS:+"$INPUT_COMMIT_OPTIONS"} || echo "No files added to commit"
      fi
      # shellcheck disable=SC2086 # allow multiple space-separated push options
      git push origin ${INPUT_PUSH_OPTIONS:-}
    fi
    echo "Changes pushed successfully."
  fi
else
  # case when --check is used so there will never have something to commit but there are unpretty files
  if [ "$PRETTIER_RESULT" -eq 1 ]; then
    echo "Prettier found unpretty files!"
    exit 1
  else
    echo "Finishing dry-run."
  fi
  echo "No unpretty files!"
  echo "Nothing to commit. Exiting."
fi
