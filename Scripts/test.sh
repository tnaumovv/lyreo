#!/bin/bash
set -euo pipefail

source "$(dirname "$0")/toolchain.sh"
prepare_yams
xcrun swiftc "${swift_flags[@]}" -parse-as-library \
    "$project"/Sources/OvertoneCore/*.swift "$project"/Tests/OvertoneCoreTests/*.swift \
    -o "$build/OvertoneCoreChecks"
"$build/OvertoneCoreChecks"
