#!/bin/bash

set -euo pipefail

APP_NAME="Spellbreak"
INFO_PLIST="Sources/Spellbreak/Resources/Info.plist"
TEAM_ID="V433H655PN"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")
DMG_NAME="${APP_NAME}-v${VERSION}"

SIGN_IDENTITY="${SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-AC_PASSWORD}"
LOCAL_MODE=0

usage() {
    cat <<EOF
Usage: ./build-dmg.sh [--sign "Developer ID Application: Name (TEAMID)"] [--local]

Production (default): builds a signed, notarized, stapled universal Direct DMG at
  dist/Spellbreak-vVERSION.dmg and the byte-identical stable alias
  dist/Spellbreak.dmg. Fails closed on missing identity, notary history,
  rejection, missing tickets/Gatekeeper/doctor, wrong mode, or missing slice.

--local: scratch debug only (ad-hoc, no notarization). Writes to build-local/ and
  dist-local/ so a debug build can never overwrite release artifacts.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --sign)
            if [[ $# -lt 2 || "$2" == --* ]]; then
                echo "Missing value for --sign" >&2
                usage
                exit 2
            fi
            SIGN_IDENTITY="$2"
            shift 2
            ;;
        --local)
            LOCAL_MODE=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage
            exit 2
            ;;
    esac
done

# The release path refuses ambient weakening switches outright. Only the explicit
# --local flag selects a scratch build, and that build never touches release paths.
for weakening in LOCAL LOCAL_BUILD SKIP_NOTARIZE; do
    if [[ -n "${!weakening:-}" ]]; then
        echo "❌ ${weakening} is not honored by build-dmg.sh. Use --local for scratch builds or unset it." >&2
        exit 2
    fi
done

if [[ "$LOCAL_MODE" == "1" ]]; then
    BUILD_ROOT="build-local"
    APP_BUNDLE="${BUILD_ROOT}/${APP_NAME}.app"
    DMG_DIR="dist-local"
    DMG_PATH="${DMG_DIR}/${DMG_NAME}-local.dmg"
else
    BUILD_ROOT="build"
    APP_BUNDLE="${BUILD_ROOT}/${APP_NAME}.app"
    DMG_DIR="dist"
    DMG_PATH="${DMG_DIR}/${DMG_NAME}.dmg"
fi

# Pin Direct compile mode and both slices: ambient environment can never turn a
# Direct build into a MAS-mode binary or an arm64-only artifact.
export SPELLBREAK_APP_STORE=0
export UNIVERSAL=1

echo "🔮 Building ${APP_NAME} v${VERSION} (Direct mode: lock #1)..."

if [[ "$LOCAL_MODE" == "1" ]]; then
    echo "🧪 Local scratch build (ad-hoc, not distributable) → ${DMG_DIR%/}/"
    rm -rf "$BUILD_ROOT"
    BUILD_ROOT="$BUILD_ROOT" SPELLBREAK_APP_STORE=0 UNIVERSAL=1 ./build-app.sh
else
    if [[ -z "$SIGN_IDENTITY" ]]; then
        SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
            | grep "Developer ID Application" | head -1 | sed 's/.*"\(.*\)"/\1/' || true)
    fi
    if [[ -z "$SIGN_IDENTITY" ]]; then
        echo "❌ No Developer ID Application identity found. Production build refuses ad-hoc signing." >&2
        exit 1
    fi
    if [[ "$SIGN_IDENTITY" != *"Developer ID Application"* || "$SIGN_IDENTITY" != *"(${TEAM_ID})"* ]]; then
        echo "❌ Signing identity must be a Developer ID Application for team ${TEAM_ID}: ${SIGN_IDENTITY}" >&2
        exit 1
    fi

    DMG_DOCTOR="$(command -v dmg-doctor || true)"
    if [[ -z "$DMG_DOCTOR" && -x "$HOME/.local/bin/dmg-doctor" ]]; then
        DMG_DOCTOR="$HOME/.local/bin/dmg-doctor"
    fi
    if [[ -z "$DMG_DOCTOR" ]]; then
        echo "❌ dmg-doctor is required for production builds and was not found." >&2
        exit 1
    fi

    if ! xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
        echo "❌ Notarization profile '${NOTARY_PROFILE}' unavailable/expired. Production build stopped." >&2
        exit 1
    fi

    if ! xcrun --find actool >/dev/null 2>&1; then
        echo "❌ Full Xcode tools (actool) unavailable." >&2
        exit 1
    fi

    # Ensure the build target is clean for the pinned Direct mode.
    rm -rf "$BUILD_ROOT"
    BUILD_ROOT="$BUILD_ROOT" SPELLBREAK_APP_STORE=0 UNIVERSAL=1 ./build-app.sh --sign "$SIGN_IDENTITY"
fi

# --- Release gates on the built app (before packaging) ---
BIN="${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
if [[ "$LOCAL_MODE" != "1" ]]; then
    ARCHS=$(lipo -archs "$BIN")
    if [[ "$ARCHS" != *arm64* || "$ARCHS" != *x86_64* ]]; then
        echo "❌ Direct release must be universal; got: ${ARCHS}" >&2
        exit 1
    fi

    # Negative per-slice gate: Direct must contain no StoreKit or trial code/strings.
    for arch in arm64 x86_64; do
        slice_report="${BUILD_ROOT}/direct-check-${arch}.txt"
        {
            otool -arch "$arch" -L "$BIN" 2>/dev/null || true
            nm -arch "$arch" -u "$BIN" 2>/dev/null || true
            strings -arch "$arch" -a "$BIN" 2>/dev/null || true
        } > "$slice_report"
        if grep -E 'StoreKit|com\.pabloalvarado\.spellbreak\.(trial|unlock)|SPELLBREAK_TRIAL_SECONDS|Try Free for 7 Days|Restore Purchase' "$slice_report" >/dev/null; then
            echo "❌ Direct ${arch} slice links StoreKit or carries App Store purchase strings. Fix compile flags." >&2
            exit 1
        fi
    done
    if ! codesign --verify --deep --strict "$APP_BUNDLE" >/dev/null 2>&1; then
        echo "❌ Built app signature failed strict verification." >&2
        exit 1
    fi
    codesign -dv --verbose=4 "$APP_BUNDLE" > "${BUILD_ROOT}/direct-codesign.txt" 2>&1 || true
    if ! grep -q "Authority=Developer ID Application" "${BUILD_ROOT}/direct-codesign.txt"; then
        echo "❌ Built app is not signed with Developer ID Application." >&2
        exit 1
    fi
    codesign -d --entitlements :- "$APP_BUNDLE" > "${BUILD_ROOT}/direct-entitlements.plist" 2>/dev/null || true
    if ! grep -q "com.apple.security.app-sandbox" "${BUILD_ROOT}/direct-entitlements.plist" \
        || grep -Eq "com.apple.security.(network|device.microphone|get-task-allow)" "${BUILD_ROOT}/direct-entitlements.plist"; then
        echo "❌ Direct app entitlements must be sandbox-only with no network/mic/debug grants." >&2
        exit 1
    fi
fi

# Prefer notarizing the .app BEFORE packing the DMG so the dragged app carries its
# own offline ticket inside /Applications.
if [[ "$LOCAL_MODE" != "1" ]]; then
    echo "🔐 Notarizing ${APP_BUNDLE} before packaging DMG (profile: ${NOTARY_PROFILE})..."
    APP_ZIP="${BUILD_ROOT}/${APP_NAME}-notarize.zip"
    APP_RESULT="${BUILD_ROOT}/notary-app.json"
    ditto -c -k --keepParent "$APP_BUNDLE" "$APP_ZIP"
    if ! xcrun notarytool submit "$APP_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$APP_RESULT"; then
        rm -f "$APP_ZIP"
        echo "❌ App notarization submission failed. See ${APP_RESULT}" >&2
        exit 1
    fi
    rm -f "$APP_ZIP"
    if ! python3 - "$APP_RESULT" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as fh:
        data = json.load(fh)
except Exception:
    sys.exit(1)
sys.exit(0 if data.get("status") == "Accepted" else 1)
PY
    then
        echo "❌ App notarization was not Accepted. See ${APP_RESULT}" >&2
        exit 1
    fi
    xcrun stapler staple "$APP_BUNDLE"
    xcrun stapler validate "$APP_BUNDLE"
    if ! spctl -a -vv -t execute "$APP_BUNDLE"; then
        echo "❌ Gatekeeper rejected the notarized app." >&2
        exit 1
    fi
fi

echo "💿 Creating DMG..."
mkdir -p "$DMG_DIR"
rm -f "$DMG_PATH"

prepare_dmg_stage() {
    local stage_dir="$1"
    rm -rf "$stage_dir"
    mkdir -p "$stage_dir"
    chmod 0755 "$stage_dir"
    ditto "$APP_BUNDLE" "${stage_dir}/${APP_NAME}.app"
    if [[ "$LOCAL_MODE" != "1" ]]; then
        xcrun stapler staple "${stage_dir}/${APP_NAME}.app" >/dev/null
        xcrun stapler validate "${stage_dir}/${APP_NAME}.app"
    fi
    chmod -R u+rwX,go+rX "$stage_dir"
    chmod 0755 "$stage_dir"
}

DMG_STAGING="$(mktemp -d)"
MOUNT_DIR="$(mktemp -d)"
cleanup() {
    if mount | grep -F " on ${MOUNT_DIR} (" >/dev/null; then
        hdiutil detach "$MOUNT_DIR" -quiet || true
    fi
    rm -rf "$DMG_STAGING" "$MOUNT_DIR"
}
trap cleanup EXIT
prepare_dmg_stage "$DMG_STAGING"

BG_TIFF="Sources/Spellbreak/Resources/dmg-background.tiff"
if command -v create-dmg >/dev/null 2>&1; then
    CREATE_DMG_ARGS=(
        --volname "$APP_NAME"
        --volicon "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
        --window-pos 200 120
        --window-size 660 428
        --text-size 13
        --icon-size 112
        --icon "${APP_NAME}.app" 165 190
        --hide-extension "${APP_NAME}.app"
        --app-drop-link 495 190
        --no-internet-enable
        --format UDZO
        --overwrite
    )
    if [[ -f "$BG_TIFF" ]]; then
        CREATE_DMG_ARGS+=(--background "$BG_TIFF")
    fi
    if ! create-dmg "${CREATE_DMG_ARGS[@]}" "$DMG_PATH" "$DMG_STAGING"; then
        rm -f "$DMG_PATH"
    fi
fi

if [[ ! -f "$DMG_PATH" ]]; then
    echo "💿 Fallback: Creating DMG with hdiutil..."
    prepare_dmg_stage "$DMG_STAGING"
    ln -s /Applications "${DMG_STAGING}/Applications"
    chmod 0755 "$DMG_STAGING"
    hdiutil create \
        -volname "$APP_NAME" \
        -srcfolder "$DMG_STAGING" \
        -ov \
        -format UDZO \
        -imagekey zlib-level=9 \
        "$DMG_PATH"
fi

if [[ "$LOCAL_MODE" == "1" ]]; then
    codesign --remove-signature "$DMG_PATH" >/dev/null 2>&1 || true
    echo "🧪 Local scratch DMG ready: ${DMG_PATH}"
    exit 0
fi

echo "🔏 Signing DMG..."
codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG_PATH"
codesign --verify --verbose "$DMG_PATH"

echo "🔐 Submitting DMG for notarization (profile: ${NOTARY_PROFILE})..."
DMG_RESULT="${BUILD_ROOT}/notary-dmg.json"
if ! xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$DMG_RESULT"; then
    echo "❌ DMG notarization submission failed. See ${DMG_RESULT}" >&2
    exit 1
fi
if ! python3 - "$DMG_RESULT" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as fh:
        data = json.load(fh)
except Exception:
    sys.exit(1)
sys.exit(0 if data.get("status") == "Accepted" else 1)
PY
then
    echo "❌ DMG notarization was not Accepted. See ${DMG_RESULT}" >&2
    exit 1
fi
xcrun stapler staple "$DMG_PATH"
xcrun stapler validate "$DMG_PATH"

if ! spctl -a -vv -t open --context context:primary-signature "$DMG_PATH"; then
    echo "❌ Gatekeeper rejected the signed DMG." >&2
    exit 1
fi

# Verify the mounted image contains exactly the built app, not a stale payload.
hdiutil attach "$DMG_PATH" -nobrowse -readonly -quiet -mountpoint "$MOUNT_DIR"
INNER_APP="${MOUNT_DIR}/${APP_NAME}.app"
if [[ ! -d "$INNER_APP" ]]; then
    echo "❌ Mounted DMG is missing ${APP_NAME}.app." >&2
    exit 1
fi
if ! diff -qr "$APP_BUNDLE" "$INNER_APP" >/dev/null; then
    echo "❌ Mounted DMG payload differs from the built app." >&2
    exit 1
fi
xcrun stapler validate "$INNER_APP"
codesign --verify --strict "$INNER_APP"
spctl -a -vv -t execute "$INNER_APP"
hdiutil detach "$MOUNT_DIR" -quiet

if ! "$DMG_DOCTOR" "$DMG_PATH"; then
    echo "❌ dmg-doctor rejected ${DMG_PATH}. Not promoting." >&2
    exit 1
fi

# Stage both Direct names from the single verified file; byte-compare.
STABLE_PATH="${DMG_DIR}/${APP_NAME}.dmg"
STAGED_STABLE="$(mktemp -u "${DMG_DIR}/.${APP_NAME}-stable.XXXXXX")"
cp "$DMG_PATH" "$STAGED_STABLE"
if ! cmp -s "$DMG_PATH" "$STAGED_STABLE"; then
    rm -f "$STAGED_STABLE"
    echo "❌ Stable alias copy differs from verified DMG. Not promoting." >&2
    exit 1
fi
mv -f "$STAGED_STABLE" "$STABLE_PATH"

echo "DMG build complete"
echo "   App:    ${APP_BUNDLE}"
echo "   DMG:    ${DMG_PATH}"
echo "   Stable: ${STABLE_PATH}"
shasum -a 256 "$DMG_PATH" "$STABLE_PATH"
du -h "$DMG_PATH" | awk '{print "   Size: " $1}'
