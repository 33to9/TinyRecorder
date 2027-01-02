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
#   TINYRECORDER_VERSION=1.8.43   install a specific version instead of the latest
#   TINYRECORDER_NO_OPEN=1        don't launch the app after installing
set -euo pipefail

REPO="33to9/TinyRecorder"
DL_BASE="https://dl.tinyrecorder.app"
APP_NAME="TinyRecorder.app"
BUNDLE_ID="com.33to9.TinyRecorder"
DEST_DIR="/Applications"
OSASCRIPT="${TR_OSASCRIPT:-/usr/bin/osascript}"
TMP_DIR=""
STAGE_DIR=""
BACKUP_DIR=""
STAGE_SUDO=""
REL_TAG=""
REL_URL=""
REL_DIGEST=""
REL_ERR=""
DL_ACTUAL=""

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }
cleanup() { [ -n "${TMP_DIR:-}" ] && rm -rf "$TMP_DIR" || true; if [ -n "${BACKUP_DIR:-}" ] && [ -e "$BACKUP_DIR" ] && [ ! -e "${DEST_DIR:-/Applications}/${APP_NAME:-TinyRecorder.app}" ]; then ${STAGE_SUDO:-} mv "$BACKUP_DIR" "${DEST_DIR:-/Applications}/${APP_NAME:-TinyRecorder.app}" 2>/dev/null || true; fi; [ -n "${STAGE_DIR:-}" ] && [ -e "$STAGE_DIR" ] && ${STAGE_SUDO:-} rm -rf "$STAGE_DIR" 2>/dev/null || true; }
trap cleanup EXIT

# Fetches and validates release metadata from $1 (optional extra curl header $2).
# Populates REL_TAG, REL_URL, REL_DIGEST on success; sets REL_ERR and returns 1 on failure.
resolve_release() {
    local api_url="$1" extra_header="${2:-}" json="" parsed=""
    local curl_args=(-fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 20)
    [ -n "$extra_header" ] && curl_args+=(-H "$extra_header")

    json=$(curl "${curl_args[@]}" "$api_url" 2>/dev/null || true)
    if [ -z "$json" ]; then
        REL_ERR="Could not fetch release metadata (${api_url})."
        return 1
    fi

    parsed=$(printf '%s' "$json" | "$OSASCRIPT" -l JavaScript -e '
        ObjC.import("Foundation");
        const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile;
        const ns = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding);
        const text = ObjC.unwrap(ns);
        if (typeof text !== "string") { throw new Error("invalid utf-8"); }
        const rel = JSON.parse(text);
        if (!rel || typeof rel !== "object") { throw new Error("invalid json"); }
        const tag = typeof rel.tag_name === "string" ? rel.tag_name : "";
        let url = "", digest = "";
        if (rel.zip && typeof rel.zip === "object" && typeof rel.zip.url === "string") {
            url = rel.zip.url;
            digest = typeof rel.zip.sha256 === "string" ? rel.zip.sha256 : "";
        } else {
            const asset = Array.isArray(rel.assets)
                ? rel.assets.find(a => a && typeof a.name === "string" && /_macOS\.zip$/.test(a.name))
                : null;
            url = asset && typeof asset.browser_download_url === "string" ? asset.browser_download_url : "";
            digest = asset && typeof asset.digest === "string" && asset.digest.startsWith("sha256:")
                ? asset.digest.slice(7) : "";
        }
        [tag, url, digest].join("\n");
    ' 2>/dev/null || true)
    if [ -z "$parsed" ]; then
        REL_ERR="Could not parse release metadata (${api_url})."
        return 1
    fi

    local t="" u="" d=""
    {
        IFS= read -r t || true
        IFS= read -r u || true
        IFS= read -r d || true
    } <<< "$parsed"
    if [ -z "$t" ] || [ -z "$u" ]; then
        REL_ERR="No macOS zip found in release ${t:-?}."
        return 1
    fi
    case "$u" in
        https://*) ;;
        *)
            REL_ERR="Release ${t} has a non-HTTPS download URL; refusing to install."
            return 1 ;;
    esac
    d=$(printf '%s' "$d" | tr 'A-Z' 'a-z')
    case "$d" in
        *[!0-9a-f]*|'')
            REL_ERR="Release ${t} is missing a valid SHA-256 digest; refusing to install."
            return 1 ;;
    esac
    if [ "${#d}" -ne 64 ]; then
        REL_ERR="Release ${t} has an invalid SHA-256 digest; refusing to install."
        return 1
    fi
    REL_TAG="$t"
    REL_URL="$u"
    REL_DIGEST="$d"
    REL_ERR=""
    return 0
}

# Downloads $1 to $2 and checks its SHA-256 against $3.
# Returns 0 on success, 1 on download error, 2 on checksum mismatch (sets DL_ACTUAL).
download_and_verify() {
    local dl_url="$1" dest="$2" expected="$3" actual=""
    rm -f "$dest"
    curl -fL --proto '=https' --proto-redir '=https' --connect-timeout 15 --retry 2 --retry-delay 2 --progress-bar -o "$dest" "$dl_url" || return 1
    actual=$(shasum -a 256 "$dest" | cut -d' ' -f1 | tr 'A-Z' 'a-z')
    if [ "$actual" != "$expected" ]; then
        DL_ACTUAL="$actual"
        return 2
    fi
    return 0
}

# Everything runs inside main, so a partially downloaded script never executes.
main() {
    [ "$(uname -s)" = "Darwin" ] || fail "TinyRecorder only runs on macOS."
    local os_ver os_major os_minor
    os_ver=$(sw_vers -productVersion)
    os_major=$(printf '%s' "$os_ver" | cut -d. -f1)
    os_minor=$(printf '%s' "$os_ver" | cut -s -d. -f2)
    os_minor=${os_minor:-0}
    if [ "$os_major" -lt 12 ] || { [ "$os_major" -eq 12 ] && [ "$os_minor" -lt 3 ]; }; then
        fail "TinyRecorder requires macOS 12.3 or later (found ${os_ver})."
    fi

    local primary_api="${DL_BASE}/latest.json"
    local fallback_api="https://api.github.com/repos/${REPO}/releases/latest"
    if [ -n "${TINYRECORDER_VERSION:-}" ]; then
        local req_ver="${TINYRECORDER_VERSION#v}"
        if ! [[ "$req_ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            fail "Invalid TINYRECORDER_VERSION '${TINYRECORDER_VERSION}' (expected X.Y.Z, e.g. 1.8.43)."
        fi
        primary_api="${DL_BASE}/releases/v${req_ver}.json"
        fallback_api="https://api.github.com/repos/${REPO}/releases/tags/v${req_ver}"
    fi

    say "Looking up the release…"
    if ! resolve_release "$primary_api"; then
        resolve_release "$fallback_api" "Accept: application/vnd.github+json" \
            || fail "${REL_ERR:-Could not fetch release metadata (${primary_api} or ${fallback_api}).}"
    fi
    local tag="$REL_TAG" url="$REL_URL" digest="$REL_DIGEST"

    TMP_DIR=$(mktemp -d)

    say "Downloading TinyRecorder ${tag}…"
    local gh_zip_url="https://github.com/${REPO}/releases/download/${tag}/TinyRecorder_${tag}_macOS.zip"
    local dl_rc=0
    DL_ACTUAL=""
    download_and_verify "$url" "$TMP_DIR/TinyRecorder.zip" "$digest" || dl_rc=$?
    if [ "$dl_rc" -ne 0 ] && [ "$url" != "$gh_zip_url" ]; then
        say "Direct download failed; falling back to GitHub…"
        dl_rc=0
        DL_ACTUAL=""
        download_and_verify "$gh_zip_url" "$TMP_DIR/TinyRecorder.zip" "$digest" || dl_rc=$?
    fi
    if [ "$dl_rc" -eq 2 ]; then
        fail "Checksum mismatch (expected ${digest}, got ${DL_ACTUAL})."
    elif [ "$dl_rc" -ne 0 ]; then
        fail "Download failed."
    fi
    say "Checksum OK."

    ditto -x -k "$TMP_DIR/TinyRecorder.zip" "$TMP_DIR/unzipped" || fail "Could not unpack the download."
    local app="$TMP_DIR/unzipped/${APP_NAME}"
    [ -d "$app" ] || fail "${APP_NAME} not found in the download."
    # Verify the cryptographic seal on disk (succeeds for self-signed builds; fails on corruption).
    codesign --verify --deep --strict "$app" >/dev/null 2>&1 \
        || fail "Code signature verification failed; refusing to install."
    [ "$(defaults read "$app/Contents/Info.plist" CFBundleIdentifier)" = "$BUNDLE_ID" ] \
        || fail "Unexpected bundle identifier."

    # Quit a running copy belonging to the current user so it can be replaced.
    local uid
    uid=$(id -u)
    if pgrep -u "$uid" -xq TinyRecorder; then
        say "Quitting the running TinyRecorder…"
        "$OSASCRIPT" -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
        local i
        for i in $(seq 1 20); do pgrep -u "$uid" -xq TinyRecorder || break; sleep 0.5; done
        pgrep -u "$uid" -xq TinyRecorder && fail "TinyRecorder is still running (recording?). Quit it and try again."
    fi

    # /Applications is writable for admin users; otherwise ask for sudo.
    local sudo=""
    [ -w "$DEST_DIR" ] || sudo="sudo"
    [ -e "$DEST_DIR/$APP_NAME" ] && [ ! -w "$DEST_DIR/$APP_NAME" ] && sudo="sudo"
    [ -n "$sudo" ] && say "Administrator password needed to write to ${DEST_DIR}."

    say "Installing to ${DEST_DIR}…"
    local stage="$DEST_DIR/.${APP_NAME}.new.$$"
    local backup="$DEST_DIR/.${APP_NAME}.old.$$"
    STAGE_DIR="$stage"
    STAGE_SUDO="${sudo:+sudo -n}"
    $sudo rm -rf "$stage" "$backup" || true
    if ! $sudo ditto "$app" "$stage"; then
        $sudo rm -rf "$stage" || true
        STAGE_DIR=""
        fail "Could not copy ${APP_NAME} to ${DEST_DIR}."
    fi
    # curl downloads aren't quarantined, but clear it anyway in case the zip was.
    $sudo xattr -dr com.apple.quarantine "$stage" 2>/dev/null || true
    if [ -e "$DEST_DIR/$APP_NAME" ]; then
        BACKUP_DIR="$backup"
        $sudo mv "$DEST_DIR/$APP_NAME" "$backup"
    fi
    if ! $sudo mv "$stage" "$DEST_DIR/$APP_NAME"; then
        [ -e "$backup" ] && $sudo mv "$backup" "$DEST_DIR/$APP_NAME" || true
        BACKUP_DIR=""
        $sudo rm -rf "$stage" || true
        STAGE_DIR=""
        fail "Could not install ${APP_NAME} into ${DEST_DIR}."
    fi
    STAGE_DIR=""
    BACKUP_DIR=""
    $sudo rm -rf "$backup" || true

    link_cli

    say "TinyRecorder ${tag} installed. Future updates: TinyRecorder → Check for Updates…"
    if [ -z "${TINYRECORDER_NO_OPEN:-}" ]; then
        open "$DEST_DIR/$APP_NAME"
    fi
}

# Links the `tinyrecorder` command into /usr/local/bin when that needs no password,
# otherwise says how to do it. Never replaces a file or foreign symlink that isn't ours.
link_cli() {
    local cli="$DEST_DIR/$APP_NAME/Contents/Resources/tinyrecorder"
    local link="/usr/local/bin/tinyrecorder"
    [ -x "$cli" ] || return 0
    local existing_cmd=""
    existing_cmd=$(command -v tinyrecorder 2>/dev/null || true)
    if [ -n "$existing_cmd" ] && [ -L "$existing_cmd" ] && [ "$(readlink "$existing_cmd" 2>/dev/null || true)" = "$cli" ]; then
        say "Command-line tool: tinyrecorder (run 'tinyrecorder help')."
        return 0
    fi
    local target="" is_ours=0
    if [ -L "$link" ]; then
        target="$(readlink "$link" 2>/dev/null || true)"
        if [ "$target" = "$cli" ]; then
            say "Command-line tool: tinyrecorder (run 'tinyrecorder help')."
            return 0
        fi
        case "$target" in
            */TinyRecorder.app/Contents/Resources/tinyrecorder|*/QuickRecorder.app/Contents/Resources/tinyrecorder) is_ours=1 ;;
        esac
    fi
    if [ "$is_ours" -eq 1 ] || { [ ! -e "$link" ] && [ ! -L "$link" ]; }; then
        if [ -d /usr/local/bin ] && [ -w /usr/local/bin ]; then
            ln -sfn "$cli" "$link" && { say "Command-line tool: tinyrecorder (run 'tinyrecorder help')."; return 0; }
        fi
        say "Command-line tool (optional): sudo mkdir -p /usr/local/bin && sudo ln -sfn \"$cli\" $link"
    else
        say "Command-line tool: ${link} already exists and was left untouched; run \"$cli\" directly or remove ${link} first."
    fi
}

main "$@"
