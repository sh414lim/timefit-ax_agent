#!/usr/bin/env bash

set -euo pipefail

generated_xcconfig="${PROJECT_DIR}/Flutter/Generated.xcconfig"
if [[ ! -f "$generated_xcconfig" ]]; then
  printf '%s\n' 'error: Missing Flutter/Generated.xcconfig.' >&2
  exit 1
fi

xcconfig_value() {
  local key="$1"
  sed -n "s/^${key}=//p" "$generated_xcconfig" | tail -n 1
}

actual_target="$(xcconfig_value FLUTTER_TARGET)"
repository_root="$(cd "${PROJECT_DIR}/.." && pwd -P)"
expected_absolute_target="${repository_root}/${TIMEFIT_EXPECTED_FLUTTER_TARGET}"
production_target='lib/main_production.dart'
if [[ "${TIMEFIT_ENVIRONMENT}" == production ]] ||
    [[ "$actual_target" == "$production_target" ]] ||
    [[ "$actual_target" == "${repository_root}/${production_target}" ]]; then
  if [[ "${TIMEFIT_ENVIRONMENT}" == production ]] &&
      [[ "${CONFIGURATION}" == Release-production ]] &&
      [[ "${PLATFORM_NAME}" == iphoneos && "${SDK_NAME}" == iphoneos* ]] &&
      [[ "${TIMEFIT_EXPECTED_FLUTTER_TARGET}" == "$production_target" ]] &&
      [[ "${PRODUCT_BUNDLE_IDENTIFIER:-}" == 'com.leofitTech.devmanager.admin.devManager.v1' ]] &&
      { [[ "$actual_target" == "$production_target" ]] ||
        [[ "$actual_target" == "$expected_absolute_target" ]]; }; then
    xcconfig_value DART_DEFINES | \
      python3 "$(dirname "${BASH_SOURCE[0]}")/validate_ios_production_defines.py"
    exit 0
  fi
  printf 'error: %s does not allow the requested Flutter target and build boundary.\n' \
    "${TIMEFIT_ENVIRONMENT}" >&2
  exit 1
fi

if [[ "$actual_target" == "${TIMEFIT_EXPECTED_FLUTTER_TARGET}" ]] ||
    [[ "$actual_target" == "$expected_absolute_target" ]]; then
  exit 0
fi
# Personal bridges and local fixtures: exact dev/debug simulator targets.
# The non-production boundary remains fail-closed for all other targets.
for personal_ax_target in \
  'lib/dev/main_personal_ax.dart' \
  'lib/dev/main_personal_chat.dart' \
  'integration_test/production_chat_restart_test.dart' \
  'integration_test/production_schedule_preview_test.dart'; do
  personal_ax_absolute_target="${repository_root}/${personal_ax_target}"
  if [[ "${TIMEFIT_ENVIRONMENT}" == 'dev' ]] &&
      [[ "${TIMEFIT_EXPECTED_FLUTTER_TARGET}" == 'lib/main.dart' ]] &&
      [[ "${CONFIGURATION}" == 'Debug-dev' ]] &&
      [[ "${PLATFORM_NAME}" == 'iphonesimulator' ]] &&
      [[ "${SDK_NAME}" == iphonesimulator* ]] &&
      [[ -f "$personal_ax_absolute_target" ]] &&
      [[ ! -L "$personal_ax_absolute_target" ]] &&
      { [[ "$actual_target" == "$personal_ax_target" ]] ||
        [[ "$actual_target" == "$personal_ax_absolute_target" ]]; }; then
    exit 0
  fi
done

chat_e2e_target='integration_test/chat_e2e_test.dart'
expected_test_uri="file://${repository_root}/${chat_e2e_target}"
listener_template="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/fixtures/flutter_3_38_5_integration_listener.dart.template"
is_chat_e2e_listener=false
case "$actual_target" in
  */flutter_test_listener.*/listener.dart)
    if [[ -f "$actual_target" ]] && [[ -f "$listener_template" ]]; then
      normalized_listener="$(sed "s|file://${repository_root}|__REPOSITORY_URI__|g" "$actual_target")"
      expected_listener="$(cat "$listener_template")"
      if [[ "$normalized_listener" == "$expected_listener" ]] &&
          [[ "$(grep -Fxc "import '${expected_test_uri}' as test;" "$actual_target")" -eq 1 ]]; then
        is_chat_e2e_listener=true
      fi
    fi
    ;;
esac

if [[ "$is_chat_e2e_listener" == true ]] &&
    [[ "${TIMEFIT_ENVIRONMENT}" == 'dev' ]] &&
    [[ "${TIMEFIT_EXPECTED_FLUTTER_TARGET}" == 'lib/main.dart' ]] &&
    [[ "${CONFIGURATION}" == 'Debug-dev' ]] &&
    [[ "${PLATFORM_NAME}" == 'iphonesimulator' ]] &&
    [[ "${SDK_NAME}" == iphonesimulator* ]]; then
  exit 0
fi

printf 'error: %s does not allow the requested Flutter target and build boundary.\n' \
  "${TIMEFIT_ENVIRONMENT}" >&2
exit 1
