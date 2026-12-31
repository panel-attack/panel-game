# AGENTS.md

Guidance for coding agents working in this repository. The rules every contributor follows are in [CONTRIBUTING.md](CONTRIBUTING.md), and the architecture is in [docs/Understanding the Codebase.md](docs/Understanding%20the%20Codebase.md); read both before changing code. This file holds only what is particular to agents.

## Setup

- Clone [panel-attack-control](https://github.com/panel-attack/panel-attack-control) beside this repository and put its `panelAttackControl` on the PATH, as its [README](https://github.com/panel-attack/panel-attack-control#installing) says. Run the game only through it, never with `love` yourself: it keeps each branch's saves out of the player's profile.
- Run `sh tools/setup.sh` once per clone, so commit messages start from `.gitmessage` and git refuses a commit that breaks the rules `tools/lint` checks, drops a section of the message, or adds a comment nobody judged. Judge each comment it lists yourself, by [Comments](CONTRIBUTING.md#comments).
- `.claude/` holds the Claude Code setup everyone shares: a hook that refuses starting `love` directly, and the `verify-panel-attack` skill, which points at panelAttackControl. Your own settings go in `.claude/settings.local.json`, which git ignores, such as `additionalDirectories` naming your panel-attack-control clone.

## Checking a change

- `panelAttackControl --window=none test` runs the tests every pull request must pass; `--filter=<TestClassName>` runs one class. When a test fails, run only its class and read the whole output and `game.log`, not a grep of them.
- `panelAttackControl diagnostics` runs the diagnostics check pull requests run; never add a warning.
- `panelAttackControl list` and `panelAttackControl help <command>` give the rest, such as replay verification and driving the game. A new command goes in panel-attack-control, never in this repository.

## When a reviewer corrects you

Fix the mistake, and if it shows a rule [CONTRIBUTING.md](CONTRIBUTING.md) doesn't have, add the rule there. Prefer a rule a check can enforce, as `tools/lint` enforces the first word and `_` rules of function names and the one `and` or `or` an assignment or `return` may use.
