#!/bin/zsh
# Everything that checks MindBerries, in one go. What each part covers is in docs/testing.md.
#
#   tools/test.sh              all of it: the logic, the flows on both layouts, the touch tests
#   tools/test.sh core         the logic only (seconds)
#   tools/test.sh flows        every flow, on the phone held tall and on the open Duo
#   tools/test.sh flows tall   every flow, on one layout (tall or open)
#   tools/test.sh touch        the tests that touch by position and save pictures, on the tall phone
#   tools/test.sh one <name>   one flow by name on both layouts, like: tools/test.sh one testChildren
#
# The simulators are found by name. Others: TALL="iPhone 17" OPEN="iPhone Duo" tools/test.sh
# The whole of what was printed is kept in build/test-<part>.log; pictures go to /tmp/radar-flows and /tmp/radar-shots.

cd "$(dirname "$0")/.." || exit 1
tall=${TALL:-iPhone 17}
open=${OPEN:-iPhone Duo}
mkdir -p build
bad=0

ui() {   # ui <log name> <simulator name> <xcodebuild test filters...>
    local log=build/test-$1.log device=$2
    shift 2
    echo "— $log, on $device"
    xcodebuild -project FamilyRadar.xcodeproj -scheme FamilyRadar -destination "platform=iOS Simulator,name=$device" \
        -derivedDataPath build CODE_SIGNING_ALLOWED=NO test "$@" > $log 2>&1
    local ok=$?
    grep -E "error:|Test Case.*failed" $log | sort -u | cut -c1-400
    grep -E "Executed [0-9]+ tests" $log | tail -1
    [ $ok -ne 0 ] && bad=1
}

core() {
    echo "— the logic"
    (cd Packages/RadarCore && swift test 2>&1) > build/test-core.log
    local ok=$?
    grep -E "error|failed" build/test-core.log | grep -v "0 failures" | cut -c1-400
    grep -E "Executed [0-9]+ tests" build/test-core.log | tail -1
    [ $ok -ne 0 ] && bad=1
}

flows() {   # flows <tall|open> [one test]
    local device=$tall
    [ "$1" = open ] && device=$open
    rm -rf /tmp/radar-flows/$1
    if [ -n "$2" ]; then ui flows-$1 "$device" -only-testing:FamilyRadarUITests/FlowTests/$2
    else ui flows-$1 "$device" -only-testing:FamilyRadarUITests/FlowTests -skip-testing:FamilyRadarUITests/FlowTests/testTree; fi
}

touch_tests() {
    [ -f /tmp/radar-school/school-scan.pdf ] || swift tools/schoolpdf.swift /tmp/radar-school > /dev/null 2>&1
    [ -f /tmp/radar-school/school-scan.pdf ] || { echo "the example school calendar could not be made"; bad=1; }
    ui touch "$tall" -only-testing:FamilyRadarUITests/TouchTests
}

[ -d FamilyRadar.xcodeproj ] || xcodegen generate -q

case "$1" in
    core) core ;;
    flows) if [ -n "$2" ]; then flows $2; else flows tall; flows open; fi ;;
    touch) touch_tests ;;
    one) flows tall $2; flows open $2 ;;
    "") core; flows tall; flows open; touch_tests ;;
    *) echo "tools/test.sh [core | flows [tall|open] | touch | one <test name>]"; exit 2 ;;
esac

if [ $bad -eq 0 ]; then echo "all passed"; else echo "something failed: see the lines above and build/test-*.log"; fi
exit $bad
