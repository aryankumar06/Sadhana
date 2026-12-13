#!/usr/bin/env bash
set -euo pipefail

# Builds Focus.app (macOS) and packages it into a drag-to-Applications .dmg image.
# Usage:
#   ./Focus/Scripts/build_mac_dmg.sh [--output /path/to/Focus-Mac.dmg] [--signed]
#
# Notes on macOS CloudKit & Distribution:
# - Default mode builds Release cleanly using local ad-hoc signing without restricted
#   iCloud entitlements if no Apple Developer Mac provisioning profile is available yet,
#   preventing AMFI launch crashes while still letting all local-first features run.
# - Pass --signed (or set DEVELOPER_ID_SIGN_IDENTITY) once this Mac is registered in
#   your Apple Developer account or Developer ID credentials are installed so the
#   embedded CloudKit Private Database entitlement (e.g., iCloud.dev.sadhana.focus)
#   is validated by a provisioning profile.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_FILE="${PROJECT_ROOT}/Focus.xcodeproj"

CONFIGURATION="Release"
USE_PROVISIONED_SIGNING=0
OUTPUT_DMG="${PROJECT_ROOT}/build/Focus-Mac.dmg"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --output)
            OUTPUT_DMG="$2"
            shift 2
            ;;
        --configuration)
            CONFIGURATION="$2"
            shift 2
            ;;
        --signed)
            USE_PROVISIONED_SIGNING=1
            shift
            ;;
        *)
            echo "Unknown argument: $1" >&2
            exit 1
            ;;
    esac
done

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

DERIVED_DATA="${WORK_DIR}/DerivedData"
STAGING_DIR="${WORK_DIR}/dmg-staging"
mkdir -p "${STAGING_DIR}"
mkdir -p "$(dirname "${OUTPUT_DMG}")"

echo "Building Focus-Mac (${CONFIGURATION})..."
if [[ "${USE_PROVISIONED_SIGNING}" -eq 1 ]]; then
    xcodebuild \
        -project "${PROJECT_FILE}" \
        -scheme "Focus-Mac" \
        -configuration "${CONFIGURATION}" \
        -destination "generic/platform=macOS" \
        -derivedDataPath "${DERIVED_DATA}" \
        -allowProvisioningUpdates \
        build
else
    xcodebuild \
        -project "${PROJECT_FILE}" \
        -scheme "Focus-Mac" \
        -configuration "${CONFIGURATION}" \
        -destination "generic/platform=macOS" \
        -derivedDataPath "${DERIVED_DATA}" \
        CODE_SIGNING_ALLOWED=NO \
        build
fi

BUILT_APP="${DERIVED_DATA}/Build/Products/${CONFIGURATION}/Focus.app"
if [[ ! -d "${BUILT_APP}" ]]; then
    echo "Expected app bundle not found at: ${BUILT_APP}" >&2
    exit 1
fi

cp -R "${BUILT_APP}" "${STAGING_DIR}/Focus.app"

if [[ "${USE_PROVISIONED_SIGNING}" -eq 0 ]]; then
    # Local ad-hoc signature without restricted CloudKit entitlements so macOS AMFI
    # allows double-click launch prior to registering the Mac / Developer ID profile.
    SANDBOX_ONLY_ENTITLEMENTS="${WORK_DIR}/sandbox-local.entitlements"
    cat > "${SANDBOX_ONLY_ENTITLEMENTS}" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.network.client</key>
	<true/>
	<key>com.apple.security.files.user-selected.read-only</key>
	<true/>
</dict>
</plist>
PLIST
    codesign --force --deep --sign - --entitlements "${SANDBOX_ONLY_ENTITLEMENTS}" "${STAGING_DIR}/Focus.app"
elif [[ -n "${DEVELOPER_ID_SIGN_IDENTITY:-}" ]]; then
    codesign --force --deep --options runtime --timestamp --sign "${DEVELOPER_ID_SIGN_IDENTITY}" "${STAGING_DIR}/Focus.app"
fi

ln -s /Applications "${STAGING_DIR}/Applications"

echo "Packaging DMG at ${OUTPUT_DMG}..."
rm -f "${OUTPUT_DMG}"
hdiutil create \
    -volname "Focus" \
    -srcfolder "${STAGING_DIR}" \
    -ov \
    -format UDZO \
    "${OUTPUT_DMG}"

echo "Created ${OUTPUT_DMG}"
