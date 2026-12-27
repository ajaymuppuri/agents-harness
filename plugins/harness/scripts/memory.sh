#!/bin/sh
# The agents' memory: saves Claude Code sessions to a local funes memory, only for repos that opt in
# by committing `.harness/memory`. Nothing is published.
#
#   memory.sh setup              once per computer: fetch the transcript converter, check the tools
#   memory.sh hook               Stop and SubagentStop: save the turn in the background
#   memory.sh save <transcript>  save one transcript now
#
# Reading needs no script: see "The agents' memory" in the README.
set -u

# Apart from ~/.funes, so a funes used for everything else never mixes with it.
MEMORY=${HARNESS_MEMORY_HOME:-$HOME/.harness-memory}
CONVERTER_REPO=https://github.com/huggingface/funes-integrations
CONVERTER_COMMIT=30837b3
CONVERTER=$MEMORY/funes-integrations/claude/claude-plugin/funes
LOG=$MEMORY/save.log

export FUNES_HOME="$MEMORY" DO_NOT_TRACK=1
# A hook can run with a minimal PATH, such as when an editor starts Claude Code.
PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

log() { printf '%s %s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)" "$*" >>"$LOG"; }

setup() {
    for tool in funes jq git; do
        command -v "$tool" >/dev/null || { echo "memory: $tool is not installed" >&2; exit 1; }
    done
    mkdir -p "$MEMORY"
    chmod 700 "$MEMORY" # sessions are kept word for word
    if [ ! -d "$MEMORY/funes-integrations" ]; then
        new=$MEMORY/funes-integrations.new
        [ ! -e "$new" ] || { echo "memory: $new is left from a failed setup, remove it" >&2; exit 1; }
        git clone --quiet "$CONVERTER_REPO" "$new" &&
            git -C "$new" checkout --quiet "$CONVERTER_COMMIT" &&
            mv "$new" "$MEMORY/funes-integrations" || exit 1
    fi
    sh "$CONVERTER/test/run.sh" || exit 1
    echo "memory: ready in $MEMORY"
}

# Whether the folder $1 is in a checkout that opted in.
opted_in() {
    root=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) && [ -f "$root/.harness/memory" ]
}

save() {
    [ -r "$1" ] || { log "skip: no transcript $1"; return 0; }
    # Claude Code can still be writing the last message when the hook runs.
    sleep "${HARNESS_MEMORY_SETTLE:-3}"
    work=$(mktemp -d) || return 1
    name=$(basename "$1" .jsonl)
    turns=$work/$name.funes.jsonl
    if ! sh "$CONVERTER/convert" "$1" "$turns" 2>>"$LOG"; then
        log "FAILED to convert $1"
        rm -rf "$work"
        return 1
    fi
    # funes lets one writer in at a time, and agents finish together. Saving twice adds nothing.
    status=1
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if funes index "$turns" --yes >>"$LOG" 2>&1 </dev/null; then
            status=0
            break
        fi
        sleep "${HARNESS_MEMORY_RETRY:-5}"
    done
    [ "$status" = 0 ] && log "saved $name" || log "FAILED to save $name"
    rm -rf "$work"
    return "$status"
}

# Never blocks or fails a turn: anything missing means nothing is saved.
hook() {
    [ -x "$CONVERTER/convert" ] && command -v funes >/dev/null && command -v jq >/dev/null || return 0
    payload=$(cat)
    field() { printf '%s' "$payload" | jq -r "$1 // empty" 2>/dev/null; }
    opted_in "$(field .cwd)" || return 0
    transcript=$(field .agent_transcript_path)
    [ -n "$transcript" ] || transcript=$(field .transcript_path)
    [ -n "$transcript" ] || return 0
    nohup sh "$0" save "$transcript" >/dev/null 2>&1 </dev/null &
}

case "${1:-}" in
setup) setup ;;
hook) hook; exit 0 ;;
save) [ $# = 2 ] || { echo "usage: memory.sh save <transcript>" >&2; exit 2; }; save "$2" ;;
*) echo "usage: memory.sh setup | hook | save <transcript>" >&2; exit 2 ;;
esac
