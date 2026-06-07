#!/usr/bin/env bash
# Minimal repro for the electron-builder macOS "zip" framework-symlink regression.
#
# Builds the macOS `zip` target with two electron-builder versions, extracts the
# zip the way Squirrel.Mac does (ditto), and checks whether the Electron
# Framework's `Versions/Current` symlink survived. A dereferenced symlink makes
# codesign report "bundle format is ambiguous (could be app or framework)" and
# breaks auto-update signature validation.
#
# Usage:  ./repro.sh            # tests 26.14.0 (good) then 26.15.0 (bad)
#         ./repro.sh 26.15.1    # test specific versions
set -uo pipefail

VERSIONS=("$@")
[ ${#VERSIONS[@]} -eq 0 ] && VERSIONS=("26.14.0" "26.15.0")

command -v ditto >/dev/null || { echo "macOS only (needs ditto/codesign)"; exit 1; }

test_version () {
  local V="$1"
  echo
  echo "================= electron-builder@${V} ================="
  rm -rf dist
  npx -y "electron-builder@${V}" --mac zip >/tmp/eb-repro-build.log 2>&1 || {
    echo "build failed; tail of log:"; tail -20 /tmp/eb-repro-build.log; return 1; }

  local ZIP; ZIP=$(ls dist/*-mac.zip 2>/dev/null | head -1)
  [ -z "$ZIP" ] && { echo "no zip produced"; return 1; }
  echo "zip:        $ZIP"
  echo "zip size:   $(du -h "$ZIP" | cut -f1)   (symlink-dereferencing bloats this)"

  local OUT=/tmp/eb-repro-extract; rm -rf "$OUT"; mkdir -p "$OUT"
  ditto -x -k "$ZIP" "$OUT"
  local APP; APP=$(ls -d "$OUT"/*.app | head -1)
  local CUR="$APP/Contents/Frameworks/Electron Framework.framework/Versions/Current"

  echo -n "Versions/Current is a symlink: "
  if [ -L "$CUR" ]; then echo "yes ✅"; else echo "NO ❌ (framework structure broken)"; fi

  echo "--- codesign --force --deep --sign -  (structural classifier) ---"
  if codesign --force --deep --sign - "$APP" 2>&1; then
    if codesign --verify --deep --strict "$APP" 2>&1; then
      echo ">>> RESULT ${V}: PASS — valid, re-extractable bundle"
    else
      echo ">>> RESULT ${V}: FAIL — verify rejected the bundle"
    fi
  else
    echo ">>> RESULT ${V}: FAIL — codesign rejected (ambiguous bundle)"
  fi
}

npm install --no-audit --no-fund >/dev/null 2>&1 || true
for v in "${VERSIONS[@]}"; do test_version "$v"; done
