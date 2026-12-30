#!/usr/bin/env bash
# Install the beads (bd) CLI and wire it into omp.
#
#   ./setup-beads.sh           # install bd if missing, skill + ~/.omp/agent/AGENTS.md
#   ./setup-beads.sh --check   # verify without changing anything
#
# The skill and AGENTS.md section are snapshots of the templates embedded in
# bd v1.5.0 (internal/templates/skills/beads and
# internal/templates/agents/testdata/managed-section-minimal-user.md).
set -euo pipefail

REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
CHECK=0
for arg in "$@"; do
	case "$arg" in
		--check) CHECK=1 ;;
		-h | --help)
			sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
			exit 0
			;;
		*) echo "setup-beads: unknown flag: $arg" >&2; exit 2 ;;
	esac
done

SKILL_SRC="$REPO_ROOT/beads/SKILL.md"
SKILL_META_SRC="$REPO_ROOT/beads/agents/openai.yaml"
AGENTS_SECTION="$REPO_ROOT/beads/AGENTS.md"
SKILL_DST="$HOME/.agents/skills/beads"
AGENTS_FILE="$HOME/.omp/agent/AGENTS.md"

# bd's installer uses ~/.local/bin when /usr/local/bin is not writable; a fresh
# login shell has it on PATH, a non-interactive one may not.
export PATH="$HOME/.local/bin:$PATH"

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

exit "$fail"
