# Contributing

Thanks for your interest in contributing!

1. Please create a ticket (issue) describing the bug or feature before starting work.
2. Branch from `dev` and open your pull request against `dev` — never against `master`.
3. Use Conventional Commit prefixes: `fix:` for patch changes, `feat:` for minor changes, and `breaking:` / `BREAKING CHANGE:` / `!:` for major changes. Other prefixes (e.g. `docs:`, `test:`, `chore:`) do not trigger release tags.
4. Add or update tests for your change and make sure all tests pass locally by running `./tests/run_tests.sh`. CI runs ShellCheck, actionlint, Bats, and end-to-end tests; all checks must pass before merging.

By contributing, you agree that your contributions are licensed under the repository's MIT License.
