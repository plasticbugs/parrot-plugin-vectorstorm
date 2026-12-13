#!/bin/sh
# sim/test.sh [NAME...] -- the simulator, checked headless: the kit's
# examples and the template's plugin, each built with sim/run.sh and run
# with --headless and a script of inputs, as test/run.sh runs them on the
# models alone. No window opens and nothing plays.
#
# For each: the log must say what test/run.sh's does; the picture must be a
# 256x192 screenshot; and where test/run.sh has run first (its pictures in
# $TMPDIR/parrotcart-test), the simulator's picture and log must be the
# same as its. Beyond that, what only the simulator does: the Sound
# example's scale, in tune in the WAV; the SD card as a folder, the save
# landing in it as a file; a file opened with --open.
#
#   sim/test.sh                 everything
#   sim/test.sh sound sd-card   just those
#
# The names: hello screen sound usb-gamepad usb-keyboard-mouse usb-midi-out
# sd-card open-file frames samples two-controllers psram lua vdp usb
# midi-timed font timers leave vendor. Pictures and logs: build-sim/test/.
set -e
# (on Windows, in Git Bash or MSYS2: C:/... paths throughout, and the shell
# told not to turn the card's "/NOTES/..." into a path on this computer)
kit=$(cd "$(dirname "$0")/.." && { pwd -W 2>/dev/null || pwd; })
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
out=$kit/build-sim/test
host=${TMPDIR:-/tmp}/parrotcart-test
mkdir -p "$out"
export SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy  # (the simulator insists, headless, anyway)
py=
for p in python3 python; do "$p" -c 'import sys' >/dev/null 2>&1 && { py=$p; break; }; done
[ -n "$py" ] || { echo "sim/test.sh: needs Python 3"; exit 2; }
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) windows=1 ;; *) windows=0 ;; esac
status=0
ONLY="$*"
wanted() { [ -z "$ONLY" ] && return 0; case " $ONLY " in *" $1 "*) return 0 ;; esac; return 1; }
fail() { echo "  FAIL: $*"; status=1; }
compared=0

# run NAME DIR [simulator options] -- the plugin in DIR, headless; o= its
# output, $out/NAME. A run clears that folder only if a run made it (it holds
# .sim-test, or run.txt from an older sim/test.sh), so a card folder with the
# test's name is left alone and the test fails.
run() {
    name=$1; dir=$2; shift 2
    o=$out/$name
    echo "$name"
    skip=
    if [ -e "$o" ] && [ ! -f "$o/.sim-test" ] && [ ! -f "$o/run.txt" ] && [ -n "$(ls -A "$o" 2>/dev/null)" ]; then
        fail "$o isn't a test's output, so it stays: give the test or that folder another name"
        skip=1; return 0
    fi
    rm -rf "$o"; mkdir -p "$o"; : > "$o/.sim-test"
    [ -d "$dir" ] || { echo "  (not here: $dir)"; skip=1; return 0; }
    code=0
    "$kit/sim/run.sh" "$dir" --headless --out "$o" "$@" >"$o/run.txt" 2>&1 || code=$?
    # (CLASH_OK=1: three colours in an 8-pixel run is the one failure allowed,
    # for a game of lines that cross, as test/run.sh's PC_CLASH_OK)
    if [ $code != 0 ] && [ -n "${CLASH_OK:-}" ] && [ $code = 1 ] && grep -q 'FAIL at.*three colours' "$o/run.txt" &&
       ! grep -q 'Sanitizer\|runtime error' "$o/run.txt" && ! grep 'FAIL at' "$o/run.txt" | grep -vq 'three colours'; then
        code=0; sed -i.bak 's/ -- FAILED$/ (colour clash only)/' "$o/run.txt"; rm -f "$o/run.txt.bak"
    fi
    if [ $code != 0 ]; then
        fail "the simulator stopped with an error:"; grep -v 'colour clash' "$o/run.txt" | sed 's/^/    /' | tail -15
    fi
    # (warnings fail the check, as in test/run.sh; not MSVC's, about code written for GCC)
    if grep -q 'compiler warnings' "$o/run.txt"; then
        if [ $windows = 1 ]; then grep 'compiler warnings' "$o/run.txt"; else fail "$(grep 'compiler warnings' "$o/run.txt")"; fi
    fi
    grep '^  [0-9]* ms' "$o/run.txt" || true
    [ -f "$o/screen.png" ] && { "$py" -I "$kit/tools/png256.py" check "$o/screen.png" >/dev/null || fail "screen.png isn't a 256x192 screenshot"; }
    same_as "$name"
}

# midi_log FILE LINE... -- what --midi-log wrote: these lines, no others
midi_log() {
    [ -z "$skip" ] || return 0
    f=$1; shift
    printf '%s\n' "$@" > "$f.want"
    cmp -s "$f" "$f.want" || { fail "$f isn't what the plugin should have sent:"; diff "$f.want" "$f" | head -8 | sed 's/^/    /'; }
}

# same_as NAME [picture] -- the last run's picture and log against test/run.sh's
# NAME, if it has run (the picture only: a card folder isn't macOS's image, so
# its sector reads, and the log's times, differ)
same_as() {
    [ -z "$skip" ] && [ -f "$host/$1/screen.png" ] || return 0
    compared=$((compared + 1))
    if "$py" -I "$kit/tools/png256.py" same "$o/screen.png" "$host/$1/screen.png" >"$o/same.txt" 2>&1; then
        echo "  test/host: the same picture"
    else fail "the picture isn't test/host's $1: $(cat "$o/same.txt")"; fi
    if [ "$2" != picture ] && [ -f "$host/$1/log.txt" ] && ! cmp -s "$o/log.txt" "$host/$1/log.txt"; then
        fail "the log isn't test/host's $1:"; diff "$host/$1/log.txt" "$o/log.txt" | head -8 | sed 's/^/    /'
    fi
}

# expect PATTERN... -- in the last run's log (grep -E); one that starts
# with ! must not be in it
expect() {
    [ -z "$skip" ] || return 0
    for want in "$@"; do
        case $want in
        !*) ! grep -Eq -- "${want#!}" "$o/log.txt" || fail "$o/log.txt has: ${want#!}" ;;
        *) grep -Eq -- "$want" "$o/log.txt" || fail "nothing in $o/log.txt matches: $want" ;;
        esac
    done
}

# save_check FILE MAGIC RUNS -- a save file a plugin wrote in a card folder:
# 512 bytes, starting with MAGIC, a run count at byte 8 (as test/run.sh's
# card_check reads it on a card image)
save_check() {
    got=$("$py" -I -c 'import struct,sys; d=open(sys.argv[1],"rb").read(); print(len(d), d[:len(sys.argv[2])].decode(), struct.unpack_from("<I", d, 8)[0])' "$1" "$2" 2>&1) || true
    if [ "$got" = "512 $2 $3" ]; then echo "  the folder: $(basename "$1") is 512 bytes, run $3"
    else fail "$1: $got (wanted run $3)"; fi
}

# a card, as a folder: test/run.sh's tree
tree() {
    rm -rf "$1"
    mkdir -p "$1/NOTES" "$1/PLUGINS"
    printf 'Hello from the card.\nThis is the first file.\n' > "$1/A first file.txt"
    i=1; : > "$1/NOTES/Long story.txt"
    while [ $i -le 60 ]; do echo "Line $i of a story long enough to scroll, and to wrap around the screen's 30 columns." >> "$1/NOTES/Long story.txt"; i=$((i + 1)); done
}

# ---- the plugin in src/ (tools/new-plugin.py rewrites this part) ----
# The game is src/main.lua, built in as test/run.sh builds it
# (test/vector-app.sh), with the same runs and names, so each picture and
# log must be test/host's. Its lines cross, so some 8-pixel runs have three
# colours: CLASH_OK allows that failure and no other.
export LUA_SEED=1
CLASH_OK=1
app=$out/vector-app
if wanted vector || wanted vector-card || wanted vector-nohome; then "$kit/test/vector-app.sh" "$app"; fi
play="2500:snap=title 3000:joy=fire 3100:joy= 3500:key=5 15000:key= 20000:snap=play"
over='note "Vector Storm [1-9][0-9]*, best [1-9][0-9]*"'
if wanted vector; then
    run vector "$app" --ms 70000 --script "$play"
    expect "$over" '!\.lua:[0-9]+:'
fi
if wanted vector-card; then
    # a card with /Vector Storm (a folder with a space in its name): the
    # first game's score is saved there, and the next start reads it
    tree "$out/card"
    mkdir -p "$out/card/Vector Storm"
    run vector-card-folder-1 "$app" --card "$out/card" --ms 70000 --script "$play"
    expect "$over"
    score=$(sed -n 's/.*note "Vector Storm \([0-9]*\),.*/\1/p' "$o/log.txt" | tail -1)
    run vector-card-folder-2 "$app" --card "$out/card" --ms 70000 --script "2500:snap=title 15000:snap=best 16000:joy=fire 16100:joy="
    expect "note \"Vector Storm 0, best $score\""
    saved=$("$py" -I -c 'import sys; d = open(sys.argv[1], "rb").read(); n = int.from_bytes(d[4:8], "little")
print(d[8:8 + n].decode().split("\n")[1].split()[0] if d[:4] == b"LSV1" and len(d) == 4008 else "")' "$out/card/Vector Storm/VECTOR.SAV" 2>/dev/null || true)
    if [ -n "$score" ] && [ "$saved" = "$score" ]; then echo "  the folder: Vector Storm/VECTOR.SAV keeps $saved"
    else fail "Vector Storm/VECTOR.SAV keeps \"$saved\", and the game scored \"$score\""; fi
fi
if wanted vector-nohome; then
    # a card without /Vector Storm: the game plays the same and saves nothing
    tree "$out/card-nohome"
    run vector-nohome-folder "$app" --card "$out/card-nohome" --ms 70000 --script "$play"
    expect "$over" '!\.lua:[0-9]+:'
    if [ -e "$out/card-nohome/Vector Storm" ]; then fail "a /Vector Storm on a card that had none"
    else echo "  the folder: no /Vector Storm, so no save"; fi
fi
CLASH_OK=
# ---- the examples ----
# (left out with examples/: tools/new-plugin.py --examples keeps them)

[ $compared = 0 ] && echo "(no test/host pictures to compare with: test/run.sh hasn't run here)"
[ $status = 0 ] && echo "all simulator checks passed (pictures: $out/*/screen.png)"
exit $status
