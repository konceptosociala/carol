#!/bin/sh
# Runs test scripts headless. Needs a debug build (./run.sh or
# `meson setup build --buildtype=debug`).
#
#   tests/run.sh smoke load        # load.lua checks the save made by smoke.lua
#   BUILD=build-test tests/run.sh smoke
#
# Screenshots, logs and the test save go to $BUILD/test-out.
set -e
cd "$(dirname "$0")/.."
BUILD="${BUILD:-build}"
OUT="$BUILD/test-out"
mkdir -p "$OUT/data"
rm -rf "$OUT/override"
cp -r tests/fixtures "$OUT/override"

status=0
for name in "$@"; do
    load=0
    [ "$name" = "load" ] && load=1
    SDL_VIDEO_DRIVER=dummy XDG_DATA_HOME="$PWD/$OUT/data" CAROL_DATA_DIR="$PWD/$OUT/override" \
        CAROL_TEST="tests/$name.lua" CAROL_TEST_LOAD=$load CAROL_TEST_OUT="$OUT/" \
        timeout 120 "./$BUILD/carol" > "$OUT/$name.log" 2>&1 || true
    if grep -q 'TEST PASSED' "$OUT/$name.log"; then
        echo "PASS  $name"
    else
        echo "FAIL  $name (see $OUT/$name.log)"
        grep -E 'TEST FAILED|ERROR' "$OUT/$name.log" || true
        status=1
    fi
done
exit $status
