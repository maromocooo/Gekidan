# Gekidan

[![Quick start](https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml/badge.svg?branch=main)](https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml)
[![gekidan](https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml/badge.svg?branch=main)](https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml)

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
If you cloned v0.2.0 and its tests fail from 2026-12-10, nothing is broken: the deadline of a sample spike in the examples has passed, and v0.2.1 fixes this (`example-deadline-steady`).
In v0.2.0, Sakka could not start the agent on Linux; v0.2.1 fixes this (`sakka-prompt-in-file`).
If you set your own command with `SAKKA_AGENT_CMD` and it has neither `{prompt}` nor `{prompt_file}`, the last argument is now a short text telling the agent to read the instruction file, not the full prompt.

You can see how far it has come in Gekidan's own script (`docs/daihon/`). After building the tools (see Quick start below), run this at the repository root:

```bash
export PATH="$(scripts/tools-dir.sh):$PATH"            # use the tools built by scripts/build-tools.sh
daihon status                                          # each scenario: how far it passed, who marked it and on what evidence
daihon view --out "${TMPDIR:-/tmp}/gekidan-view.html"  # the same progress as one HTML page
```

Used heavily while building Gekidan itself (so far only on macOS and with Claude Code), and passing in its own script:

- The watcher `kantoku watch` re-runs checks without a model and records who marked each check and on what evidence (`watch-once`, `watch-rerun`).
- The fix loop `kantoku fix` has been run about 30 times while building Gekidan. Each time it re-watched the whole script at the end and said whether to merge, and that verdict was followed (`recheck-before-merge`, `rerun-before-done`).
- `sakka write` writes Gekidan's own script and commits only the script changes, and the page of `daihon view` records approvals and checks by people (`sakka-auto-commit`, `browser-view`).

Tried once by hand:

- The maintainer went through it once by hand on 2026-12-04, on macOS with Claude Code: writing a new script with Sakka in a dialogue from an empty project, watching it, and passing it with the fix loop. It is not verified yet as checks of Gekidan's own script (`write-script` and `review-changes` do not pass yet).
- The maintainer tried the front door and the daemon once for real on 2026-12-07, on macOS with Claude Code: a small throwaway project made with `gekidan new`, requests sent with `gekidan ask` (by an agent standing in for a secretary), personas approved by hand, and the daemon `kantoku auto-fix` (limits: 2 runs a day, 30 minutes a run) ran the two queued scenarios one at a time and merged both into the project's `dev` after one try each.

Not verified yet:

- Sakka, the watcher and the fix loop have run only with Claude Code (`claude`), not with other agents such as `codex` or `agy`.
- These exist as features but are not verified through Gekidan's own script yet: Yakusha's rehearsal (`rehearsal`; no rehearsal has been run yet), the judge model (`judge-select`), the script view in the desktop app (`app-view`), and watching on a real Linux machine (`watch-on-linux`). What CI runs on Linux differs by repository: Daihon and Sakka run their builds and tests (`cargo test`); Gekidan builds and tests `gekidan` and runs the Quick start; Kantoku builds the CLI, watches once without a model, starts and stops the daemon, and runs the tests of its three crates (`kantoku-cli`, `kantoku-core` and `kantoku-judge`); Kantoku's desktop app is neither built nor tested in CI. The scenario that checks the CI results, `linux-ci-pass`, now passes: on CI's Linux, all three tools (Daihon, Sakka and Kantoku) pass their builds and tests. The evidence is the records of the CI runs, kept with `daihon ci record`; it is not a check by a person, and the tool does not check the runs themselves. What is verified is only the builds and tests on CI's Linux. Nobody has yet used the tools on a real Linux machine through a conversation with Sakka or the fix loop, so `watch-on-linux` stays unverified.
- Not seen for real in the 2026-12-07 try (both runs merged on the first try): the daemon stopping to wait for the owner's decision (`owner_decision`), stopping at the agent's usage limit (`agent_limit`), not starting a third run once it has reached `runs_per_day` for the day, and cutting a run off at its time limit (`run_time`; both runs finished well within it).

Most of the text the tools print (the output of `daihon`, `kantoku` and `sakka`, and the text of the Sakka skill) is in Japanese.

## What is in this repository

- `docs/gekidan-design.md` is the overall design memo (Japanese), with labels for policies, agreements, provisional decisions and proposals.
- `docs/daihon/` is Gekidan's own script (Daihon v2 format). On macOS a folder named `daihon/` would clash with the submodule `Daihon/`, so it lives under `docs/` and `.daihon.toml` points to it. Its scenarios describe how people use Gekidan, and they are the acceptance criteria for development.
- `gekidan/` is the front door `gekidan` (a Rust crate with its own workspace), built with `scripts/build-gekidan.sh`.
- `CLAUDE.md` and `AGENTS.md` are the rules for agents working in this repository (both have the same contents, in Japanese).

## Quick start

You need only Git, Rust 1.89 or later (`cargo`; install it with [rustup](https://rustup.rs)) and `python3` for the sample test bed.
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
The watch also reports `session-handoff/s1-c1` as needing its re-run script rewritten (the message is printed in Japanese because the output of the tools, such as `kantoku`, is in Japanese); this is part of the sample too: an outdated re-run script is left there on purpose to show how a check looks after its definition changed.
To see the page of the sample script, run `scripts/view-example.sh` after the watch. It writes one HTML file under `.quick-start/` and prints where it is; add `--serve` (and `--port <number>`) to serve a page with record buttons on 127.0.0.1 instead.

- The copy of the sample and the watch records are in `.quick-start/example/` (a folder ignored by Git; the records are in `.quick-start/example/daihon/state/`). The original sample (`Daihon/examples/v2`) and the tracked files in the clone do not change.
- The build output goes to `CARGO_TARGET_DIR` if it is set, otherwise to `target/release/` at the top of the clone (`scripts/tools-dir.sh` prints the folder). Keep it, and the second build only rebuilds what changed.

## Using it in your own project

After the Quick start, you can use the tools you built on a project of your own.
Run the following in your project's Git repository (it may have no script yet). Replace `/path/to/Gekidan` with the folder of your clone.

```bash
export PATH="$(/path/to/Gekidan/scripts/tools-dir.sh):$PATH"   # put daihon, kantoku and sakka on your PATH
sakka install --target claude          # put the Sakka skill in .claude/skills/sakka/
sakka write                            # write the script with Sakka in a dialogue; when it validates, only the script changes are committed
kantoku watch --once                   # watch the script once
kantoku fix --root . --scenario <id>   # have the developer agent build what a failing scenario needs, then watch again
daihon view --serve                    # see what you have to do and the progress as a page at http://127.0.0.1:8787
```

- You need an agent CLI. The default is Claude Code (`claude`). Sakka and the watcher call it; they use your own sign-in of that CLI, and the commands above need no key of their own.
- To use another agent, pick `codex` or `agy`: for Sakka, give `--target` to `sakka install` and `--agent` to `sakka write` (for example `sakka install --target codex` and `sakka write --agent codex`); for the strong model of the watcher, set `KANTOKU_STRONG_MODEL` (for example `KANTOKU_STRONG_MODEL=codex`).
- After a watch fails, `kantoku fix` files a task from the failing checks of the scenario and asks `[y/N]` before handing it to the developer agent (`claude` by default; `--worker` picks another). At the end it watches the whole script again, and the last line of its output is the verdict: whether to merge. The verdict only says that the checks of the script pass and does not look at the contents of the diff, so read the diff yourself before you merge.
- Some things only you do: read each persona and approve it with `daihon approve persona` followed by its id (Sakka prints the command), and verify the `[manual]` checks on a real device yourself. The page of `daihon view --serve` has buttons for both.
- Not verified yet: the maintainer went through the commands above once by hand on 2026-12-04, on macOS with Claude Code (writing a script with Sakka in a dialogue on an empty project, watching it, and passing it with the fix loop), but this is not verified yet as checks of Gekidan's own script (`write-script` and `review-changes`). Running Sakka, the watcher or the fix loop with an agent other than Claude Code is not verified either.

## Seeing all your projects in one place (`gekidan status`)

The front door `gekidan` is a thin layer on top of the three tools. Register your projects once, and `gekidan status` shows, for each of them, what is moving and what waits for you, in one place.

```bash
scripts/build-gekidan.sh                                     # build gekidan next to daihon, kantoku and sakka (scripts/tools-dir.sh prints the folder)
export PATH="$(scripts/tools-dir.sh):$PATH"                  # gekidan calls daihon, kantoku and sakka from your PATH
gekidan project add /path/to/your/project --name my-app      # register a project (kept as an absolute path)
gekidan project list                                         # list them; gekidan project remove my-app unregisters one
gekidan status                                               # one screen for all registered projects
gekidan status --json                                        # the same contents for agents and scripts
```

- For each project it shows: the number of scenarios by status, the fix queue and why each scenario is in it, the watch state, what waits for you, the lines Sakka added or changed for your requests in the last 7 days, and the command to open the page (`daihon view`).
- What waits for you has four kinds, each with the command to run next: `approval` (a persona to approve with `daihon approve persona <id>`, in your own terminal), `manual` (a check to verify on a real device; `kantoku manual` or the page of `daihon view --serve`), `decision` (a stuck finding to sort out with `sakka consult --finding <id>`, or a spike that came back no-go or conditional, or passed its deadline with no result, to decide how to go on with `sakka consult --spike <id>`; the same spikes the page shows as decision cards) and `question` (a question Sakka asked; answer it with `sakka answer`).
- With `--json` it prints one object with a `projects` array; each item has `name`, `path`, `progress`, `waiting`, `changes`, `page` and `error`.
- It only reads the `--json` output of `daihon`, `kantoku` and `sakka`, does not read the script files itself and changes no file except its own list of projects. If a project cannot be read or a tool is missing, that project gets an `error` and the others are still shown (the exit code stays 0).
- The list of projects is kept in `GEKIDAN_HOME` if set, otherwise in `$XDG_CONFIG_HOME/gekidan` or `~/.config/gekidan`.
- It has no command to record approvals or manual checks. You record them yourself with the commands it shows. Agents (with `DAIHON_AGENT` set) can use it the same way.
- `gekidan build-info` prints the commit the binary was built from, its source folder (`gekidan/` in this repository), the source hash then and now, and whether the source now is the same, different or cannot be compared (the text output is in Japanese), in the same shape as `kantoku build-info`, `daihon build-info` and `sakka build-info`. `gekidan build-info --json` prints one object with exactly `name` (`gekidan`), `version` (the same as `gekidan --version`), `commit`, `source`, `source_hash`, `source_hash_now` and `source_check` (`same` / `different` / `unknown`); the exit code is 0. The hash follows the contents of the files, never their times, and every rebuild puts the hash of its source into the binary.
- `GEKIDAN_BUILD_SOURCE=<folder>` makes `gekidan build-info` compare that folder as the source now; `source` shows it. When the folder does not exist, `source_check` is `unknown`, `source_hash_now` is `null` and the exit code stays 0. Before its verdict, `kantoku fix` asks the `gekidan` on your `PATH` with `build-info --json` too, so a fix loop on Gekidan does not judge with an old front door.

### Starting a new project (`gekidan new`)

`gekidan new` starts a new project in its own repository (for example a plugin that lives outside Gekidan) and registers it, so you can go straight to `gekidan ask`.

```bash
gekidan new ~/src/herd-plugin --name herd-plugin                          # create, initialize and register
gekidan new ~/src/herd-plugin --name herd-plugin --title "Herd plugin"    # with a display title for the spec
gekidan new ~/src/codex-app --name codex-app --agent codex --json         # Sakka's skill for Codex; one JSON object
gekidan ask herd-plugin "List the open panes"                             # then ask for the first piece of work
```

- The place is always given. It must not exist yet or be an empty folder.
- It makes, in order: a Git repository on the `dev` branch (`git init`), the script template (`daihon init --v2 --project <name>`, with `--title` passed on, plus `approvals = true` and `spikes = true` under `[commit]` in `.daihon.toml`), Sakka's skill (`sakka install --target <agent>`; `--agent` is `claude`, `codex` or `agy`, default `claude`), the first commit with all of it (the skill folder included, so the working tree is clean), and the registration under `--name`.
- It does not create a GitHub repository, adds no remote and sends nothing anywhere. Add a remote yourself when you want one.
- The commit uses this machine's Git identity as it is; Gekidan never guesses one. Without `user.name` and `user.email` it keeps what it made, registers it, makes no commit, exits with 1 and prints the `git config` and `git commit` commands to run.
- It refuses, makes nothing and exits with a non-zero code when the place already has files (it points you to `gekidan project add <place> --name <name>` instead), when the name is already registered, when the name is not a project id (lowercase letters, digits and `-`), or when `GEKIDAN_INSIDE_RUN` is set (it is called from inside a fix loop or a Sakka run). `DAIHON_AGENT` alone does not stop it.
- The reply shows the place, the registered name, the first commit and what to do next (`gekidan ask <name> "<what you want>"`). With `--json` it has `ok`, `name`, `path`, `commit`, `registered` and `next`.
- When your first request adds a persona, `gekidan ask` returns the persona to approve with `daihon approve persona <id>` (in your own terminal), the scenario stays out of the fix queue, and `gekidan status` lists the approval under what waits for you.
- The approval record is committed for you ([#69](https://github.com/maromocooo/Gekidan/issues/69)): a project made with `gekidan new` has `approvals = true` under `[commit]` in its `.daihon.toml` (in the first commit), so `daihon approve persona` commits only the approval record `daihon/state/approvals.json` to the current branch (`dev`) right away, leaves no change to it in the working tree, and the persona shows as approved when the project is cloned somewhere else. When it does not commit (while the daemon is running a fix loop, without a Git identity, or when HEAD is not on a branch), the approval itself still succeeds and it prints the command to type to commit the record. In other projects, turn this on by adding `approvals = true` under `[commit]` in `.daihon.toml`.
- Spike results and prototype boxes are committed for you too ([#77](https://github.com/maromocooo/Gekidan/issues/77)): a project made with `gekidan new` also has `spikes = true` under `[commit]` in its `.daihon.toml` (in the first commit), so `kantoku spike run` commits only the spike result `daihon/state/spikes/<id>.json`, the finding it placed (no-go / conditional) and the files of the prototype box in `prototypes/` (`prototypes/<id>/`; files the box ignores are left out) to the current branch (`dev`) right after it records the result. Nothing outside `.kantoku/` and `.daihon/` is left uncommitted, so the daemon does not wait on uncommitted changes, and a clone has the result and the box. When it does not commit (while the daemon is running a fix loop, without a Git identity, or when HEAD is not on a branch), the result is still recorded and it prints the command to type to commit it. In an existing project, turn this on by adding one line, `spikes = true`, under `[commit]` in `.daihon.toml` (add the `[commit]` table too if it has none).
- Not only the first request: a later `gekidan ask` can also add to a persona. Then the rows that use that persona stay out of the fix queue until you approve it again with `daihon approve persona` followed by its id ([#70](https://github.com/maromocooo/Gekidan/issues/70)).

### Asking for work in plain words (`gekidan ask`)

`gekidan ask` takes what you want in plain words. Sakka writes the scenario line and its detail (requirements, steps and checks) in one run, and if nothing is left to ask, the new or changed scenarios go straight into the fix queue.

```bash
gekidan ask my-app "Let users rename a session later"        # pass the request as an argument
gekidan ask my-app --file request.md                         # or from a file
echo "Let users rename a session later" | gekidan ask my-app -   # or from standard input
gekidan ask my-app "Let users rename a session later" --json # one JSON object for agents and scripts
```

- It writes the request into a brief (a `## ` heading with "what to do" and your words under it), runs `sakka brief --json` once in the registered folder, and asks Sakka to write the detail as well, not only the line.
- A scenario goes into the fix queue right away (`kantoku fix --enqueue <scenario> --root <folder>`, reason `build`) only when Sakka wrote the script without errors, no question is left (`questions` is empty) and no persona waits for approval (`approvals` is empty). Only the scenarios on the `+ ` and `~ ` lines of the changes are queued. When there are questions, a persona to approve, or `kantoku` refuses (for example an unmet `after`), the scenario stays out and the reason is shown.
- The reply always lists the lines Sakka added or changed, one per line, so you can read them afterwards and take a scenario off the queue (`kantoku fix --dequeue <scenario>`). It also shows the questions with the command to answer them (`gekidan answer` with the session id), the personas to approve in your own terminal, what went into the queue and what did not (with the reason), and whether the daemon runs that project (if not, the command to let it: `kantoku auto-fix --enable --root <folder>`, or to run it by hand: `kantoku fix --root <folder>`).
- With `--json` it prints one object with `ok`, `project`, `session`, `changes`, `questions`, `approvals`, `enqueued`, `not_enqueued` (each with `scenario` and `reason`), `commit` and `daemon` (`auto_fix`). When Sakka could not write the script, `ok` is `false`, nothing is queued and the exit code is not 0.
- To read the changes before anything is queued, put `{"enqueue": "review"}` in `config.json` in the same folder as the list of projects (`GEKIDAN_HOME`, ...). With `review`, nothing is queued and the reply shows the `kantoku fix --enqueue` command to run once you have read it. Without `enqueue`, or with `now`, scenarios are queued right away (the default).
- To choose this for one project only, run `gekidan project set <name> --enqueue now|review|default`. `now` queues right away, `review` queues nothing, and `default` removes the project's setting so the machine-wide setting applies again. The value is kept as `enqueue` in that project's item of `projects.json` and survives adding or removing other projects; `gekidan project list --json` shows it (`null` when not set). Unknown names, other values and a missing `--enqueue` are refused with exit code 2 and nothing changes; with `GEKIDAN_INSIDE_RUN` set it is refused too.
- The project setting takes precedence over `config.json`: the order is the project's `enqueue`, then `enqueue` in `config.json`, then the default `now`. With `--json`, `gekidan ask`, `gekidan answer` and each project of `gekidan status` show the value in effect as `enqueue_mode` and where it comes from as `enqueue_source` (`project`, `config` or `default`).
- With `review` from the project setting, `gekidan ask`, `gekidan answer`, held requests and the enqueue waiter queue nothing, and `enqueue_wait` is `null`. Each row in `not_enqueued` has `scenario`, `reason` (it names the command to switch back, `gekidan project set <name> --enqueue now`) and `command` (`kantoku fix --enqueue <scenario> --root <folder>`); run that `command` to queue the row yourself. Rows the enqueue waiter already waits for stay waiting and are queued once the project is back to `now`. `gekidan status` adds one line for such a project with the command to switch back.
- While the daemon runs a fix loop on that project (`.kantoku/auto-fix-running.json` exists and its `pid` is alive), Sakka refuses to start writing (`sakka brief` exits with 75). `gekidan ask` does not fail then: it puts your request on hold in the `held/` folder next to the list of projects (`GEKIDAN_HOME/held/<project>/`), exits with 0 and replies that it was held, with the hold id, the scenario being run and when writing is expected to start (`ends_by`). With `--json` the reply has `held` (`id`, `scenario`, `ends_by`, `waiter_pid`) and an empty `enqueued`.
- A small waiter process starts when a request is held, so you do not have to wait. When `.kantoku/auto-fix-running.json` is gone or stale (its `pid` is not running), the waiter lets Sakka write the held requests in the order they came, queues them the same way as above and removes them. It looks every 10 seconds (change it with `GEKIDAN_HOLD_POLL`, for example `1s`). If Sakka refuses with 75 again, the request stays on hold; if writing fails for another reason, the reason is kept in the hold and the waiter does not try it again.
- `gekidan status` shows the held requests of each project (`progress.held` with `--json`: `id`, `at`, `summary` and `error`). If a held request has no waiter (for example after a restart) and no error, `gekidan status` and `gekidan ask` start the waiter again; `gekidan status` only starts it and changes neither the script nor the held requests itself.
- It refuses when `GEKIDAN_INSIDE_RUN` is set (any non-empty value) and calls neither `sakka` nor `kantoku`. Kantoku puts this inside-run mark on the developer of a fix loop, and Sakka puts it on every agent it starts, so an agent started inside a fix loop or a Sakka run cannot add work for itself. A caller with only the agent mark `DAIHON_AGENT` (an agent you call from outside, such as a secretary) is accepted the same way as a caller without any mark, and its request goes all the way to the fix queue. `daihon check`, `daihon approve` and the record buttons of the page still refuse `DAIHON_AGENT`, so such an agent cannot record approvals or manual checks.
- It does not read or write the script files itself; it only calls the commands of the three tools.

### Answering the questions (`gekidan answer`)

When `gekidan ask` comes back with questions, answer them with `gekidan answer`. Sakka writes the rest of the script with the earlier exchange in mind (`sakka answer`), and if nothing is left to ask, the scenarios of that session go into the fix queue under the same rules as `gekidan ask`.

```bash
gekidan answer my-app --id q1 --yes                          # answer one question: yes
gekidan answer my-app --id q1 --no                           # ... or no
gekidan answer my-app --id q1 --text "Up to 40 characters"   # ... or in your own words
gekidan answer my-app --id q1 --yes --by proxy               # someone answers on the owner's behalf
gekidan answer my-app answers.json                           # answer several questions at once
gekidan answer my-app --id q1 --yes --session <session> --json
```

To pass the answer on standard input, use `--text -` (`--text=-` is the same). A quoted here-document (`<<'EOF'`) keeps `$`, backquotes and quotes as they are, so you do not have to escape anything:

```bash
gekidan answer my-app --id q1 --text - <<'EOF'
Up to 40 characters. $HOME, `backquotes`, "double" and 'single' quotes stay as typed.
EOF
```

- Give exactly one of `--yes`, `--no` or `--text <words>`. `--by owner` (the default) means the answer is the owner's own; `--by proxy` marks it as given on the owner's behalf, and Sakka sees it that way.
- With `--text -` the answer is read from standard input. Only the trailing newline is removed; newlines in the middle, symbols, quotes and backquotes are passed to Sakka as they are, and the words never go through a shell. Everything else works as with `--text <words>` (`--by`, `--session`, `--json`, proxy answers with `DAIHON_AGENT`, the queue, and answers held while the daemon is running). An empty standard input (or only spaces and newlines), or `--text -` together with `--yes`, `--no` or `--text <words>`, is refused without starting Sakka's agent and without changing anything; the reason for an empty input names standard input.
- The answers file is the same JSON as for `sakka answer`: an `answers` array, each with `id` (the question id), `answer` (`yes`, `no` or `other`), `text` (required for `other`) and `by` (`owner` or `proxy`). It is passed to Sakka as it is.
- Without `--session`, it uses the session that still has a question with that id (`sakka sessions --json`). If two or more sessions match, it lists their ids and refuses; pick one with `--session <session>`.
- It runs `sakka answer --session <session> --json` once. When no question is left (`questions` is empty) and no persona waits for approval (`approvals` is empty), it queues the scenarios added or changed in that session, including those from earlier rounds (`kantoku fix --enqueue <scenario> --root <folder>`, reason `build`). With `{"enqueue": "review"}` in `config.json` nothing is queued. Because `sakka sessions` keeps only the latest round, the front door also keeps the lines of every round in `GEKIDAN_HOME/sessions/<project>/<session>.json`.
- The reply has the same shape as `gekidan ask` (text, or one JSON object with `--json`): the lines added or changed in this round (and in earlier rounds, as `prior_changes`), the questions still left with the command to answer them, and what went into the queue and what did not.
- An unknown question id, session or project, or a malformed answer (none or more than one of `--yes`, `--no`, `--text`, or `--by` other than `owner` and `proxy`) is refused with the reason and a non-zero exit code, without starting Sakka's agent and without changing anything. With `GEKIDAN_INSIDE_RUN` set it refuses before looking up the question and calls neither `sakka` nor `kantoku`.
- A caller with only the agent mark `DAIHON_AGENT` (an agent you call from outside, such as a secretary) is accepted. Its answers are always recorded as proxy answers with the value of the mark, whether `--by` is left out or is `--by proxy`, and Sakka gets them as proxy answers (`by` is `proxy` in the answers file). Such a caller cannot pass the owner's own answer: with `--by owner`, or with an answers file that has any answer with `by` set to `owner`, `gekidan answer` refuses with a reason that names `DAIHON_AGENT`, calls neither `sakka` nor `kantoku`, changes nothing and exits with a non-zero code. Without the mark nothing changes (`--by` defaults to `owner`, and the `by` of an answers file is passed as it is).
- Every answer is recorded in `GEKIDAN_HOME/answered/<project>.jsonl`: project, session, question id, question, answer (`yes`, `no` or the words), who answered (`owner` or `proxy`), the value of the mark (only when there was one) and the time. With `--json` the reply has `answered_by` (`by` and `agent`; `agent` is `null` without the mark).
- `gekidan status` lists, for each project, the questions answered by proxy in the last 7 days (change it with `"proxy_answer_days"` in `config.json`; a tentative default), so you can read them later and correct them. With `--json` each project has `proxy_answers`, one item per answer with `session`, `id`, `summary` (the question), `answer`, `agent` (the value of the mark, or `null`), `at` and `next`. `next` is the command to correct it, `gekidan ask <project> "<words>"`, which asks Sakka for the change. Answers given without the mark but with `--by proxy` are listed too (`agent` is `null`). Proxy answers do not go under what waits for you (`waiting`), and the owner's own answers are not listed.
- `gekidan status` also lists, for each project, the rows that can go into the fix queue now, apart from what waits for you. With `--json` each project has `enqueue_ready`, one item per scenario with `scenario`, `session` (the session that added or changed the row) and `next`, the command `kantoku fix --enqueue <scenario> --root <folder>`. The candidates are the scenarios on the `+ ` and `~ ` lines of the recent changes whose session has no question left and that are not in the fix queue yet; a candidate is listed only when `kantoku fix --enqueue <scenario> --check` answers `would_add` (so a persona that waits for approval, an unmet `after` or a finished scenario keeps it out). It shows up on the next `gekidan status` once it can be queued (for example after you approve the persona) and is gone once it is queued. `gekidan status` never queues it itself: you or your secretary run the `kantoku fix --enqueue` command shown in `next`.
- While the daemon runs a fix loop on that project (`sakka answer` exits with 75), the answer is held in `GEKIDAN_HOME/held/<project>/` like a held request, and the waiter lets Sakka write it once the loop is over, then queues the scenarios under the same rules. With `--json` the reply has `held` (`id`, `ends_by`, ...).

### Rows that wait until they can be queued (the enqueue waiter)

When `gekidan ask`, `gekidan answer` or the hold waiter could not queue a row for a reason that clears up later, the front door remembers the row and queues it by itself once it can, so nobody has to watch and type the command.

- The reasons that clear up later are a persona that waits for approval and a refusal from `kantoku fix --enqueue` (for example an `after` scenario that has not passed yet). The row (the scenario and the session id) is kept in `GEKIDAN_HOME/enqueue-wait/<project>/waiting/`, and one waiter process (`gekidan __enqueue-wait <project>`) starts if none runs for that project. A row left out because a question is still open does not wait, and while `config.json` has `{"enqueue": "review"}` no row of that round waits, even with a persona to approve.
- With `--json` the reply has `enqueue_wait`: `null` when no row waits, otherwise `scenarios` (the waiting scenarios), `waiter_pid` and `until` (when the waiting ends). The text reply says, for each waiting row, that the front door queues it once it can be queued.
- The waiter checks the waiting rows every minute (change it with `GEKIDAN_ENQUEUE_POLL`, for example `1s` or `2m`). It narrows them the same way as `enqueue_ready`: the session has no question left, the scenario is not in the fix queue yet, and `kantoku fix --enqueue <scenario> --check --json` answers `would_add`. Then it runs `kantoku fix --enqueue <scenario> --root <folder> --json` (reason `build`). With `already` it stops waiting for that row; with `refused` it keeps waiting.
- It reads `config.json` again on every check. While `enqueue` is `review` it queues nothing and keeps waiting; once it is `now` again (or `enqueue` is gone), it queues.
- A row waits at most 7 days (change it with `GEKIDAN_ENQUEUE_MAX_WAIT`, for example `2s`, `3h` or `7d`). After that it stops waiting without queuing; the row still shows up in `enqueue_ready` with the command to queue it once it can be queued. The waiter ends when no row is left, when the project is no longer registered, or when the folder of the list of projects is gone.
- Approval is still yours: run `daihon approve persona <id>` in your own terminal. The waiter only queues. It records neither approvals nor manual checks, does not call Sakka, does not read or write the script files and does not commit. Its own records (waiting rows, queued rows, rows it stopped waiting for) go only under `GEKIDAN_HOME/enqueue-wait/`.
- `gekidan status` shows, for each project, the waiting rows (`progress.enqueue_waiting` with `--json`, each with `scenario`, `session`, `since` and `until`), the waiter (`progress.enqueue_waiter`, its pid or `null`) and the rows the waiter queued in the last 7 days (`progress.auto_enqueued`, each with `scenario`, `session` and `at`). `enqueue_ready` is shown as before.
- If rows wait but no waiter runs (for example after a restart), `gekidan status` and `gekidan ask` start the waiter again. `gekidan status` only starts it; it queues nothing and changes no file of the project. With `GEKIDAN_INSIDE_RUN` set, `gekidan status` does not start it, and a waiter started with that mark ends without queuing anything.

### Taking a request back (`gekidan cancel`)

Changed your mind after `gekidan ask`? As long as no fix loop has started on it, you can take the request back by pointing at its session id or its hold id.

```bash
gekidan cancel my-app --session <session> [--json]   # the session id is `session` in the --json reply of gekidan ask / gekidan answer
gekidan cancel my-app --held <hold id> [--json]      # the hold id is `held.id` in the --json reply of gekidan ask
```

- Give exactly one of `--session` and `--held`.
- With `--session`, the front door goes through the rows that session added or changed (the rows in its own record of the session) one by one, and cancels each row that has not started: a row in the fix queue is taken off the queue (the same as `kantoku fix --dequeue`; `from` is `queue`), a row the enqueue waiter waits for is dropped from the waiting rows (`from` is `wait`), and a row whose session still has an open question and that is nowhere yet is cancelled as it is (`from` is `questions`). The cancelled session is marked in `GEKIDAN_HOME/cancelled/<project>/`: the waiter does not queue its rows, `gekidan status` does not offer them in `enqueue_ready`, and `gekidan answer` on that session refuses without calling Sakka and says it was cancelled.
- With `--held`, a held request that Sakka has not written yet is dropped, and the hold waiter never hands it to Sakka.
- A row that has started is not cancelled. A row the daemon is running now (the `scenario` or `runs` in `.kantoku/auto-fix-running.json` of that project) comes back in `not_cancelled` with the reason `running` and stays in the fix queue. A row that is neither in the queue nor waiting and has no open question (already run, or taken off) comes back with the reason `not_waiting`.
- The lines Sakka wrote stay in the script, and its commit stays too: `gekidan cancel` neither reads nor writes the script files and reverts no commit. It does not stop a fix loop that is running. To remove a line, ask for it with `gekidan ask`.
- With `--json` the output is one JSON object with `ok`, `project`, `session` (`null` with `--held`), `held` (with `--held`: `id` and `cancelled`; `null` with `--session`), `cancelled` (one item per cancelled row, with `scenario` and `from`: `queue`, `wait` or `questions`), `not_cancelled` (one item per row not cancelled, with `scenario` and `reason`: `running` or `not_waiting`) and `error` (`null` when there is none). The text output has one line per cancelled row and per row not cancelled, with the reason.
- Exit codes:
  - `0`: every row was cancelled (nothing was left in `not_cancelled`).
  - `3`: one or more rows could not be cancelled; the rows that could be cancelled were cancelled.
  - `2`: refused and nothing was cancelled: a project that is not registered, a session id not in the front door's record, a hold id that does not exist, or a wrong use of the options (both `--session` and `--held`, or neither). The reason names the project or the id, and with `--json` `ok` is `false`.
- `gekidan status` lists, for each project, the sessions cancelled in the last 7 days (`progress.cancelled` with `--json`, each with `session`, `scenarios` and `at`); the text output lists them too, one line per session with its rows.
- Called with `GEKIDAN_INSIDE_RUN` set (from inside a fix loop or a Sakka run), `gekidan cancel` refuses with a reason that names `GEKIDAN_INSIDE_RUN` and cancels nothing. A caller with only the agent mark `DAIHON_AGENT` is accepted, as with `gekidan ask`.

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
