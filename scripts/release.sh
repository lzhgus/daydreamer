#!/bin/bash
#
# Build a Daydreamer ZIP and DMG, and publish them as a GitHub release.
#
# Usage:
#   ./scripts/release.sh <version> <build_number>                   # sign, notarize, publish
#   ./scripts/release.sh --skip-notarize <version> <build_number>   # local trial build, nothing is published
#
# Environment:
#   SIGN_IDENTITY       e.g. "Developer ID Application: Your Name (TEAMID)".
#                       Optional with --skip-notarize, which then signs ad hoc.
#   APPLE_ID            Apple ID used for notarization
#   TEAM_ID             its developer team
#   NOTARIZE_PASSWORD   app-specific password from account.apple.com
#   GITHUB_REPO         where to publish, e.g. "owner/daydreamer"
#
# Requires xcodegen, and gh (logged in) to publish. Uses create-dmg for a nicer DMG if installed.

set -euo pipefail

usage() {
    echo "Usage: $0 [--skip-notarize] <version> <build_number>" >&2
    exit 1
}

fail() {
    echo "Error: $*" >&2
    exit 1
}

SKIP_NOTARIZE=false
ARGS=()
for arg in "$@"; do
    case "$arg" in
        --skip-notarize) SKIP_NOTARIZE=true ;;
        -*) usage ;;
        *) ARGS+=("$arg") ;;
    esac
done
[ "${#ARGS[@]}" -eq 2 ] || usage
VERSION="${ARGS[0]}"
BUILD="${ARGS[1]}"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || fail "version must look like 2.0.0"
[[ "$BUILD" =~ ^[0-9]+$ ]] || fail "build number must be a whole number"

cd "$(dirname "$0")/.."

APP_NAME="Daydreamer"
BUILD_DIR="$PWD/build"
ARCHIVE="$BUILD_DIR/archive/$APP_NAME.xcarchive"
APP="$BUILD_DIR/export/$APP_NAME.app"
ZIP="$BUILD_DIR/releases/$APP_NAME-$VERSION.zip"
DMG="$BUILD_DIR/releases/$APP_NAME-$VERSION.dmg"

# --- Check everything up front, before the slow part ---
command -v xcodegen >/dev/null || fail "xcodegen not found (brew install xcodegen)"
if $SKIP_NOTARIZE; then
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
else
    for name in SIGN_IDENTITY APPLE_ID TEAM_ID NOTARIZE_PASSWORD GITHUB_REPO; do
        [ -n "${!name:-}" ] || fail "$name is not set"
    done
    command -v gh >/dev/null || fail "gh not found (brew install gh)"
    gh auth status >/dev/null || fail "gh is not logged in (gh auth login)"
    [ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first"
    COMMIT="$(git rev-parse HEAD)"
    gh api "repos/$GITHUB_REPO/commits/$COMMIT" >/dev/null || fail "push $COMMIT to $GITHUB_REPO first"
fi

echo "=== $APP_NAME $VERSION (build $BUILD) ==="

# --- Build ---
echo "Archiving..."
rm -rf "$BUILD_DIR/archive" "$BUILD_DIR/export" "$BUILD_DIR/releases"
mkdir -p "$BUILD_DIR/archive" "$BUILD_DIR/export" "$BUILD_DIR/releases"
xcodegen generate --quiet
xcodebuild archive \
    -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -destination 'generic/platform=macOS' \
    -archivePath "$ARCHIVE" \
    -quiet \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD"
ditto "$ARCHIVE/Products/Applications/$APP_NAME.app" "$APP"

# --- Sign, innermost code first ---
echo "Signing as: $SIGN_IDENTITY"
SIGN=(codesign --force --sign "$SIGN_IDENTITY")
# An ad hoc signature has no team, so the hardened runtime would refuse to load Sparkle.
[ "$SIGN_IDENTITY" = "-" ] || SIGN+=(--options runtime --timestamp)

SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
for item in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
    "${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/Current/$item"
done
"${SIGN[@]}" "$SPARKLE"
"${SIGN[@]}" --entitlements Daydreamer/Daydreamer.entitlements "$APP"
codesign --verify --deep --strict "$APP"

# --- Notarize ---
if ! $SKIP_NOTARIZE; then
    echo "Notarizing..."
    NOTARIZE_ZIP="$BUILD_DIR/export/notarize.zip"
    ditto -c -k --keepParent "$APP" "$NOTARIZE_ZIP"
    xcrun notarytool submit "$NOTARIZE_ZIP" \
        --apple-id "$APPLE_ID" --team-id "$TEAM_ID" --password "$NOTARIZE_PASSWORD" --wait
    xcrun stapler staple "$APP"
    rm "$NOTARIZE_ZIP"
fi

# --- Package ---
echo "Packaging..."
ditto -c -k --keepParent "$APP" "$ZIP"
if command -v create-dmg >/dev/null; then
    create-dmg \
        --volname "$APP_NAME" \
        --window-pos 200 120 \
        --window-size 660 400 \
        --icon-size 128 \
        --icon "$APP_NAME.app" 180 180 \
        --app-drop-link 480 180 \
        --hide-extension "$APP_NAME.app" \
        --no-internet-enable \
        "$DMG" "$APP"
else
    ln -s /Applications "$BUILD_DIR/export/Applications"
    hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$BUILD_DIR/export" -format UDZO "$DMG"
fi

if $SKIP_NOTARIZE; then
    echo "Done. Not notarized and not published:"
    printf '  %s\n' "$ZIP" "$DMG"
    exit 0
fi

# --- Publish ---
echo "Publishing to $GITHUB_REPO..."
gh release create "v$VERSION" "$ZIP" "$DMG" \
    --repo "$GITHUB_REPO" --target "$COMMIT" --title "$APP_NAME $VERSION" --generate-notes
