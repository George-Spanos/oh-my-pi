# Personal build setup

Local-only branch (`personal-setup`) on top of `main`. Carries my omp build
helpers, agent config and beads integration so a fresh machine is a few
commands from a working setup.

## New machine

```bash
git clone git@github.com:George-Spanos/oh-my-pi.git
cd oh-my-pi
git checkout personal-setup

./install-deps.sh                                    # Debian/Ubuntu: apt + bun + rustup + pinned toolchain
mkdir -p ~/.omp/agent && cp omp-config.yml ~/.omp/agent/config.yml
./setup-beads.sh                                     # bd CLI + beads skill + user-level AGENTS.md for omp
./build-release.sh                                   # latest release tag -> ~/.local/bin/omp
```

Run `./build-release.sh` last: it checks out a release tag, after which this
branch's helper files are absent from the working tree until
`git checkout personal-setup` (see below).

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
  to `~/.omp/agent/AGENTS.md`, and turns `bd metrics` off. The skill and AGENTS
  section are snapshots of the templates embedded in bd v1.5.0;
  `./setup-beads.sh --check` verifies all of it.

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

## After a build: the helper files "disappear"

`build-release.sh` checks out the release tag (detached HEAD), and tag trees
are upstream history — they never contain this branch's commits, so
`build-release.sh`, `install-deps.sh`, `omp-config.yml`, `setup-beads.sh`,
`beads/` and `SETUP.md` vanish from the working directory after a build.
Nothing is lost; get back with:

```bash
git checkout personal-setup
```

Rebasing does not prevent this (a rebase can't inject commits into upstream
tags), so don't bother.
