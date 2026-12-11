#!/usr/bin/env bash
# Build this copy of the project and run its self-test, one at a time on the
# whole machine: a lock folder in the MAIN project (shared by every
# workspace under work/) is held for the build and the test.
#
#   tools/test.sh [test-name-prefix]        e.g. tools/test.sh "world:"
#
# Environment: BC_THREADS render threads (default 2, never more than 2),
#   BC_GEN_THREADS chunk generation threads (default 1),
#   TEST_TIMEOUT seconds (default 600). Full output: build/selftest.txt.
# Exit code: 0 all passed, 100 build failed, 124 timeout, else failed checks.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAIN="${HERE%%/work/*}"                   # workspaces live in <main>/work/<name>
LOCKS="$MAIN/.locks"
LOCK="$LOCKS/test.lock"
mkdir -p "$LOCKS"

waited=0
until mkdir "$LOCK" 2>/dev/null; do
    if [ -f "$LOCK/info" ]; then
        # the owner may release it between the two lines: then try again
        stamp="$(stat -c %Y "$LOCK/info" 2>/dev/null)" || continue
        age=$(( $(date +%s) - stamp ))
        if [ "$age" -gt 1800 ]; then
            echo "test.sh: removing a stale lock ($age s old): $(cat "$LOCK/info")"
            rm -rf "$LOCK"
            continue
        fi
    fi
    if [ "$waited" -eq 0 ]; then
        echo "test.sh: waiting for the lock held by: $(cat "$LOCK/info" 2>/dev/null)"
    fi
    sleep 3
    waited=$((waited + 3))
done
echo "$(basename "$HERE") pid $$ since $(date '+%H:%M:%S')" > "$LOCK/info"
trap 'rm -rf "$LOCK"' EXIT INT TERM

cd "$HERE" || exit 100
if ! powershell -NoProfile -ExecutionPolicy Bypass -File build.ps1; then
    echo "test.sh: BUILD FAILED"
    exit 100
fi

threads="${BC_THREADS:-2}"
[ "$threads" -gt 2 ] 2>/dev/null && threads=2
export BC_THREADS="$threads" BC_GEN_THREADS="${BC_GEN_THREADS:-1}"
# tools/test.sh --build            only build
# tools/test.sh --shot FILE ...    build, then render one frame
# tools/test.sh --perf [w h dist packets]  build, then time the parts of a frame
#                                  (BC_PERF_THREADS caps the render threads)
case "${1:-}" in
    --build) exit 0 ;;
    --shot) timeout "${TEST_TIMEOUT:-600}" ./blockcraft.exe "$@"; exit $? ;;
    # one short timing run (test/perf.asm) with the threads the game uses
    --perf) unset BC_THREADS; [ -n "${BC_PERF_THREADS:-}" ] && export BC_THREADS="$BC_PERF_THREADS"
            timeout 30 ./blockcraft.exe "$@" > build/perf.txt 2>&1; rc=$?
            cat build/perf.txt; exit "$rc" ;;
esac
timeout "${TEST_TIMEOUT:-600}" ./blockcraft.exe --selftest ${1:+"$1"} > build/selftest.txt 2>&1
rc=$?
grep -v '^PASS' build/selftest.txt
if [ "$rc" -eq 124 ]; then
    echo "test.sh: TIMEOUT after ${TEST_TIMEOUT:-600} s"
fi
exit "$rc"
