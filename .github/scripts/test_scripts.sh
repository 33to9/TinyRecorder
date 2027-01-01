#!/bin/bash
# Smoke tests for TinyRecorder's shell tooling (tinyrecorder CLI, install.sh) and repo checks.
# Runs on both macOS (Bash 3.2) and Linux (with shopt -s compat32).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLI="$REPO_ROOT/TinyRecorder/Supports/tinyrecorder"
INSTALLER="$REPO_ROOT/install.sh"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1" >&2; }

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/tinyrecorder-test.XXXXXX")"
trap 'rm -rf "${TMP_DIR:-}"' EXIT

echo "== 1. Shell syntax checks =="
if bash -n "$CLI"; then pass "tinyrecorder syntax"; else fail "tinyrecorder syntax"; fi
if bash -n "$INSTALLER"; then pass "install.sh syntax"; else fail "install.sh syntax"; fi

echo "== 2. install.sh safety invariants =="
if grep -q '^TMP_DIR=""' "$INSTALLER" && grep -q '^trap cleanup EXIT$' "$INSTALLER"; then
  pass "install.sh global TMP_DIR and EXIT trap"
else
  fail "install.sh missing global TMP_DIR or EXIT trap"
fi
if bash -c '
  set -euo pipefail
  TMP_DIR=""
  eval "$(grep "^cleanup()" "$1")"
  trap cleanup EXIT
  TMP_DIR=$(mktemp -d)
  test -d "$TMP_DIR"
' _ "$INSTALLER"; then
  pass "install.sh EXIT cleanup runs cleanly under set -u"
else
  fail "install.sh EXIT cleanup failed under set -u"
fi
if grep -q 'codesign --verify --deep --strict' "$INSTALLER" && ! grep -E 'codesign --verify.*\|\|' "$INSTALLER" | grep -q 'echo'; then
  pass "install.sh strict codesign verification"
else
  fail "install.sh codesign verification weakened"
fi
if grep -q 'missing a valid SHA-256 digest' "$INSTALLER" && grep -q 'Checksum mismatch' "$INSTALLER"; then
  pass "install.sh mandatory SHA-256 verification"
else
  fail "install.sh mandatory SHA-256 verification missing"
fi

# Mocked execution tests for install.sh (metadata parsing, fallback, validation, checksum)
INST_SHIM="$TMP_DIR/inst-bin"
mkdir -p "$INST_SHIM"
cat > "$INST_SHIM/uname" <<'SHIM'
#!/bin/sh
echo Darwin
SHIM
cat > "$INST_SHIM/sw_vers" <<'SHIM'
#!/bin/sh
echo "15.2"
SHIM
# Portable SHA-256 shim matching macOS `shasum -a 256 <file>`
cat > "$INST_SHIM/shasum" <<'SHIM'
#!/bin/sh
python3 -I - "$3" <<'PY'
import hashlib, sys
h = hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest()
print(f"{h}  {sys.argv[1]}")
PY
SHIM
# Mock JXA JSON parser using the same logic as install.sh's osascript -l JavaScript snippet
cat > "$INST_SHIM/osascript" <<'SHIM'
#!/bin/sh
if [ "${1:-}" = "-l" ] && [ "${2:-}" = "JavaScript" ]; then
  python3 -I -c '
import json, re, sys
raw = sys.stdin.read()
rel = json.loads(raw)
if not isinstance(rel, dict):
    sys.exit(1)
tag = rel.get("tag_name") if isinstance(rel.get("tag_name"), str) else ""
url, digest = "", ""
z = rel.get("zip")
if isinstance(z, dict) and isinstance(z.get("url"), str):
    url = z["url"]
    digest = z.get("sha256") if isinstance(z.get("sha256"), str) else ""
else:
    assets = rel.get("assets")
    if isinstance(assets, list):
        for a in assets:
            if isinstance(a, dict) and isinstance(a.get("name"), str) and re.search(r"_macOS\.zip$", a["name"]):
                url = a.get("browser_download_url") if isinstance(a.get("browser_download_url"), str) else ""
                d = a.get("digest")
                digest = d[7:] if isinstance(d, str) and d.startswith("sha256:") else ""
                break
print("\n".join([tag, url, digest]))
'
  exit $?
fi
exit 0
SHIM
# Mock ditto to stop right after checksum succeeds so we never touch /Applications
cat > "$INST_SHIM/ditto" <<'SHIM'
#!/bin/sh
echo "MOCK_DITTO_REACHED"
exit 42
SHIM
cat > "$INST_SHIM/curl" <<'SHIM'
#!/bin/bash
out=""
url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -H|--proto|--proto-redir|--connect-timeout|--max-time|--retry|--retry-delay) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
echo "$url" >> "$MOCK_CURL_LOG"
case "${MOCK_INSTALL_CASE:-}" in
  html_primary)
    case "$url" in
      https://dl.tinyrecorder.app/latest.json)
        echo "<html><body>502 Bad Gateway</body></html>"
        exit 0 ;;
      https://api.github.com/repos/33to9/TinyRecorder/releases/latest)
        printf '{"tag_name":"v1.8.43","assets":[{"name":"TinyRecorder_v1.8.43_macOS.zip","browser_download_url":"https://github.com/33to9/TinyRecorder/releases/download/v1.8.43/TinyRecorder_v1.8.43_macOS.zip","digest":"sha256:%s"}]}' "$MOCK_GOOD_SHA_UPPER"
        exit 0 ;;
      https://github.com/*_macOS.zip)
        cp "$MOCK_GOOD_ZIP" "$out"
        exit 0 ;;
    esac ;;
  zip_fallback)
    case "$url" in
      https://dl.tinyrecorder.app/latest.json)
        printf '{"tag_name":"v1.8.43","zip":{"url":"https://dl.tinyrecorder.app/TinyRecorder_v1.8.43_macOS.zip","sha256":"%s"}}' "$MOCK_GOOD_SHA"
        exit 0 ;;
      https://dl.tinyrecorder.app/*_macOS.zip)
        exit 22 ;;
      https://github.com/*_macOS.zip)
        cp "$MOCK_GOOD_ZIP" "$out"
        exit 0 ;;
    esac ;;
  bad_checksum)
    case "$url" in
      https://dl.tinyrecorder.app/latest.json)
        printf '{"tag_name":"v1.8.43","zip":{"url":"https://dl.tinyrecorder.app/TinyRecorder_v1.8.43_macOS.zip","sha256":"%s"}}' "$MOCK_GOOD_SHA"
        exit 0 ;;
      *_macOS.zip)
        printf 'corrupted-payload' > "$out"
        exit 0 ;;
    esac ;;
  missing_sha)
    case "$url" in
      https://dl.tinyrecorder.app/latest.json)
        printf '{"tag_name":"v1.8.43","zip":{"url":"https://dl.tinyrecorder.app/TinyRecorder_v1.8.43_macOS.zip","sha256":""}}'
        exit 0 ;;
      https://api.github.com/*)
        printf '{"tag_name":"v1.8.43","assets":[{"name":"TinyRecorder_v1.8.43_macOS.zip","browser_download_url":"https://github.com/33to9/TinyRecorder/releases/download/v1.8.43/TinyRecorder_v1.8.43_macOS.zip"}]}'
        exit 0 ;;
    esac ;;
esac
exit 1
SHIM
chmod +x "$INST_SHIM"/*

MOCK_GOOD_ZIP="$TMP_DIR/good.zip"
printf 'valid-zip-fixture' > "$MOCK_GOOD_ZIP"
MOCK_GOOD_SHA=$(python3 -I -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$MOCK_GOOD_ZIP")
MOCK_GOOD_SHA_UPPER=$(printf '%s' "$MOCK_GOOD_SHA" | tr 'a-f' 'A-F')

run_installer() {
  local case_name="$1"; shift
  MOCK_CURL_LOG="$TMP_DIR/curl-${case_name}.log"
  : > "$MOCK_CURL_LOG"
  PATH="$INST_SHIM:$PATH" TR_OSASCRIPT="$INST_SHIM/osascript" \
    MOCK_INSTALL_CASE="$case_name" MOCK_CURL_LOG="$MOCK_CURL_LOG" \
    MOCK_GOOD_ZIP="$MOCK_GOOD_ZIP" MOCK_GOOD_SHA="$MOCK_GOOD_SHA" MOCK_GOOD_SHA_UPPER="$MOCK_GOOD_SHA_UPPER" \
    "$@" bash "$INSTALLER"
}

rc=0; out=$(run_installer bad_ver env TINYRECORDER_VERSION="../etc" 2>&1) || rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'Invalid TINYRECORDER_VERSION'; then
  pass "install.sh rejects invalid TINYRECORDER_VERSION"
else
  fail "install.sh invalid TINYRECORDER_VERSION gave rc=$rc out=$out"
fi

rc=0; out=$(run_installer html_primary env 2>&1) || rc=$?
if printf '%s' "$out" | grep -q 'Checksum OK.' && printf '%s' "$out" | grep -q 'MOCK_DITTO_REACHED' && grep -q 'api.github.com' "$TMP_DIR/curl-html_primary.log"; then
  pass "install.sh falls back to GitHub on malformed HTML primary + uppercase digest"
else
  fail "install.sh html_primary fallback failed (rc=$rc out=$out)"
fi

rc=0; out=$(run_installer zip_fallback env 2>&1) || rc=$?
if printf '%s' "$out" | grep -q 'falling back to GitHub' && printf '%s' "$out" | grep -q 'Checksum OK.' && printf '%s' "$out" | grep -q 'MOCK_DITTO_REACHED'; then
  pass "install.sh falls back to GitHub ZIP when direct download fails"
else
  fail "install.sh zip_fallback failed (rc=$rc out=$out)"
fi

rc=0; out=$(run_installer bad_checksum env 2>&1) || rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'Checksum mismatch'; then
  pass "install.sh rejects mismatched SHA-256"
else
  fail "install.sh bad_checksum gave rc=$rc out=$out"
fi

rc=0; out=$(run_installer missing_sha env 2>&1) || rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'missing a valid SHA-256 digest'; then
  pass "install.sh rejects missing SHA-256 across both sources"
else
  fail "install.sh missing_sha gave rc=$rc out=$out"
fi

# On macOS (real CI runner), also exercise install.sh with the real /usr/bin/osascript JXA parser
if [ "$(uname -s)" = "Darwin" ] && [ -x /usr/bin/osascript ]; then
  MOCK_CURL_LOG="$TMP_DIR/curl-real-jxa.log"
  : > "$MOCK_CURL_LOG"
  rc=0
  out=$(PATH="$INST_SHIM:$PATH" MOCK_INSTALL_CASE="html_primary" MOCK_CURL_LOG="$MOCK_CURL_LOG" \
    MOCK_GOOD_ZIP="$MOCK_GOOD_ZIP" MOCK_GOOD_SHA="$MOCK_GOOD_SHA" MOCK_GOOD_SHA_UPPER="$MOCK_GOOD_SHA_UPPER" \
    bash "$INSTALLER" 2>&1) || rc=$?
  if printf '%s' "$out" | grep -q 'Checksum OK.' && printf '%s' "$out" | grep -q 'MOCK_DITTO_REACHED'; then
    pass "install.sh real macOS JXA parser + HTML fallback"
  else
    fail "install.sh real macOS JXA parser failed (rc=$rc out=$out)"
  fi
fi

echo "== 3. Bash 3.2 json_str escaping =="
if bash -c '
  if [ "${BASH_VERSINFO[0]:-3}" -ge 4 ]; then shopt -s compat32; fi
  eval "$(awk "/^json_str\(\)/,/^}/" "$1")"
  got1=$(json_str "a\\b\"c	d
e")
  got2=$(json_str "中文/日本語/Ümlaut")
  got3=$(json_str "$(printf "a\x01\x08\x0c\r\nb")")
  python3 -I - "$got1" "$got2" "$got3" <<"PY"
import json, sys
assert json.loads(sys.argv[1]) == "a\\b\"c\td\ne", repr(sys.argv[1])
assert json.loads(sys.argv[2]) == "中文/日本語/Ümlaut", repr(sys.argv[2])
assert json.loads(sys.argv[3]) == "a\x01\b\f\r\nb", repr(sys.argv[3])
PY
' _ "$CLI"; then
  pass "json_str compat32/3.2 escaping"
else
  fail "json_str compat32/3.2 escaping"
fi

echo "== 4. CLI argument parsing & JSON formatting (mocked osascript) =="
SHIM_DIR="$TMP_DIR/bin"
mkdir -p "$SHIM_DIR"

# Mock uname -> Darwin so tests run identically on Linux and macOS
cat > "$SHIM_DIR/uname" <<'SHIM'
#!/bin/sh
echo Darwin
SHIM
chmod +x "$SHIM_DIR/uname"

# Mock osascript -> records script + argv and responds deterministically
MOCK_LOG="$TMP_DIR/osascript.log"
cat > "$SHIM_DIR/osascript" <<'SHIM'
#!/bin/bash
if [ "${1:-}" = "-e" ]; then
  expr="${2:-}"
  case "$expr" in
    *"is running"*) echo "true"; exit 0 ;;
    *"to diagnose"*)
      if [ "${MOCK_DOCTOR_FAIL:-0}" = "1" ]; then
        printf 'execution error: line 1\nline 2\twith tab (-10000)\n' >&2
        exit 1
      fi
      printf 'check\tok\tapp\t1.8.39 at /Applications/TinyRecorder.app\n'
      printf 'setting\tinfo\tformat\tmp4\n'
      printf 'setting\tinfo\tfps\t60\n'
      printf 'setting\tinfo\tcodec\th264\n'
      exit 0 ;;
  esac
  exit 0
fi
script="$(cat)"
shift # drop "-"
printf 'SCRIPT: %s\nARGS: %s\n' "$script" "$*" > "$MOCK_LOG"
case "$script" in
  *"to diagnose"*)
    printf 'check\tok\tapp\t1.8.39 at /Applications/TinyRecorder.app\n'
    printf 'setting\tinfo\tformat\tmp4\n'
    printf 'setting\tinfo\tfps\t60\n'
    printf 'setting\tinfo\tcodec\th264\n'
    ;;
  *"to take screenshot"*)
    echo "/tmp/shot.png"
    ;;
  *"to extract frames"*)
    echo '["/tmp/frames/sheet.png"]'
    ;;
  *)
    echo ""
    ;;
esac
SHIM
chmod +x "$SHIM_DIR/osascript"

run_cli() {
  PATH="$SHIM_DIR:$PATH" MOCK_LOG="$MOCK_LOG" bash "$CLI" "$@"
}

if run_cli help >/dev/null 2>&1; then pass "cli help exits 0"; else fail "cli help exits 0"; fi

rc=0; run_cli bogus-cmd >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli unknown command exits 2"; else fail "cli unknown command exited $rc (expected 2)"; fi

rc=0; run_cli record screen 1 --duration 00 >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli --duration 00 rejected"; else fail "cli --duration 00 exited $rc (expected 2)"; fi

rc=0; run_cli config --bogus >/dev/null 2>&1 || rc=$?
err=$(run_cli config --bogus 2>&1 || true)
if [ "$rc" -eq 2 ] && printf '%s' "$err" | grep -q 'unknown config option'; then
  pass "cli config --bogus reports unknown option"
else
  fail "cli config --bogus gave rc=$rc err=$err"
fi

rc=0; run_cli config --fps 60 --fps 30 >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli config duplicate flag rejected"; else fail "cli config duplicate flag exited $rc"; fi

if run_cli config --format MP4 >/dev/null 2>&1 && grep -q 'ARGS: mp4' "$MOCK_LOG"; then
  pass "cli config --format MP4 normalized to mp4"
else
  fail "cli config --format MP4 normalization failed"
fi

cfg_json=$(run_cli config --show --json)
if python3 -I - "$cfg_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert isinstance(d, dict), type(d)
assert d == {"format": "mp4", "fps": "60", "codec": "h264"}, d
PY
then
  pass "cli config --show --json returns settings object"
else
  fail "cli config --show --json invalid: $cfg_json"
fi

if run_cli screenshot --output /tmp/shot.png >/dev/null 2>&1 && grep -q 'to take screenshot saving to' "$MOCK_LOG"; then
  pass "cli screenshot --output without target works"
else
  fail "cli screenshot --output without target failed"
fi

if run_cli record window --no-wait -- "- My Window" >/dev/null 2>&1 && grep -q 'ARGS: - My Window' "$MOCK_LOG"; then
  pass "cli record window supports -- for leading-dash titles"
else
  fail "cli record window -- failed"
fi

DUMMY_MP4="$TMP_DIR/demo.mp4"
: > "$DUMMY_MP4"
if run_cli frames --sheet --json "$DUMMY_MP4" >/dev/null 2>&1 && grep -q 'contact sheet true' "$MOCK_LOG"; then
  pass "cli frames accepts flags before FILE"
else
  fail "cli frames flags-before-FILE failed"
fi

rc=0; run_cli frames "$DUMMY_MP4" --every 600000 >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli frames --every AppleScript int overflow rejected"; else fail "cli frames --every overflow exited $rc"; fi

rc=0; run_cli record screen 1 --countdown 100 --no-wait >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli record --countdown > 99 rejected"; else fail "cli record --countdown 100 exited $rc"; fi

if run_cli record audio --countdown 3 --no-wait >/dev/null 2>&1 \
  && grep -q 'record system audio countdown ((item 1 of argv) as integer)' "$MOCK_LOG" \
  && grep -q 'ARGS: 3' "$MOCK_LOG"; then
  pass "cli record audio forwards --countdown to AppleScript"
else
  fail "cli record audio --countdown not forwarded"
fi

if run_cli record window --no-wait -- --json >/dev/null 2>&1 && grep -q 'ARGS: --json' "$MOCK_LOG"; then
  pass "cli preserves literal --json after --"
else
  fail "cli stripped --json after --"
fi

if run_cli screenshot --output "~literal.png" >/dev/null 2>&1 && grep -q "ARGS: $PWD/~literal.png" "$MOCK_LOG"; then
  pass "cli abs_path treats ~literal.png as relative"
else
  fail "cli abs_path mishandled ~literal.png"
fi

if run_cli screenshot --output "~/shot.png" >/dev/null 2>&1 && grep -q "ARGS: ~/shot.png" "$MOCK_LOG"; then
  pass "cli abs_path preserves literal ~/shot.png"
else
  fail "cli abs_path corrupted literal ~/shot.png"
fi

doc_json=$(MOCK_DOCTOR_FAIL=1 run_cli doctor --json || true)
if python3 -I - "$doc_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["ok"] is False and isinstance(d["checks"], list) and len(d["checks"]) >= 4, d
PY
then
  pass "cli doctor --json sanitizes multiline error output"
else
  fail "cli doctor --json failed: $doc_json"
fi

skill_out=$(run_cli skill)
skill_show_out=$(run_cli skill show)
if printf '%s\n' "$skill_out" | grep -q "tinyrecorder frames" \
  && printf '%s\n' "$skill_show_out" | grep -q -- "--quiet" \
  && ! printf '%s\n' "$skill_out" | grep -q -- "--no-wait"; then
  pass "cli skill and skill show print AI agent guide"
else
  fail "cli skill output missing expected guidance or recommends --no-wait"
fi

skill_json=$(run_cli skill show --json)
if python3 -I - "$skill_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert isinstance(d.get("command"), str) and d["command"].endswith("/tinyrecorder"), d
assert "tinyrecorder doctor --json" in d.get("skill", ""), d
PY
then
  pass "cli skill --json returns command path and skill guide"
else
  fail "cli skill --json invalid: $skill_json"
fi

rc=0; run_cli skill bogus >/dev/null 2>&1 || rc=$?
rc2=0; run_cli skill show extra >/dev/null 2>&1 || rc2=$?
if [ "$rc" -eq 2 ] && [ "$rc2" -eq 2 ]; then
  pass "cli skill invalid args exit 2"
else
  fail "cli skill invalid args exited $rc / $rc2"
fi

zsh_out=$(run_cli completion zsh)
if printf '%s\n' "$zsh_out" | grep -q '^#compdef tinyrecorder$' \
  && ! printf '%s\n' "$zsh_out" | grep -q "screenshot_targets=.*'app'"; then
  if command -v zsh >/dev/null 2>&1; then
    if printf '%s\n' "$zsh_out" | zsh -n; then
      pass "cli completion zsh emits valid zsh compdef script"
    else
      fail "cli completion zsh failed zsh -n"
    fi
  else
    pass "cli completion zsh emits compdef script"
  fi
else
  fail "cli completion zsh invalid"
fi

bash_out=$(run_cli completion bash)
if printf '%s\n' "$bash_out" | bash -n && bash -c '
  shopt -s compat32 2>/dev/null || true
  eval "$1"
  COMP_WORDS=(tinyrecorder screenshot ""); COMP_CWORD=2; _tinyrecorder_completions
  for w in "${COMPREPLY[@]}"; do [ "$w" != "app" ] || exit 11; done
  COMP_WORDS=(tinyrecorder screenshot "--"); COMP_CWORD=2; _tinyrecorder_completions
  printf "%s\n" "${COMPREPLY[@]}" | grep -qx -- "--output" || exit 12
  COMP_WORDS=(tinyrecorder record audio --mic ""); COMP_CWORD=4; _tinyrecorder_completions
  for w in "${COMPREPLY[@]}"; do [ "$w" != "on" ] && [ "$w" != "off" ] || exit 13; done
  COMP_WORDS=(tinyrecorder config --mic ""); COMP_CWORD=3; _tinyrecorder_completions
  printf "%s\n" "${COMPREPLY[@]}" | grep -qx "on" || exit 14
  COMP_WORDS=(tinyrecorder frames --every ""); COMP_CWORD=3; _tinyrecorder_completions
  [ "${#COMPREPLY[@]}" -eq 0 ] || exit 15
  COMP_WORDS=(tinyrecorder record window --id ""); COMP_CWORD=4; _tinyrecorder_completions
  [ "${#COMPREPLY[@]}" -eq 0 ] || exit 16
  COMP_WORDS=(tinyrecorder list windows --app ""); COMP_CWORD=4; _tinyrecorder_completions
  [ "${#COMPREPLY[@]}" -eq 0 ] || exit 17
  COMP_WORDS=(tinyrecorder skill show ""); COMP_CWORD=3; _tinyrecorder_completions
  for w in "${COMPREPLY[@]}"; do [ "$w" != "show" ] || exit 18; done
  printf "%s\n" "${COMPREPLY[@]}" | grep -qx -- "--json" || exit 19
' _ "$bash_out"; then
  pass "cli completion bash emits valid bash syntax and accurate replies"
else
  fail "cli completion bash syntax or reply assertion failed"
fi

rc=0; run_cli completion fish >/dev/null 2>&1 || rc=$?
rc2=0; run_cli completion >/dev/null 2>&1 || rc2=$?
rc3=0; run_cli completion zsh bash >/dev/null 2>&1 || rc3=$?
rc4=0; run_cli completion zsh --json >/dev/null 2>&1 || rc4=$?
rc5=0; run_cli version extra >/dev/null 2>&1 || rc5=$?
if [ "$rc" -eq 2 ] && [ "$rc2" -eq 2 ] && [ "$rc3" -eq 2 ] && [ "$rc4" -eq 2 ] && [ "$rc5" -eq 2 ]; then
  pass "cli completion/version invalid args exit 2"
else
  fail "cli completion/version invalid args exited $rc / $rc2 / $rc3 / $rc4 / $rc5"
fi

echo "== 5. Static localization & hardcoded string checks =="
if perl "$REPO_ROOT/.github/scripts/check_hardcoded_strings.pl" "$REPO_ROOT/TinyRecorder" >/dev/null; then
  pass "no hardcoded CJK in Swift"
else
  fail "hardcoded CJK found in Swift"
fi
if python3 -I "$REPO_ROOT/.github/scripts/check_l10n_keys.py" "$REPO_ROOT" >/dev/null; then
  pass "7-locale Localizable/InfoPlist aligned"
else
  fail "localization key check failed"
fi

if python3 -B - "$REPO_ROOT/.github/scripts" <<'PY'
import http.client
import io
import json
import sys
import urllib.error
from unittest.mock import patch

sys.path.insert(0, sys.argv[1])
import prune_r2_releases as pr

keys = [
    "appcast.xml",
    "install.sh",
    "latest.json",
    "other-file.txt",
    "TinyRecorder_v1.8.9.dmg",
    "TinyRecorder_v1.8.9_macOS.zip",
    "releases/v1.8.9.json",
    "TinyRecorder_v1.8.10.dmg",
    "TinyRecorder_v1.8.10_macOS.zip",
    "releases/v1.8.10.json",
    "TinyRecorder_v1.8.11.dmg",
    "TinyRecorder_v1.8.11_macOS.zip",
    "releases/v1.8.11.json",
    "TinyRecorder_v1.8.12.dmg",
    "TinyRecorder_v1.8.12_macOS.zip",
    "releases/v1.8.12.json",
    "TinyRecorder_v1.8.13.dmg",
    "TinyRecorder_v1.8.13_macOS.zip",
    "releases/v1.8.13.json",
    "TinyRecorder_v1.8.14.dmg",
    "TinyRecorder_v1.8.14_macOS.zip",
    "releases/v1.8.14.json",
    "TinyRecorder_v1.10.0.dmg",
    "TinyRecorder_v1.10.0_macOS.zip",
    "releases/v1.10.0.json",
]
kept, to_del = pr.select_keys_to_prune(keys, keep=5, current_version="1.10.0")
assert kept == ["1.10.0", "1.8.14", "1.8.13", "1.8.12", "1.8.11"], kept
assert to_del == sorted([
    "TinyRecorder_v1.8.9.dmg", "TinyRecorder_v1.8.9_macOS.zip", "releases/v1.8.9.json",
    "TinyRecorder_v1.8.10.dmg", "TinyRecorder_v1.8.10_macOS.zip", "releases/v1.8.10.json",
]), to_del
# Un-uploaded current_version does not evict an extra existing version
kept_pre, to_del_pre = pr.select_keys_to_prune(keys, keep=5, current_version="1.10.1")
assert kept_pre == ["1.10.1", "1.10.0", "1.8.14", "1.8.13", "1.8.12", "1.8.11"], kept_pre
assert to_del_pre == to_del, to_del_pre
# Root / unknown files are never touched, and current_version is always protected even if older
kept2, to_del2 = pr.select_keys_to_prune(keys, keep=2, current_version="v1.8.9")
assert kept2 == ["1.10.0", "1.8.14", "1.8.9"], kept2
assert "TinyRecorder_v1.8.9.dmg" not in to_del2
assert "appcast.xml" not in to_del2 and "other-file.txt" not in to_del2

class FakeResp:
    def __init__(self, body: str):
        self._body = body.encode("utf-8")
    def read(self):
        return self._body
    def __enter__(self):
        return self
    def __exit__(self, *a):
        return False

# Mocked pagination & truncation failure check
pages = [
    {"success": True, "result": [{"key": "TinyRecorder_v1.8.1.dmg", "size": 10}], "result_info": {"is_truncated": True, "cursor": "c1"}},
    {"success": True, "result": [{"key": "TinyRecorder_v1.8.2.dmg", "size": None}], "result_info": {"is_truncated": False}},
]
with patch("urllib.request.urlopen", side_effect=[FakeResp(json.dumps(p)) for p in pages]):
    got = pr.list_objects("acct", "bkt", "tok")
    assert [o["key"] for o in got] == ["TinyRecorder_v1.8.1.dmg", "TinyRecorder_v1.8.2.dmg"], got

bad_page = {"success": True, "result": [{"key": "TinyRecorder_v1.8.1.dmg", "size": 10}], "result_info": {"is_truncated": True}}
with patch("urllib.request.urlopen", return_value=FakeResp(json.dumps(bad_page))):
    try:
        pr.list_objects("acct", "bkt", "tok")
        raise AssertionError("expected RuntimeError on truncated page without cursor")
    except RuntimeError as exc:
        assert "cursor" in str(exc)

# Mocked retry on transient HTTPException and idempotent 404 on DELETE + slash preservation
seen_urls = []
def flaky_open(req, timeout=30):
    seen_urls.append((req.get_method(), req.full_url))
    if len(seen_urls) == 1:
        raise http.client.RemoteDisconnected("peer reset")
    raise urllib.error.HTTPError(req.full_url, 404, "Not Found", {}, io.BytesIO(b"{}"))

with patch("time.sleep", lambda _: None), patch("urllib.request.urlopen", side_effect=flaky_open):
    res = pr.delete_object("acct", "bkt", "releases/v1.8.9.json", "tok")
    assert res.get("already_deleted") is True
    assert seen_urls[0][1].endswith("/objects/releases/v1.8.9.json"), seen_urls[0]
PY
then
  pass "prune_r2_releases semver retention, pagination, retry & 404 invariants"
else
  fail "prune_r2_releases unit test failed"
fi

if python3 -I "$REPO_ROOT/.github/scripts/check_swift_hygiene.py" "$REPO_ROOT" >/dev/null 2>&1; then
  pass "Swift static hygiene invariants"
else
  fail "Swift static hygiene check failed"
fi

echo "== Summary: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
