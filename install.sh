#!/bin/bash
# TinyRecorder installer
#
#   curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
#
# Downloads the latest release (from dl.tinyrecorder.app, falling back to GitHub),
# checks its SHA-256 and code signature, and installs it to /Applications. Files
# downloaded with curl carry no quarantine flag, so macOS doesn't block the first launch.
#
# Options (environment variables):
#   TINYRECORDER_VERSION=1.8.42   install a specific version instead of the latest
#   TINYRECORDER_NO_OPEN=1        don't launch the app after installing
set -euo pipefail

REPO="33to9/TinyRecorder"
DL_BASE="https://dl.tinyrecorder.app"
APP_NAME="TinyRecorder.app"
BUNDLE_ID="com.33to9.TinyRecorder"
DEST_DIR="/Applications"
TMP_DIR=""

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }
cleanup() { [ -n "${TMP_DIR:-}" ] && rm -rf "$TMP_DIR"; }
trap cleanup EXIT

# Everything runs inside main, so a partially downloaded script never executes.
main() {
    [ "$(uname -s)" = "Darwin" ] || fail "TinyRecorder only runs on macOS."
    local os_ver os_major os_minor
    os_ver=$(sw_vers -productVersion)
    os_major=$(printf '%s' "$os_ver" | cut -d. -f1)
    os_minor=$(printf '%s' "$os_ver" | cut -d. -f2)
    os_minor=${os_minor:-0}
    if [ "$os_major" -lt 12 ] || { [ "$os_major" -eq 12 ] && [ "$os_minor" -lt 3 ]; }; then
        fail "TinyRecorder requires macOS 12.3 or later (found ${os_ver})."
    fi

    local primary_api="${DL_BASE}/latest.json"
    local fallback_api="https://api.github.com/repos/${REPO}/releases/latest"
    if [ -n "${TINYRECORDER_VERSION:-}" ]; then
        local req_ver="${TINYRECORDER_VERSION#v}"
        primary_api="${DL_BASE}/releases/v${req_ver}.json"
        fallback_api="https://api.github.com/repos/${REPO}/releases/tags/v${req_ver}"
    fi

    say "Looking up the release…"
    local json=""
    json=$(curl -fsSL --connect-timeout 10 --max-time 20 "$primary_api" 2>/dev/null || true)
    if [ -z "$json" ]; then
        json=$(curl -fsSL --connect-timeout 10 --max-time 20 -H "Accept: application/vnd.github+json" "$fallback_api") \
            || fail "Could not fetch release metadata (${primary_api} or ${fallback_api})."
    fi

    local parsed tag="" url="" digest=""
    parsed=$(printf '%s' "$json" | /usr/bin/osascript -l JavaScript -e '
        ObjC.import("Foundation");
        const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile;
        const text = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js;
        const rel = JSON.parse(text);
        if (rel.zip && rel.zip.url) {
            [rel.tag_name || "", rel.zip.url || "", rel.zip.sha256 || ""].join("\t");
        } else {
            const asset = (rel.assets || []).find(a => /_macOS\.zip$/.test(a.name || ""));
            const digest = asset && typeof asset.digest === "string" && asset.digest.startsWith("sha256:")
                ? asset.digest.slice(7) : "";
            [rel.tag_name || "", asset ? (asset.browser_download_url || "") : "", digest].join("\t");
        }
    ' 2>/dev/null) || fail "Could not parse release metadata."
    IFS=$'\t' read -r tag url digest <<< "$parsed"
    [ -n "$tag" ] && [ -n "$url" ] || fail "No macOS zip found in release ${tag:-?}."
    case "$digest" in
        *[!0-9a-fA-F]*|'') fail "Release ${tag} is missing a valid SHA-256 digest; refusing to install." ;;
    esac
    [ "${#digest}" -eq 64 ] || fail "Release ${tag} has an invalid SHA-256 digest; refusing to install."

    TMP_DIR=$(mktemp -d)

    say "Downloading TinyRecorder ${tag}…"
    curl -fL --progress-bar -o "$TMP_DIR/TinyRecorder.zip" "$url" || fail "Download failed."

    local actual
    actual=$(shasum -a 256 "$TMP_DIR/TinyRecorder.zip" | cut -d' ' -f1)
    [ "$actual" = "$digest" ] || fail "Checksum mismatch (expected ${digest}, got ${actual})."
    say "Checksum OK."

    ditto -x -k "$TMP_DIR/TinyRecorder.zip" "$TMP_DIR/unzipped" || fail "Could not unpack the download."
    local app="$TMP_DIR/unzipped/${APP_NAME}"
    [ -d "$app" ] || fail "${APP_NAME} not found in the download."
    # Verify the cryptographic seal on disk (succeeds for self-signed builds; fails on corruption).
    codesign --verify --deep --strict "$app" >/dev/null 2>&1 \
        || fail "Code signature verification failed; refusing to install."
    [ "$(defaults read "$app/Contents/Info.plist" CFBundleIdentifier)" = "$BUNDLE_ID" ] \
        || fail "Unexpected bundle identifier."

    # Quit a running copy so it can be replaced.
    if pgrep -xq TinyRecorder; then
        say "Quitting the running TinyRecorder…"
        osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
        local i
        for i in $(seq 1 20); do pgrep -xq TinyRecorder || break; sleep 0.5; done
        pgrep -xq TinyRecorder && fail "TinyRecorder is still running (recording?). Quit it and try again."
    fi

    # /Applications is writable for admin users; otherwise ask for sudo.
    local sudo=""
    [ -w "$DEST_DIR" ] || sudo="sudo"
    [ -e "$DEST_DIR/$APP_NAME" ] && [ ! -w "$DEST_DIR/$APP_NAME" ] && sudo="sudo"
    [ -n "$sudo" ] && say "Administrator password needed to write to ${DEST_DIR}."

    say "Installing to ${DEST_DIR}…"
    local stage="$DEST_DIR/.${APP_NAME}.new.$$"
    local backup="$DEST_DIR/.${APP_NAME}.old.$$"
    $sudo rm -rf "$stage" "$backup"
    if ! $sudo ditto "$app" "$stage"; then
        $sudo rm -rf "$stage"
        fail "Could not copy ${APP_NAME} to ${DEST_DIR}."
    fi
    # curl downloads aren't quarantined, but clear it anyway in case the zip was.
    $sudo xattr -dr com.apple.quarantine "$stage" 2>/dev/null || true
    if [ -e "$DEST_DIR/$APP_NAME" ]; then
        $sudo mv "$DEST_DIR/$APP_NAME" "$backup"
    fi
    if ! $sudo mv "$stage" "$DEST_DIR/$APP_NAME"; then
        [ -e "$backup" ] && $sudo mv "$backup" "$DEST_DIR/$APP_NAME" || true
        $sudo rm -rf "$stage"
        fail "Could not install ${APP_NAME} into ${DEST_DIR}."
    fi
    $sudo rm -rf "$backup"

    link_cli

    say "TinyRecorder ${tag} installed. Future updates: TinyRecorder → Check for Updates…"
    if [ -z "${TINYRECORDER_NO_OPEN:-}" ]; then
        open "$DEST_DIR/$APP_NAME"
    fi
}

# Links the `tinyrecorder` command into /usr/local/bin when that needs no password,
# otherwise says how to do it. Never replaces a file that isn't our link.
link_cli() {
    local cli="$DEST_DIR/$APP_NAME/Contents/Resources/tinyrecorder"
    local link="/usr/local/bin/tinyrecorder"
    [ -x "$cli" ] || return 0
    local is_ours=0
    if [ -L "$link" ]; then
        case "$(readlink "$link" 2>/dev/null || true)" in
            */TinyRecorder.app/Contents/Resources/tinyrecorder) is_ours=1 ;;
        esac
    fi
    if [ "$is_ours" -eq 1 ] || [ ! -e "$link" ]; then
        if [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
            ln -sf "$cli" "$link" && { say "Command-line tool: tinyrecorder (run 'tinyrecorder help')."; return 0; }
        fi
    fi
    say "Command-line tool (optional): sudo mkdir -p /usr/local/bin && sudo ln -sf \"$cli\" $link"
}

main "$@"
