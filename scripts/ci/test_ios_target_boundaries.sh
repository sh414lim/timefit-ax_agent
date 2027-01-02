#!/usr/bin/env bash

set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
guard="$repository_root/scripts/ci/validate_ios_environment.sh"
sandbox="$(mktemp -d)"
project="$sandbox/project"
ios_project="$project/ios"
output="$sandbox/output"
listener_template="$repository_root/scripts/ci/fixtures/flutter_3_38_5_integration_listener.dart.template"

cleanup() {
  rm -rf "$sandbox"
}
trap cleanup EXIT

mkdir -p "$ios_project/Flutter" "$project/integration_test" "$project/lib/dev"
touch "$project/lib/dev/main_personal_ax.dart"
touch "$project/lib/dev/main_personal_chat.dart"
touch "$project/integration_test/chat_e2e_test.dart"
touch "$project/integration_test/production_chat_restart_test.dart"
touch "$project/integration_test/production_schedule_preview_test.dart"
project="$(cd "$project" && pwd -P)"
ios_project="$project/ios"

run_case() {
  local expected="$1"
  local description="$2"
  local environment="$3"
  local expected_target="$4"
  local actual_target="$5"
  local configuration="$6"
  local platform="$7"
  local sdk="$8"
  local bundle_identifier="${9:-}"
  local dart_defines="${10:-}"
  local status=0

  case "$actual_target" in
    CHAT_E2E_LISTENER)
      actual_target="$sandbox/flutter_test_listener.allowed/listener.dart"
      mkdir -p "$(dirname "$actual_target")"
      sed "s|__REPOSITORY_URI__|file://${project}|g" \
        "$listener_template" >"$actual_target"
      ;;
    CHAT_E2E_LISTENER_EXTRA_IMPORT)
      actual_target="$sandbox/flutter_test_listener.extra_import/listener.dart"
      mkdir -p "$(dirname "$actual_target")"
      sed "s|__REPOSITORY_URI__|file://${project}|g" \
        "$listener_template" >"$actual_target"
      printf "%s\n" "import 'file://${project}/integration_test/unapproved.dart';" \
        >>"$actual_target"
      ;;
    CHAT_E2E_LISTENER_EXTRA_CODE)
      actual_target="$sandbox/flutter_test_listener.extra_code/listener.dart"
      mkdir -p "$(dirname "$actual_target")"
      sed "s|__REPOSITORY_URI__|file://${project}|g" \
        "$listener_template" >"$actual_target"
      printf '%s\n' 'void unexpectedMain() {}' >>"$actual_target"
      ;;
    OTHER_TEST_LISTENER)
      actual_target="$sandbox/flutter_test_listener.other/listener.dart"
      mkdir -p "$(dirname "$actual_target")"
      printf "import 'file://%s/integration_test/unapproved.dart';\n" \
        "$project" >"$actual_target"
      ;;
    SPOOFED_TEST_LISTENER)
      actual_target="$sandbox/flutter_test_listener.spoofed/listener.dart"
      mkdir -p "$(dirname "$actual_target")"
      printf "// file://%s/integration_test/chat_e2e_test.dart\nimport 'file://%s/integration_test/unapproved.dart' as test;\n" \
        "$project" "$project" >"$actual_target"
      ;;
  esac
  printf 'FLUTTER_TARGET=%s\nDART_DEFINES=%s\n' \
    "$actual_target" "$dart_defines" >"$ios_project/Flutter/Generated.xcconfig"
  PROJECT_DIR="$ios_project" \
    TIMEFIT_ENVIRONMENT="$environment" \
    TIMEFIT_EXPECTED_FLUTTER_TARGET="$expected_target" \
    CONFIGURATION="$configuration" \
    PLATFORM_NAME="$platform" \
    SDK_NAME="$sdk" \
    PRODUCT_BUNDLE_IDENTIFIER="$bundle_identifier" \
    "$guard" >"$output" 2>&1 || status=$?

  if [[ "$expected" == pass && "$status" -ne 0 ]]; then
    cat "$output" >&2
    printf 'Expected iOS boundary pass failed: %s\n' "$description" >&2
    exit 1
  fi
  if [[ "$expected" == reject && "$status" -eq 0 ]]; then
    printf 'Expected iOS boundary rejection did not occur: %s\n' \
      "$description" >&2
    exit 1
  fi
  if [[ "$expected" == reject ]] &&
      ! grep -Eq 'does not allow the requested Flutter target|Invalid iOS production client settings' "$output"; then
    cat "$output" >&2
    printf 'iOS boundary rejection lacked fail-closed diagnostic: %s\n' \
      "$description" >&2
    exit 1
  fi
  printf 'iOS target boundary %s: %s\n' "$expected" "$description"
}

run_case pass 'normal dev entrypoint' \
  dev lib/main.dart lib/main.dart Release-dev iphoneos iphoneos18.1
run_case pass 'normal dev absolute entrypoint from flutter run' \
  dev lib/main.dart "$project/lib/main.dart" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'normal staging entrypoint' \
  staging lib/main_staging.dart lib/main_staging.dart Release-staging \
  iphoneos iphoneos18.1
run_case pass 'normal staging absolute entrypoint from flutter run' \
  staging lib/main_staging.dart "$project/lib/main_staging.dart" Debug-staging \
  iphonesimulator iphonesimulator18.1
production_bundle=com.leofitTech.devmanager.admin.devManager.v1
production_defines() {
  python3 - "$1" <<'PY'
import base64
import sys

values = (
    "TIMEFIT_AX_AUTHENTICATED_CHAT=true",
    "TIMEFIT_SUPABASE_URL=https://xzcvgxnhospcedeebnsf.supabase.co",
    "TIMEFIT_SUPABASE_PUBLISHABLE_KEY=sb_publishable_synthetic_public_fixture",
    f"TIMEFIT_AX_CHAT_ORIGIN={sys.argv[1]}",
)
print(",".join(base64.b64encode(value.encode()).decode() for value in values))
PY
}
approved_defines="$(production_defines https://ax.release.example.test)"
run_case pass 'production archive for the existing TimeFit app' \
  production lib/main_production.dart "$project/lib/main_production.dart" \
  Release-production iphoneos iphoneos26.2 "$production_bundle" "$approved_defines"
run_case pass 'production archive for the Mac mini public port' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle" \
  "$(production_defines https://macmini.tailc4937a.ts.net:8443)"
run_case reject 'production archive pointed at the Mac mini private port' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle" \
  "$(production_defines https://macmini.tailc4937a.ts.net)"
run_case reject 'production archive without authenticated client settings' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle"
run_case reject 'production archive pointed at the public QA server' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle" \
  "$(production_defines https://timefit-ax-qa.tailc4937a.ts.net)"
run_case reject 'production archive pointed at a private hostname' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle" \
  "$(production_defines https://timefit-ax.internal)"
run_case reject 'production archive with an unrelated bundle identifier' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphoneos iphoneos26.2 dev.timefit.bootstrap.timefitNative.staging \
  "$approved_defines"
run_case reject 'production entrypoint on a simulator' \
  production lib/main_production.dart lib/main_production.dart \
  Release-production iphonesimulator iphonesimulator26.2 "$production_bundle" "$approved_defines"
run_case reject 'production entrypoint in the staging scheme' \
  staging lib/main_production.dart lib/main_production.dart \
  Release-staging iphoneos iphoneos26.2 "$production_bundle" "$approved_defines"
run_case reject 'staging entrypoint in the production scheme' \
  production lib/main_production.dart lib/main_staging.dart \
  Release-production iphoneos iphoneos26.2 "$production_bundle" "$approved_defines"
run_case reject 'absolute entrypoint outside repository' \
  dev lib/main.dart "$sandbox/outside/lib/main.dart" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'personal AX one-greeting dev debug simulator target' \
  dev lib/main.dart lib/dev/main_personal_ax.dart Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'personal AX absolute simulator target' \
  dev lib/main.dart "$project/lib/dev/main_personal_ax.dart" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'personal AX general chat dev debug simulator target' \
  dev lib/main.dart lib/dev/main_personal_chat.dart Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'personal AX general chat absolute simulator target' \
  dev lib/main.dart "$project/lib/dev/main_personal_chat.dart" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX general chat target staging rejected' \
  staging lib/main_staging.dart lib/dev/main_personal_chat.dart Debug-staging \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX general chat target device rejected' \
  dev lib/main.dart lib/dev/main_personal_chat.dart Debug-dev \
  iphoneos iphoneos18.1
run_case reject 'personal AX general chat release rejected' \
  dev lib/main.dart lib/dev/main_personal_chat.dart Release-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX target staging rejected' \
  staging lib/main_staging.dart lib/dev/main_personal_ax.dart Debug-staging \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX target device rejected' \
  dev lib/main.dart lib/dev/main_personal_ax.dart Debug-dev \
  iphoneos iphoneos18.1
run_case reject 'personal AX profile rejected' \
  dev lib/main.dart lib/dev/main_personal_ax.dart Profile-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX release rejected' \
  dev lib/main.dart lib/dev/main_personal_ax.dart Release-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX wrong expected entrypoint rejected' \
  dev lib/main_staging.dart lib/dev/main_personal_ax.dart Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX arbitrary sibling target rejected' \
  dev lib/main.dart lib/dev/other_private.dart Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'personal AX outside-root spoof rejected' \
  dev lib/main.dart "$sandbox/outside/lib/dev/main_personal_ax.dart" Debug-dev \
  iphonesimulator iphonesimulator18.1

run_case pass 'CHAT-074 dev debug simulator target' \
  dev lib/main.dart CHAT_E2E_LISTENER Debug-dev \
  iphonesimulator iphonesimulator18.1

restart_target='integration_test/production_chat_restart_test.dart'
run_case pass 'local restart fixture dev debug simulator' \
  dev lib/main.dart "$restart_target" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case pass 'local restart fixture absolute simulator target' \
  dev lib/main.dart "$project/$restart_target" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture staging rejected' \
  staging lib/main_staging.dart "$restart_target" Debug-staging \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture production rejected' \
  production lib/main.dart "$restart_target" Debug-production \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture device rejected' \
  dev lib/main.dart "$restart_target" Debug-dev iphoneos iphoneos18.1
run_case reject 'local restart fixture profile rejected' \
  dev lib/main.dart "$restart_target" Profile-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture release rejected' \
  dev lib/main.dart "$restart_target" Release-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture mixed SDK rejected' \
  dev lib/main.dart "$restart_target" Debug-dev \
  iphonesimulator iphoneos18.1
run_case reject 'local restart fixture wrong expected target rejected' \
  dev lib/main_staging.dart "$restart_target" Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'local restart fixture outside repository rejected' \
  dev lib/main.dart "$sandbox/outside/$restart_target" Debug-dev \
  iphonesimulator iphonesimulator18.1
schedule_preview_target='integration_test/production_schedule_preview_test.dart'
run_case pass 'schedule preview fixture dev debug simulator' \
  dev lib/main.dart "$project/$schedule_preview_target" Debug-dev iphonesimulator iphonesimulator18.1
run_case reject 'schedule preview fixture staging rejected' \
  staging lib/main_staging.dart "$schedule_preview_target" Debug-staging iphonesimulator iphonesimulator18.1
run_case reject 'schedule preview fixture physical device rejected' \
  dev lib/main.dart "$schedule_preview_target" Debug-dev iphoneos iphoneos18.1
run_case reject 'schedule preview fixture release rejected' \
  dev lib/main.dart "$schedule_preview_target" Release-dev iphonesimulator iphonesimulator18.1
run_case reject 'CHAT-074 staging target' \
  staging lib/main_staging.dart CHAT_E2E_LISTENER \
  Debug-staging iphonesimulator iphonesimulator18.1
run_case reject 'CHAT-074 production target' \
  production lib/main.dart CHAT_E2E_LISTENER Debug-production \
  iphonesimulator iphonesimulator18.1
run_case reject 'CHAT-074 physical device target' \
  dev lib/main.dart CHAT_E2E_LISTENER Debug-dev \
  iphoneos iphoneos18.1
run_case reject 'CHAT-074 release simulator target' \
  dev lib/main.dart CHAT_E2E_LISTENER Release-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'CHAT-074 profile simulator target' \
  dev lib/main.dart CHAT_E2E_LISTENER Profile-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'CHAT-074 mixed simulator and device SDK' \
  dev lib/main.dart CHAT_E2E_LISTENER Debug-dev \
  iphonesimulator iphoneos18.1
run_case reject 'unapproved integration target' \
  dev lib/main.dart OTHER_TEST_LISTENER Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'direct integration target without Flutter test listener' \
  dev lib/main.dart integration_test/chat_e2e_test.dart Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'listener comment cannot spoof CHAT-074 target' \
  dev lib/main.dart SPOOFED_TEST_LISTENER Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'listener with additional import' \
  dev lib/main.dart CHAT_E2E_LISTENER_EXTRA_IMPORT Debug-dev \
  iphonesimulator iphonesimulator18.1
run_case reject 'listener with additional code' \
  dev lib/main.dart CHAT_E2E_LISTENER_EXTRA_CODE Debug-dev \
  iphonesimulator iphonesimulator18.1
