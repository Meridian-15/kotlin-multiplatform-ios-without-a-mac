#!/bin/bash
# Offline self-test for the scripts in ci/ and the Xcode project files. Needs no Xcode or Gradle build.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

pass=0
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { pass=$((pass + 1)); echo "ok $pass - $1"; }

# 1. Shell syntax check on every script.
for f in ci/*.sh; do
  bash -n "$f" || fail "bash -n failed on $f"
done
ok "bash -n passed on all ci/*.sh scripts"

# 2. Validate workflows and Xcode project files.
python3 - <<'PY'
import xml.etree.ElementTree as ET
for p in ("iosApp/iosApp/Info.plist", "iosApp/iosApp.xcodeproj/xcshareddata/xcschemes/iosApp.xcscheme"):
    ET.parse(p)
PY
ok "Info.plist and iosApp.xcscheme parse as valid XML"

if command -v plutil >/dev/null 2>&1; then
  plutil -lint iosApp/iosApp/Info.plist >/dev/null
  plutil -lint iosApp/iosApp.xcodeproj/project.pbxproj >/dev/null
  grep -q 'UIApplicationSceneManifest' iosApp/iosApp/Info.plist || fail "Missing UIApplicationSceneManifest"
  grep -q 'ENABLE_USER_SCRIPT_SANDBOXING = NO;' iosApp/iosApp.xcodeproj/project.pbxproj || fail "Missing ENABLE_USER_SCRIPT_SANDBOXING = NO"
  ok "plutil -lint passed on Info.plist and project.pbxproj"
fi

# 3. Missing secrets check.
out="$(ci/secrets.sh 2>&1 || true)"
case "$out" in
  *"CERTIFICATE_P12, CERTIFICATE_PASSWORD, PROVISIONING_PROFILE"*) ok "ci/secrets.sh lists missing signing secrets" ;;
  *) fail "Unexpected ci/secrets.sh output: $out" ;;
esac

out="$(ci/secrets.sh upload 2>&1 || true)"
case "$out" in
  *"APP_STORE_KEY, APP_STORE_KEY_ID, APP_STORE_ISSUER_ID"*) ok "ci/secrets.sh upload lists missing TestFlight secrets" ;;
  *) fail "Unexpected ci/secrets.sh upload output: $out" ;;
esac

# 4. Bundle ID detection from Config.xcconfig.
bid="$(bash -c '. ci/common.sh; bundle_id')"
[ "$bid" = "com.example.kmpios" ] || fail "Expected bundle_id com.example.kmpios, got '$bid'"
ok "bundle_id reads com.example.kmpios from Config.xcconfig"

# 5. Xcode selection (finished vs RC vs Beta) on macOS where plutil exists.
if command -v plutil >/dev/null 2>&1; then
  work="$(mktemp -d "${TMPDIR:-/tmp}/kmp-selftest.XXXXXX")"
  trap 'rm -rf "${work:?}"' EXIT

  make_fake_xcode() {
    local dir="$work/apps/$1" ver="$2"
    mkdir -p "$dir/Contents/Developer"
    plutil -create xml1 "$dir/Contents/version.plist"
    plutil -insert CFBundleShortVersionString -string "$ver" "$dir/Contents/version.plist"
  }

  make_fake_xcode "Xcode_27.2.app" "27.2"
  make_fake_xcode "Xcode_27.3_Release_Candidate.app" "27.3"
  make_fake_xcode "Xcode_28.0_Beta.app" "28.0"

  out27="$(CI_APPLICATIONS="$work/apps" ci/xcode.sh 27)"
  case "$out27" in
    *"Xcode 27.2"*) ok "ci/xcode.sh 27 picks finished 27.2 over RC" ;;
    *) fail "Expected Xcode 27.2, got: $out27" ;;
  esac

  out273="$(CI_APPLICATIONS="$work/apps" ci/xcode.sh 27.3)"
  case "$out273" in
    *"Xcode 27.3"*) ok "ci/xcode.sh 27.3 picks 27.3 RC when no finished 27.3 is installed" ;;
    *) fail "Expected Xcode 27.3 RC, got: $out273" ;;
  esac

  make_fake_xcode "Xcode_27.3.app" "27.3"
  out273_final="$(CI_APPLICATIONS="$work/apps" ci/xcode.sh 27.3)"
  case "$out273_final" in
    *"Xcode_27.3.app"*) ok "ci/xcode.sh 27.3 prefers finished 27.3 when present" ;;
    *) fail "Expected finished Xcode_27.3.app, got: $out273_final" ;;
  esac

  # 6. Target-only project.pbxproj patcher dry-run.
  mkdir -p "$work/proj/iosApp/iosApp.xcodeproj" "$work/proj/iosApp/iosApp"
  cp iosApp/iosApp.xcodeproj/project.pbxproj "$work/proj/iosApp/iosApp.xcodeproj/project.pbxproj"
  cp iosApp/iosApp/Info.plist "$work/proj/iosApp/iosApp/Info.plist"
  cp gradlew "$work/proj/gradlew"
  (
    cd "$work/proj"
    CI_PATCH_ONLY=1 SIGN_IDENTITY="DEADBEEF" SIGN_TEAM="TEAM123456" \
      SIGN_PROFILE="00000000-1111-2222-3333-444444444444" \
      SIGN_BUNDLE_ID="com.example.patched" SIGN_METHOD="app-store-connect" \
      CI_BUILD_NUMBER="42" "$ROOT/ci/archive.sh"
  )
  grep -q 'PROVISIONING_PROFILE_SPECIFIER = "00000000-1111-2222-3333-444444444444";' "$work/proj/iosApp/iosApp.xcodeproj/project.pbxproj" \
    || fail "archive.sh did not patch PROVISIONING_PROFILE_SPECIFIER"
  plutil -lint "$work/proj/iosApp/iosApp.xcodeproj/project.pbxproj" >/dev/null
  ok "ci/archive.sh target-only pbxproj patcher produces valid pbxproj"

  # 7. App bundle finder with spaced name and Tests skipping.
  mkdir -p "$work/products/iosAppTests.app" "$work/products/KMP iOS.app"
  found="$(bash -c ". ci/common.sh; find_app_bundle '$work/products'")"
  [ "$found" = "$work/products/KMP iOS.app" ] || fail "Expected KMP iOS.app, got '$found'"
  ok "find_app_bundle finds spaced KMP iOS.app and skips Tests"
fi

echo "All $pass checks passed."
