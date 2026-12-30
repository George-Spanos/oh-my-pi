#!/usr/bin/env bash
# One-command personal setup for this fork: omp build deps, latest release
# build, omp config, beads + omp-software-factory.
#
#   ./personal-setup.sh              # latest release tag
#   ./personal-setup.sh v18.4.8      # pin a tag (passed to build-release.sh)
#   ./personal-setup.sh --skip-deps  # skip apt/bun/rustup (already installed)
#   ./personal-setup.sh --skip-build # skip install-deps + build-release (beads/config only)
#
# Run from the personal-setup branch. build-release.sh checks out the release
# tag and removes this branch's helper files; the script checks personal-setup
# back out before seeding config and running setup-beads.sh.
set -euo pipefail

REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
SKIP_DEPS=0
SKIP_BUILD=0
TAG=""
for arg in "$@"; do
	case "$arg" in
		--skip-deps) SKIP_DEPS=1 ;;
		--skip-build) SKIP_BUILD=1 ;;
		-h | --help)
			sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
			exit 0
			;;
		-*) echo "personal-setup: unknown flag: $arg" >&2; exit 2 ;;
		*) TAG=$arg ;;
	esac
done

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:${BUN_INSTALL:-$HOME/.bun}/bin:$PATH"

if ! git -C "$REPO_ROOT" rev-parse --verify --quiet refs/heads/personal-setup >/dev/null; then
	echo "personal-setup: local branch 'personal-setup' not found; run: git checkout personal-setup" >&2
	exit 1
fi

if [ "$SKIP_BUILD" -eq 0 ]; then
	if [ "$SKIP_DEPS" -eq 0 ]; then
		echo "==> omp dependencies"
		"$REPO_ROOT/install-deps.sh"
	fi

	echo "==> building omp release (${TAG:-latest tag})"
	if [ -n "$TAG" ]; then
		"$REPO_ROOT/build-release.sh" "$TAG"
	else
		"$REPO_ROOT/build-release.sh"
	fi

	echo "==> restoring personal-setup branch"
	git -C "$REPO_ROOT" checkout personal-setup
fi

echo "==> omp config"
mkdir -p "$HOME/.omp/agent"
if [ -e "$HOME/.omp/agent/config.yml" ]; then
	echo "    keeping existing $HOME/.omp/agent/config.yml"
else
	cp "$REPO_ROOT/omp-config.yml" "$HOME/.omp/agent/config.yml"
	echo "    seeded $HOME/.omp/agent/config.yml from omp-config.yml"
fi

echo "==> beads + omp-software-factory"
"$REPO_ROOT/setup-beads.sh"
"$REPO_ROOT/setup-beads.sh" --check

case ":$PATH:" in
	*":$HOME/.local/bin:"*) ;;
	*) echo "note: $HOME/.local/bin is not on PATH; add it so omp and bd resolve" >&2 ;;
esac

echo "==> done: $(omp --version 2>/dev/null | head -n 1 || echo 'omp not found')"
