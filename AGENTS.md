# AGENTS.md

This repo is `creyD/prettier_action`, a composite GitHub Action used by thousands of repositories with different Prettier versions, configs, plugins, directories, and workflow setups. Treat every change as high risk: preserve existing defaults and behaviour unless a ticket explicitly asks for a change, and update docs and tests for any intentional change.

## Workflow

1. Create/find a ticket (issue) first. Do not start implementation without a ticket unless the maintainer explicitly says otherwise.
2. Branch from `dev`.
3. Open pull requests against `dev` — **never against `master`**.
4. Use Conventional Commit prefixes:
   - `fix:` → patch
   - `feat:` → minor
   - `breaking:`, `BREAKING CHANGE:`, or `!:` → major
   Commits with other prefixes (e.g. `docs:`, `test:`, `chore:`, `ci:`) do not trigger a release tag; the tagging workflow ignores them.
5. All checks must pass before merge:
   - Bats tests
   - ShellCheck
   - actionlint
   - End-to-end CI matrix (Prettier 2.8.8 / 3.6.2)
6. Never force-push `master` or release tags. Do not rewrite release history. Keep existing tags (`v4.x.y`, `v4.6`, etc.) intact.

## Testing

Run the full local Bats suite from the repo root:

```sh
./tests/run_tests.sh
```

Run static checks:

```sh
shellcheck entrypoint.sh tests/run_tests.sh tests/test_helper.bash
```

The CI workflow `.github/workflows/test.yml` runs:
- `bats` job: ShellCheck, actionlint v1.7.12, and `./tests/run_tests.sh`
- `e2e` job: the local composite action via `uses: ./` against real Prettier 2.8.8 and 3.6.2

When adding behaviour, add or update tests in `tests/entrypoint.bats` or `tests/options.bats`. Bats tests use stubbed `npm` and Prettier binaries for fast, deterministic coverage of `entrypoint.sh`. Do not rely only on mocked tests for new Prettier/config/plugin/working-directory behaviour: make sure the E2E matrix covers it or explain why it cannot.

The test workflow uses standard GitHub Actions and is intended to be runnable through `act` where the runner image provides `shellcheck`/curl/tar. `act` is useful locally, but GitHub-hosted CI is authoritative.

## Repo conventions and risk rules

- Public inputs are part of the API. Do not remove or rename inputs, change defaults, or change existing error/exit behaviour without a ticket and a documented compatibility note.
- New inputs must default to the old behaviour (usually `false`).
- Be careful with `no_commit`, `dry`, `only_changed`, `only_changed_pr`, `working_directory`, `prettier_version`, `prettier_plugins`, `clean_node_folder`, and commit/push identity paths — workflows depend on their exact semantics.
- Keep `entrypoint.sh` POSIX-friendly Bash (it runs on `ubuntu-latest` with `bash`), avoid new required host binaries, and keep action.yml env mapping in sync with new inputs.
- Update `README.md` parameter table and examples when inputs or behaviour change.
- Releases and tags are automated:
  - `dev` pushes get pre-release tags such as `v4.7.0-SNAPSHOT.15.sha.<short-sha>`
  - `master` pushes get stable tags such as `v4.7.0`
  - Tagging workflow is `.github/workflows/tag.yml`
- Do not add dependencies or change pinned action SHAs/checksums without checking Renovate/CI compatibility.
