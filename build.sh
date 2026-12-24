#!/bin/bash
# Builds build/Toolset.app and signs it.
#   ./build.sh             build only
#   ./build.sh --test      run Swift Testing with the same SDK as the app
#   ./build.sh --run       build, quit the running copy, and open the new one from build/
#   ./build.sh --install   build, quit the running copy, copy the app to /Applications, and open it from there
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Toolset.app

SDK=$(xcrun --show-sdk-path)
# Some standalone 27.x command line tools omit the SwiftUI @State macro.
if [[ "$SDK" == *CommandLineTools* && -d "$(dirname "$SDK")/MacOSX26.5.sdk" ]] &&
   ! printf 'import SwiftUI\nstruct Probe { @State var n = 0 }\n' | swiftc -typecheck - >/dev/null 2>&1; then
    SDK="$(dirname "$SDK")/MacOSX26.5.sdk"
fi
if [[ "${1:-}" == "--test" ]]; then
    exec swift test --disable-xctest --sdk "$SDK"
fi
echo "Building with $SDK"
swift build --sdk "$SDK" -c release --product ToolsetApp
BIN_DIR=$(swift build --sdk "$SDK" -c release --show-bin-path)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/ToolsetApp" "$APP/Contents/MacOS/Toolset"
cp Resources/Toolset/Info.plist "$APP/Contents/Info.plist"
cp Resources/Toolset/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# SwiftPM writes the deployment target (26.0) as the SDK version of the binary.
# macOS then runs the app in compatibility mode, with the old window design.
# Write the real SDK version, so the app gets the current design.
SDK_VERSION=$(xcrun --sdk "$SDK" --show-sdk-version)
vtool -set-build-version macos 26.0 "$SDK_VERSION" -replace -output "$APP/Contents/MacOS/Toolset" "$APP/Contents/MacOS/Toolset"

# macOS ties the Accessibility permission to the code signature.
# The Apple Development identity gives the same signature on every build, so the permission stays.
IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
if [ -n "$IDENTITY" ]; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "WARNING: No Apple Development identity found. The app gets an ad-hoc signature." >&2
    echo "WARNING: You must grant the Accessibility permission again after each build." >&2
    codesign --force --sign - "$APP"
fi
echo "Built $APP"

# Let the app finish saving edits before a relaunch.
quit_running_toolset() {
    swift -e '
        import AppKit
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.nhaatjnamphan.Toolset")
        for app in apps { app.terminate() }
        let deadline = Date().addingTimeInterval(8)
        while apps.contains(where: { !$0.isTerminated }) && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        if apps.contains(where: { !$0.isTerminated }) {
            print("Toolset is still open. Check for unsaved changes.")
            exit(1)
        }
    '
}

case "${1:-}" in
    --run)
        quit_running_toolset
        open "$APP"
        ;;
    --install)
        INSTALLED="/Applications/Toolset.app"
        quit_running_toolset
        rm -rf "$INSTALLED"
        ditto "$APP" "$INSTALLED"
        open "$INSTALLED"
        echo "Installed $INSTALLED"
        ;;
esac
