# Gekidan

**English** | [日本語](README.ja.md)

Gekidan (劇団, *"theater company"*) is an ecosystem of tools for scenario-driven development with coding agents.
You first write a script of how users will actually use the product, and then the tools watch whether development follows that script.

| Name | Role | Where |
|---|---|---|
| [Daihon](https://github.com/maromocooo/Daihon) (台本, *"script"*) | The script format and the shared crate that reads, writes and validates it (`daihon-core`), plus the `daihon` command to see progress | `Daihon/` |
| [Sakka](https://github.com/maromocooo/Sakka) (作家, *"playwright"*) | The agent that writes the script with you in a dialogue: spec, personas, scenarios, requirements and steps | `Sakka/` |
| [Kantoku](https://github.com/maromocooo/Kantoku) (監督, *"director"*) | Runs and watches the development: the watcher, the fix loop, the daemon, notices and the desktop app | `Kantoku/` |
| Yakusha (役者, *"actor"*) | An AI user that plays a persona and tries the product without seeing the steps; it is a mode of the Kantoku watcher | inside `Kantoku/` |

This repository is the parent: it bundles the three repositories as Git submodules.

The desktop app (the Kantoku app) runs on macOS only; the watcher and the command-line tools (`daihon`, `kantoku`, `sakka`) also run on Linux.

## Project status

Gekidan is a young project. Some parts are verified and some parts are not verified yet.
You can see how far it has come in Gekidan's own script (`docs/daihon/`). After building the tools (see Quick start below), run this at the repository root:

```bash
export PATH="$(scripts/tools-dir.sh):$PATH"            # use the tools built by scripts/build-tools.sh
daihon status                                          # each scenario: how far it passed, who marked it and on what evidence
daihon view --out "${TMPDIR:-/tmp}/gekidan-view.html"  # the same progress as one HTML page
```

## What is in this repository

- `docs/gekidan-design.md` is the overall design memo (Japanese), with labels for policies, agreements, provisional decisions and proposals.
- `docs/daihon/` is Gekidan's own script (Daihon v2 format). On macOS a folder named `daihon/` would clash with the submodule `Daihon/`, so it lives under `docs/` and `.daihon.toml` points to it. Its scenarios describe how people use Gekidan, and they are the acceptance criteria for development.
- `CLAUDE.md` and `AGENTS.md` are the rules for agents working in this repository (both have the same contents, in Japanese).

## Quick start

You need only Git, Rust (`cargo`; install it with [rustup](https://rustup.rs)) and `python3` for the sample test bed.
Run the following anywhere: it builds `daihon`, `kantoku` and `sakka` inside the clone and watches the sample script once.
It uses no model, no API key and no SSH key for GitHub. You do not need to put the tools on your `PATH` or make any links.

```bash
git clone --recurse-submodules https://github.com/maromocooo/Gekidan.git
cd Gekidan
scripts/build-tools.sh     # build daihon, kantoku and sakka inside the clone (or in CARGO_TARGET_DIR if set)
scripts/watch-example.sh   # copy the sample script to .quick-start/example/ and watch it once without a model
```

The watch passes the automatic checks of `session-start` with their re-run scripts, and then stops at failing checks such as `session-handoff`.
It stops where the sample test bed (`sample-cli`) is left unfinished on purpose (`handoff` and `watch`).
Seeing the watcher find the unfinished parts and stop there is the point of this sample. The end of the output shows the checks it stopped at.

- The copy of the sample and the watch records are in `.quick-start/example/` (a folder ignored by Git; the records are in `.quick-start/example/daihon/state/`). The original sample (`Daihon/examples/v2`) and the tracked files in the clone do not change.
- The build output goes to `CARGO_TARGET_DIR` if it is set, otherwise to `target/release/` at the top of the clone (`scripts/tools-dir.sh` prints the folder). Keep it, and the second build only rebuilds what changed.

## Getting the latest code (for developers)

```bash
git submodule update --remote   # move Daihon and Kantoku to the tip of dev, and Sakka to the tip of main
```

The submodule URLs use HTTPS. To push over SSH, run `git -C <name> remote set-url --push origin git@github.com:maromocooo/<name>.git` to change only your local push URL.

## Who writes what in the script

Each role may write only its own part of the script.

| | What it may write in the script |
|---|---|
| Sakka | The contents (spec, scenarios, requirements, steps, personas) |
| Kantoku | Only the state (checks and their verification results) |
| Yakusha | Nothing (it hands its findings to Sakka) |
| Coding agents | Nothing |
| People | Results they verified on a real device, and persona approvals |

For how to use each tool, see the README of each repository.

## License

You may use this project under either of the following licenses, at your option:

- MIT License ([LICENSE-MIT](LICENSE-MIT))
- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE))

Unless you explicitly state otherwise, any contribution you intentionally submit for inclusion in this project, as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
