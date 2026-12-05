#!/bin/bash

# Sourced by the build/test commands. Use the SDK directly so the app can also
# be compiled on a Mac with just the Command Line Tools installed.
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build="$project/.build"
architecture="$(uname -m)"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
swift_flags=(-sdk "$sdk" -target "$architecture-apple-macosx14.2" -swift-version 5)
mkdir -p "$build"

# Some local CLT installations register SwiftBridging twice. Hide the duplicate
# for this build only, without touching the installed toolchain.
include_dir="$(dirname "$(xcrun --find swiftc)")/../include/swift"
if [[ -f "$include_dir/module.modulemap" && -f "$include_dir/bridging.modulemap" ]] &&
    /usr/bin/grep -q 'module SwiftBridging' "$include_dir/module.modulemap" &&
    /usr/bin/grep -q 'module SwiftBridging' "$include_dir/bridging.modulemap"; then
    mkdir -p "$build/toolchain"
    : > "$build/toolchain/empty.modulemap"
    python3 - "$include_dir/bridging.modulemap" "$build/toolchain" <<'PY'
import json
import sys
from pathlib import Path
scratch = Path(sys.argv[2])
overlay = {
    'version': 0,
    'roots': [{
        'type': 'file',
        'name': str(Path(sys.argv[1]).resolve()),
        'external-contents': str(scratch / 'empty.modulemap'),
        'use-external-name': False,
    }],
}
(scratch / 'clang-overlay.json').write_text(json.dumps(overlay))
PY
    swift_flags+=(-vfsoverlay "$build/toolchain/clang-overlay.json"
                  -Xcc -ivfsoverlay -Xcc "$build/toolchain/clang-overlay.json")
fi

yams_version="6.2.0"
yams_sha="52718c5e657789a4015e17620e059d7762f36261c3befbfc13a4977b7a1b9d08"
dependencies="$build/third-party"
yams_source="$dependencies/Yams-$yams_version"
yams_modules="$dependencies/$architecture-$yams_version"
yaml_headers="$yams_source/Sources/CYaml/include"

prepare_yams() {
    local archive="$dependencies/Yams-$yams_version.tar.gz"
    mkdir -p "$dependencies" "$yams_modules"
    if [[ ! -f "$yams_source/LICENSE" ]]; then
        if [[ ! -f "$archive" ]]; then
            curl -fsSL --max-time 60 \
                "https://codeload.github.com/jpsim/Yams/tar.gz/refs/tags/$yams_version" \
                -o "$archive"
        fi
        printf '%s  %s\n' "$yams_sha" "$archive" | shasum -a 256 --check --status
        tar -xzf "$archive" -C "$dependencies"
    fi

    if [[ ! -f "$yams_modules/libYams.a" || ! -f "$yams_modules/Yams.swiftmodule" ]]; then
        local c_objects=()
        local source
        for source in "$yams_source"/Sources/CYaml/src/*.c; do
            local object="$yams_modules/$(basename "$source" .c).o"
            xcrun clang -isysroot "$sdk" -target "$architecture-apple-macosx14.2" \
                -O2 -DYAML_DECLARE_STATIC -I "$yaml_headers" -c "$source" -o "$object"
            c_objects+=("$object")
        done
        xcrun libtool -static -o "$yams_modules/libCYaml.a" "${c_objects[@]}"
        xcrun swiftc "${swift_flags[@]}" -I "$yaml_headers" -D SWIFT_PACKAGE -O -whole-module-optimization -parse-as-library \
            -emit-module -emit-module-path "$yams_modules/Yams.swiftmodule" \
            -emit-library -static -module-name Yams -o "$yams_modules/libYams.a" \
            "$yams_source"/Sources/Yams/*.swift
    fi
    swift_flags+=(-I "$yams_modules" -I "$yaml_headers" -L "$yams_modules" -lYams -lCYaml)
}
