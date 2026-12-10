#!/bin/bash
set -euo pipefail
source_dir="$(cd "$(dirname "$0")" && pwd)"
default_library="${1:-$HOME/Movies/Coding Cut Library}"
app_name="VM Workbench.app"
build_dir="$source_dir/build"
stage="$(mktemp -d "${TMPDIR:-/tmp}/codingcut-build.XXXXXX")"
trap 'rm -r "$stage"' EXIT
bundle="$stage/$app_name"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$build_dir"

xcrun swiftc -O -target "$(uname -m)-apple-macosx14.0" \
  "$source_dir"/Sources/*.swift -o "$bundle/Contents/MacOS/CodingCut"
xcrun swift "$source_dir/make-icon.swift" "$source_dir/assets/vibe-motion-logo.png" "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$bundle/Contents/Resources/AppIcon.icns"

python3 - "$bundle/Contents/Info.plist" "$default_library" <<'PY'
from pathlib import Path
import plistlib
import sys
output, library = sys.argv[1:]
with Path(output).open("wb") as file:
    plistlib.dump({
        "CFBundleDevelopmentRegion": "zh_CN",
        "CFBundleDisplayName": "VM Workbench",
        "CFBundleExecutable": "CodingCut",
        "CFBundleIconFile": "AppIcon",
        "CFBundleIdentifier": "local.codingcut.desktop",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleName": "VM Workbench",
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "0.3.4",
        "CFBundleSupportedPlatforms": ["MacOSX"],
        "CFBundleVersion": "7",
        "CodingCutDefaultLibrary": library,
        "LSApplicationCategoryType": "public.app-category.video",
        "LSMinimumSystemVersion": "14.0",
        "NSHighResolutionCapable": True,
        "NSPrincipalClass": "NSApplication",
    }, file)
PY

codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
ditto "$bundle" "$build_dir/$app_name"
codesign --verify --strict "$build_dir/$app_name"
printf '%s\n' "$build_dir/$app_name"
