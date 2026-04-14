#!/usr/bin/env bash
#
# build-app.sh — compile NVMe Health and assemble a macOS .app bundle.
#
# Usage:
#     ./build-app.sh            # Release build, ad-hoc signed, universal if possible
#     ./build-app.sh --debug    # Debug build, faster iteration
#     ./build-app.sh --open     # Open the resulting .app in Finder
#     ./build-app.sh --run      # Launch the app after building
#     ./build-app.sh --sign "Developer ID Application: Your Name (TEAMID)"
#
# Produces:
#     ./dist/NVMeHealth.app
#
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="release"
OPEN_AFTER=0
RUN_AFTER=0
SIGN_IDENTITY="-"   # "-" means ad-hoc signing

while [[ $# -gt 0 ]]; do
    case "$1" in
        --debug)  CONFIG="debug"; shift ;;
        --release) CONFIG="release"; shift ;;
        --open)   OPEN_AFTER=1; shift ;;
        --run)    RUN_AFTER=1; shift ;;
        --sign)   SIGN_IDENTITY="$2"; shift 2 ;;
        -h|--help)
            sed -n '2,16p' "$0"; exit 0 ;;
        *)
            echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "This script must be run on macOS." >&2
    exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
    echo "error: swift not found. Install Xcode or the Swift toolchain." >&2
    exit 1
fi

APP_NAME="NVMeHealth"
DISPLAY_NAME="NVMe Health"
DIST_DIR="./dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"

echo "==> Cleaning ${DIST_DIR}"
rm -rf "${APP_BUNDLE}"
mkdir -p "${DIST_DIR}"

# Try a universal (arm64 + x86_64) build. Fall back to the host arch if the
# arch isn't installed (e.g. x86_64 toolchain missing on an arm Mac).
ARCH_ARGS=(--arch arm64 --arch x86_64)
echo "==> swift build -c ${CONFIG} ${ARCH_ARGS[*]}"
if ! swift build -c "${CONFIG}" "${ARCH_ARGS[@]}"; then
    echo "==> Universal build failed, retrying with host architecture only"
    ARCH_ARGS=()
    swift build -c "${CONFIG}"
fi

BIN_PATH="$(swift build -c "${CONFIG}" "${ARCH_ARGS[@]}" --show-bin-path)"
EXEC_SRC="${BIN_PATH}/${APP_NAME}"

if [[ ! -x "${EXEC_SRC}" ]]; then
    echo "error: built executable not found at ${EXEC_SRC}" >&2
    exit 1
fi

echo "==> Assembling ${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${EXEC_SRC}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "./Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"

# Drop a PkgInfo file (traditional, not required but tidy).
printf 'APPL????' > "${APP_BUNDLE}/Contents/PkgInfo"

echo "==> Codesigning with identity: ${SIGN_IDENTITY}"
codesign --force \
         --deep \
         --options runtime \
         --entitlements "./Resources/NVMeHealth.entitlements" \
         --sign "${SIGN_IDENTITY}" \
         "${APP_BUNDLE}"

codesign --verify --verbose=2 "${APP_BUNDLE}" || true

echo ""
echo "Built ${DISPLAY_NAME} → ${APP_BUNDLE}"
echo ""
echo "Install:"
echo "    mv \"${APP_BUNDLE}\" /Applications/"
echo ""
echo "Run from Terminal (recommended first launch, NVMe SMART needs root):"
echo "    sudo \"${APP_BUNDLE}/Contents/MacOS/${APP_NAME}\""
echo ""

if [[ "${OPEN_AFTER}" == "1" ]]; then
    open -R "${APP_BUNDLE}"
fi
if [[ "${RUN_AFTER}" == "1" ]]; then
    open "${APP_BUNDLE}"
fi
