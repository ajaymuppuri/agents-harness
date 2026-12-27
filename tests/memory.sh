#!/bin/sh
# Tests of plugins/harness/scripts/memory.sh, with a stand-in for funes. Needs git, jq and the network
# (setup fetches the converter).   sh tests/memory.sh
set -eu
script=$(cd "$(dirname "$0")/.." && pwd)/plugins/harness/scripts/memory.sh
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL: $1" >&2; exit 1; }

mkdir "$t/bin" "$t/in" "$t/out"
cat >"$t/bin/funes" <<'F'
#!/bin/sh
# Fails as often as $FUNES_FAILS says, then keeps what it was given.
n=$(cat "$FUNES_HOME/calls" 2>/dev/null || echo 0)
echo $((n + 1)) >"$FUNES_HOME/calls"
[ "$n" -ge "${FUNES_FAILS:-0}" ] || exit 1
cp "$2" "$FUNES_HOME/kept.$(basename "$2")"
F
chmod +x "$t/bin/funes"
export PATH="$t/bin:$PATH" HARNESS_MEMORY_HOME="$t/memory" HARNESS_MEMORY_RETRY=0 HARNESS_MEMORY_SETTLE=0

git init -q "$t/in"
git init -q "$t/out"
mkdir -p "$t/in/.harness" "$t/in/sub"
: >"$t/in/.harness/memory"
line='{"type":"assistant","uuid":"u1","timestamp":"2026-12-27T10:00:00Z","cwd":"/x","message":{"role":"assistant","content":[{"type":"text","text":"rows need an order_by"}]}}'
for s in main agent-1 other busy; do echo "$line" >"$t/$s.jsonl"; done
run() { printf '%s' "$1" | sh "$script" hook || fail "the hook failed"; }
wait_for() { for _ in $(seq 50); do [ -e "$1" ] && return 0; sleep 0.1; done; fail "$2"; }

# Before setup, the hook does nothing and doesn't fail.
run "{\"cwd\":\"$t/in\",\"transcript_path\":\"$t/main.jsonl\"}"
[ ! -e "$t/memory" ] || fail "the hook wrote before setup"

sh "$script" setup >/dev/null

# A repo that didn't opt in, and a folder that is no repo.
run "{\"cwd\":\"$t/out\",\"transcript_path\":\"$t/other.jsonl\"}"
run "{\"cwd\":\"$t\",\"transcript_path\":\"$t/other.jsonl\"}"
run "{\"transcript_path\":\"$t/other.jsonl\"}"
sleep 1
[ ! -e "$t/memory/kept.other.funes.jsonl" ] || fail "saved a session of a repo that didn't opt in"

# One that did, from a subfolder.
run "{\"cwd\":\"$t/in/sub\",\"transcript_path\":\"$t/main.jsonl\"}"
wait_for "$t/memory/kept.main.funes.jsonl" "the session wasn't saved"
grep -q "rows need an order_by" "$t/memory/kept.main.funes.jsonl" || fail "the text is missing"

# A sub-agent's stop saves the sub-agent's own transcript.
run "{\"cwd\":\"$t/in\",\"transcript_path\":\"$t/other.jsonl\",\"agent_transcript_path\":\"$t/agent-1.jsonl\"}"
wait_for "$t/memory/kept.agent-1.funes.jsonl" "the sub-agent wasn't saved"
[ ! -e "$t/memory/kept.other.funes.jsonl" ] || fail "saved the session instead of the sub-agent"

# Another writer holds the memory for a while.
rm "$t/memory/calls"
FUNES_FAILS=3 sh "$script" save "$t/busy.jsonl" || fail "didn't retry"
rm "$t/memory/calls"
if FUNES_FAILS=99 sh "$script" save "$t/busy.jsonl"; then fail "a save that never worked passed"; fi
grep -q "FAILED to save busy" "$t/memory/save.log" || fail "the failure isn't logged"
echo "memory: ok"
