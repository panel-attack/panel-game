---
name: verify-panel-attack
description: "Drive the real Panel Attack client from a command with panelAttackControl and capture evidence: walk menus and matches the way a player does, screenshot, check what the game did. Use to prove a client change works, to reproduce a bug in the running game, or whenever 'verify it in the app' comes up."
---

# Verify Panel Attack

Everything goes through [panelAttackControl](https://github.com/panel-attack/panel-attack-control), cloned beside
this checkout and on the PATH. Never start `love` yourself: it saves into the player's own profile. Read the tool's
`README.md` and `AGENTS.md` first; they say how to run it, where its results go and how to write a command.

```bash
panelAttackControl list                                  # every command
panelAttackControl help verify/vsSelfMatch               # what one does and its flags
panelAttackControl --window=none suite verify/offline    # every screen reachable without a server
```

- `verify/` holds the checks of each feature; run the one for the feature changed before writing a new one.
- A new check is a command in panel-attack-control's `panelAttackControlRuntime/scripts/`, never in this repository.
  What `bot` can do is documented on `Bot` in its `panelAttackControlRuntime/ScriptRunner.lua`; menu navigation is
  in `scripts/lib/menus.lua`.
- Pass `--window=none` unless screenshots are the evidence.

## What counts as proof

- Reach the feature through the menus a player uses, never by pushing a scene or setting config directly. Setting
  state to reach an edge case is fine once the main path is proven, and the log says so.
- Photograph the action and the state it produced, not only the end screen, and log `bot:summarizeState()` beside
  the claim.
- Check side effects where the feature has them, such as a replay saved or a value written to `conf.json`.
- The exit status is the verdict: 0 is a proof, anything else a failure. Before calling a failure a game bug, rule
  out the harness with `panelAttackControl doctor`, which checks that the shared game is open and its log has no
  errors, and with the results folder's `game.log`.
