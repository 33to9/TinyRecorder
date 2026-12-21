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

rc=0; run_cli frames "$DUMMY_MP4" --every 9999999 >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "cli frames --every overflow rejected"; else fail "cli frames --every overflow exited $rc"; fi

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

echo "== Summary: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
