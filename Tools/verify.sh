#!/bin/zsh
# One-line-per-check verification: lint, build, tests, strings. Usage: Tools/verify.sh [dir]
cd "${1:-$(dirname "$0")/..}" || exit 1
lint=$(swiftlint --quiet 2>&1 | grep -c "warning\|error")
build=$(perl -e 'alarm 300; exec @ARGV' swift build 2>&1 | grep -E "error:|warning:" | grep -vc "^$")
tests=$(perl -e 'alarm 500; exec @ARGV' swift test 2>&1 | grep -E "Test run with|✘" | tail -1)
strings=$(swift Tools/check-strings.swift 2>&1 | tail -1)
print "lint: $lint issues | build: $build issues | $tests | strings: $strings"
