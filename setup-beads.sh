#!/usr/bin/env bash
# Install the beads (bd) CLI, wire it into omp, and install the
# omp-software-factory plugin.
#
#   ./setup-beads.sh           # install bd/omp integration + plugin, seed plugin config
#   ./setup-beads.sh --check   # verify install + bd smoke test in a temp workspace
#
# The skill and AGENTS.md section are snapshots of the templates embedded in
# bd v1.5.0 (internal/templates/skills/beads and
# internal/templates/agents/testdata/managed-section-minimal-user.md); the
# plugin config seeds omp-software-factory 0.8.1 with tracker bd, level strict.
# The plugin comes from George-Spanos/omp-software-factory (workspace discovery fix).
set -euo pipefail

REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
CHECK=0
for arg in "$@"; do
	case "$arg" in
		--check) CHECK=1 ;;
		-h | --help)
			sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
			exit 0
			;;
		*) echo "setup-beads: unknown flag: $arg" >&2; exit 2 ;;
	esac
done

SKILL_SRC="$REPO_ROOT/beads/SKILL.md"
SKILL_META_SRC="$REPO_ROOT/beads/agents/openai.yaml"
AGENTS_SECTION="$REPO_ROOT/beads/AGENTS.md"
SF_CONFIG_SRC="$REPO_ROOT/beads/software-factory.json"
SKILL_DST="$HOME/.agents/skills/beads"
AGENTS_FILE="$HOME/.omp/agent/AGENTS.md"
SF_CONFIG="$HOME/.omp/agent/software-factory.json"
MARKETPLACE_NAME="omp-software-factory"
MARKETPLACE_REPO="George-Spanos/omp-software-factory"
PLUGIN_ID="omp-software-factory@omp-software-factory"

# bd's installer uses ~/.local/bin when /usr/local/bin is not writable; a fresh
# login shell has it on PATH, a non-interactive one may not. omp lives there too.
export PATH="$HOME/.local/bin:$PATH"

if ! command -v omp >/dev/null 2>&1; then
	echo "setup-beads: omp not on PATH (run ./build-release.sh, then git checkout personal-setup)" >&2
	exit 1
fi

plugin_installed() {
	omp plugin list --json 2>/dev/null | grep -Fq "\"id\": \"$PLUGIN_ID\""
}

plugin_dir() {
	omp plugin list --json 2>/dev/null |
		sed -n 's/^[[:space:]]*"installPath": "\([^"]*\)".*/\1/p' | head -n 1
}

plugin_has_fix() {
	local dir
	dir=$(plugin_dir)
	[ -n "$dir" ] && grep -Fq "isBeadsWorkspace" "$dir/src/bd.ts" 2>/dev/null
}

if [ "$CHECK" -eq 0 ]; then
	if ! command -v bd >/dev/null 2>&1; then
		echo "==> installing bd (beads CLI)"
		curl -fsSL https://raw.githubusercontent.com/gastownhall/beads/main/scripts/install.sh | bash
	fi
	command -v bd >/dev/null 2>&1 || { echo "setup-beads: bd still not on PATH (expected in ~/.local/bin)" >&2; exit 1; }
	# Personal preference: no anonymous usage metrics (bd metrics on re-enables).
	bd metrics off >/dev/null

	echo "==> installing beads skill -> $SKILL_DST"
	install -d "$SKILL_DST/agents"
	install -m 0644 "$SKILL_SRC" "$SKILL_DST/SKILL.md"
	install -m 0644 "$SKILL_META_SRC" "$SKILL_DST/agents/openai.yaml"

	echo "==> updating $AGENTS_FILE"
	install -d "$(dirname -- "$AGENTS_FILE")"
	if [ ! -e "$AGENTS_FILE" ]; then
		install -m 0644 "$AGENTS_SECTION" "$AGENTS_FILE"
	elif grep -q '<!-- BEGIN BEADS INTEGRATION' "$AGENTS_FILE"; then
		SECTION="$AGENTS_SECTION" perl -0pi -e '
			BEGIN {
				local $/;
				open my $f, "<", $ENV{SECTION} or die "open $ENV{SECTION}: $!\n";
				$s = <$f>;
				close $f;
				$s =~ s/\n\z//;
			}
			s/<!-- BEGIN BEADS INTEGRATION.*?<!-- END BEADS INTEGRATION -->/$s/s;
		' "$AGENTS_FILE"
	else
		# one blank line between existing content and the managed section
		if [ -s "$AGENTS_FILE" ]; then
			[ "$(tail -c 1 "$AGENTS_FILE" | wc -l)" -eq 1 ] || printf '\n' >>"$AGENTS_FILE"
			printf '\n' >>"$AGENTS_FILE"
		fi
		cat "$AGENTS_SECTION" >>"$AGENTS_FILE"
	fi

	echo "==> installing $PLUGIN_ID from $MARKETPLACE_REPO"
	if ! omp plugin marketplace list 2>/dev/null | grep -Fq "$MARKETPLACE_REPO"; then
		if omp plugin marketplace list 2>/dev/null | grep -Fq "$MARKETPLACE_NAME"; then
			omp plugin marketplace remove "$MARKETPLACE_NAME"
		fi
		omp plugin marketplace add "$MARKETPLACE_REPO"
	fi
	if ! plugin_installed; then
		omp plugin install "$PLUGIN_ID"
	elif ! plugin_has_fix; then
		omp plugin upgrade "$PLUGIN_ID"
	fi
	if [ ! -e "$SF_CONFIG" ]; then
		echo "==> seeding $SF_CONFIG (tracker bd, level strict)"
		install -m 0644 "$SF_CONFIG_SRC" "$SF_CONFIG"
	fi
fi

fail=0
if command -v bd >/dev/null 2>&1; then
	echo "✓ bd: $(bd version 2>&1 | head -n 1)"
else
	echo "✗ bd not found on PATH" >&2
	fail=1
fi

if cmp -s "$SKILL_SRC" "$SKILL_DST/SKILL.md" && cmp -s "$SKILL_META_SRC" "$SKILL_DST/agents/openai.yaml"; then
	echo "✓ skill: $SKILL_DST/SKILL.md"
else
	echo "✗ skill missing or stale: $SKILL_DST (run ./setup-beads.sh)" >&2
	fail=1
fi

if [ -f "$AGENTS_FILE" ]; then
	actual=$(mktemp)
	awk '/<!-- BEGIN BEADS INTEGRATION/ { on = 1 } on { print } /<!-- END BEADS INTEGRATION -->/ { on = 0 }' "$AGENTS_FILE" >"$actual"
	if cmp -s "$actual" "$AGENTS_SECTION"; then
		echo "✓ AGENTS section: $AGENTS_FILE"
	else
		echo "✗ AGENTS section missing or stale in $AGENTS_FILE (run ./setup-beads.sh)" >&2
		fail=1
	fi
	rm -f "$actual"
else
	echo "✗ $AGENTS_FILE missing (run ./setup-beads.sh)" >&2
	fail=1
fi

if plugin_installed && plugin_has_fix; then
	echo "✓ plugin: $PLUGIN_ID (workspace discovery fix)"
elif plugin_installed; then
	echo "✗ plugin stale: $PLUGIN_ID missing workspace discovery fix (run ./setup-beads.sh)" >&2
	fail=1
else
	echo "✗ plugin not installed: $PLUGIN_ID (run ./setup-beads.sh)" >&2
	fail=1
fi

if [ -f "$SF_CONFIG" ] && grep -Eq '"tracker"[[:space:]]*:[[:space:]]*"bd"' "$SF_CONFIG"; then
	echo "✓ factory config: $SF_CONFIG (tracker bd)"
else
	echo "✗ $SF_CONFIG missing or tracker is not bd (run ./setup-beads.sh)" >&2
	fail=1
fi

smoke_dir=$(mktemp -d)
trap 'rm -rf "$smoke_dir"' EXIT
if command -v git >/dev/null 2>&1 && command -v bd >/dev/null 2>&1 && (
	cd "$smoke_dir"
	git init -q
	git config user.email "setup-beads@example.invalid"
	git config user.name "setup-beads"
	bd init --non-interactive >/dev/null 2>&1
	id=$(bd create "smoke test bead" --type task --priority 2 --json 2>/dev/null |
		sed -n 's/^[[:space:]]*"id": "\([^"]*\)".*/\1/p' | head -n 1)
	[ -n "$id" ]
	bd ready --json 2>/dev/null | grep -Fq "\"$id\""
	bd close "$id" --reason "smoke test" >/dev/null 2>&1
); then
	echo "✓ smoke: bd init/create/ready/close"
else
	echo "✗ beads smoke test failed" >&2
	fail=1
fi

exit "$fail"
