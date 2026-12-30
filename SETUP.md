# Personal build setup

Local-only branch (`personal-setup`) on top of `main`. Carries my omp build
helpers, agent config and beads integration so a fresh machine is a few
commands from a working setup.

## New machine

```bash
git clone git@github.com:George-Spanos/oh-my-pi.git
cd oh-my-pi
git checkout personal-setup

./personal-setup.sh
```

`personal-setup.sh` is the single entry point. It runs `install-deps.sh`,
builds and links the latest upstream release tag via `build-release.sh`,
checks `personal-setup` back out (the tag build removes this branch's helper
files), seeds `~/.omp/agent/config.yml` from `omp-config.yml` when missing,
then runs `setup-beads.sh` and `setup-beads.sh --check` (installs `bd`, the
skill, `~/.omp/agent/AGENTS.md` section, the plugin and factory config, then
runs a `bd` smoke test in a temp workspace). Pass a tag to pin it
(`./personal-setup.sh v18.4.8`), `--skip-deps` once deps are installed, or
`--skip-build` for beads/config only.

## Requirements

- `bun`, `cargo`, `cmake`, `ninja` on `PATH` (installed by `install-deps.sh`)
- `~/.local/bin` and `~/.cargo/bin` on `PATH` (`~/.local/bin` is where
  `build-release.sh` symlinks `omp`)
- `BRAVE_API_KEY` exported from the shell that launches `omp` (mine lives in
  `~/.bashrc`). `omp-config.yml` pins Brave as the *only* web provider
  (`retry.fallbackChains.web: []` disables the built-in priority chain), so a
  missing key makes `web_search` fail outright instead of falling back to
  another engine. A non-interactive shell that skips `~/.bashrc` will not have
  the key.
- `bd` (Beads CLI) on `PATH` and its omp integration (`setup-beads.sh`). It
  installs the release binary to `~/.local/bin` when missing, copies the Beads
  agent skill to `~/.agents/skills/beads/`, adds the user-level Beads section
  to `~/.omp/agent/AGENTS.md`, turns `bd metrics` off, installs the
  `omp-software-factory@omp-software-factory` plugin (`mort-sh/omp-software-factory`),
  and seeds `~/.omp/agent/software-factory.json` with `tracker: bd` and
  `level: strict` when that file is missing. The skill, AGENTS section and
  plugin config snapshot the bd v1.5.0 templates and omp-software-factory
  0.8.1 settings; `./setup-beads.sh --check` verifies all of it and runs
  `bd init/create/ready/close` in a temp workspace.

`build-release.sh --help` lists the flags; pass a tag to pin a version, e.g.
`./build-release.sh v18.4.8`.

## Beads in a project

Beads is opt-in per repository: run `bd init` once in the project (or
`bd init --stealth` to keep `.beads/` out of git). `bd init` writes its managed
section into the project `AGENTS.md` and `.agents/skills/beads/`, both of which
omp loads automatically. The user-level section in `~/.omp/agent/AGENTS.md`
applies only in repositories that have a `.beads/` directory; the global skill
also points the agent at `bd prime` first. Day to day: `bd ready`,
`bd create`, `bd update <id> --claim`, `bd close <id>`.

The `omp-software-factory` plugin layers the omp workflow on top: its protocol
and live ready queue are injected into omp sessions in beads repositories, the
status line/widget show claims and ready beads, and it drives `bd` because
`~/.omp/agent/software-factory.json` sets `tracker: bd`. It is seeded at
`level: strict` (blocks file edits until the session holds a claimed bead);
`alt+shift+s` or `/factory config level <off|nudge|strict> [--global]` changes
it (`nudge` only reminds on unclaimed edits, `off` disables it). `/factory
status` shows tracker health. Auto-sync commits `.beads/` changes but never
pushes.

## After a build: the helper files "disappear"

`build-release.sh` checks out the release tag (detached HEAD), and tag trees
are upstream history — they never contain this branch's commits, so
`build-release.sh`, `install-deps.sh`, `omp-config.yml`, `personal-setup.sh`,
`setup-beads.sh`, `beads/` and `SETUP.md` vanish from the working directory
after a build (`personal-setup.sh` restores the branch itself). Installed
pieces under `$HOME` (`bd`, the skill, `~/.omp/agent/AGENTS.md`, the plugin and
`software-factory.json`) are unaffected. Nothing is lost; get back with:

```bash
git checkout personal-setup
```

Rebasing does not prevent this (a rebase can't inject commits into upstream
tags), so don't bother.
