# TimeFit AX 모바일 배포 준비

앱 소스 기준은 근무표 카드의 브라우저 복귀 수정이 병합된 `24a4609`다. 이 준비 브랜치에는 회원가입·로그인·사업장 연결과 홀로그램 홈에서 이어지는 채팅 흐름을 포함했다. Android와 iOS의 검수 앱은 기존과 분리된 `staging` 앱 ID를 사용한다.

## 검수 빌드

Flutter 3.38.5, Dart 3.10.4와 커밋된 `pubspec.lock`을 사용한다. 릴리스 명령은 Flutter가 릴리스용 플러그인 등록 코드를 다시 생성하도록 기본 의존성 처리 단계와 함께 실행한다. 이전 디버그 플러그인 등록을 재사용하면 Android 릴리스 Java 컴파일에서 `integration_test`를 찾지 못할 수 있다.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --reporter expanded
flutter build appbundle --release --flavor staging --target lib/main_staging.dart
flutter build apk --debug --flavor staging --target lib/main_staging.dart
flutter build ios --release --no-codesign --flavor staging --target lib/main_staging.dart
bash scripts/run_ax_design_simulator.sh
```

- Android 스테이징 APK는 검수 기기에 설치하는 빌드다. AAB는 서명 전 패키징과 Android API 36·네이티브 라이브러리 정렬을 확인하는 빌드다.
- iOS 스테이징 시뮬레이터는 `TimeFit AX Design Comparison`에서 실행한다. `--no-codesign`으로 만든 기기용 `.app`은 컴파일 검증에 사용한다.
- 로그인과 AX 서버 연결을 확인하려면 격리된 Auth와 AX HTTPS 주소를 입력한 [인증 검수용 설정](authenticated-external-chat-acceptance.md)으로 `dev --debug` 앱을 실행한다. 앱 설정에는 클라이언트용 publishable key만 넣고, DSN과 서버 모델 키는 서버에서 관리한다.

## 운영 제출 전 남은 작업

1. **스토어 대상과 서명 확정.** 기존 DevGym 레코드 재사용 계획에 따라 [REL-001 접근 확인](rel-001/production-access-matrix.md)과 [릴리스 승인 절차](145-timefit-native-app-repository-migration-plan-2026-10-16.md)를 완료한다. 스토어에서 다음 버전과 빌드 번호를 확인한 뒤 기존 앱의 배포 인증서와 프로파일을 사용한다. iOS 제출 빌드는 Xcode 26과 iOS 26 SDK 이상을 사용한다. [Apple SDK 요구사항](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a/)
2. **인증 채팅 검수.** 별도 QA Auth와 검증된 AX 주소를 지정하면 스테이징 Release에서도 로그인과 인증 채팅에 진입한다. 실제 QA 기기에서 티켓·WSS, 근무표, 일반 질문, 앱 재시작 후 복원과 중복 방지를 검수한다. 운영 인증과 스토어 구성에는 별도 배포 승인이 필요하다. [인증 채팅 검수 설정](authenticated-external-chat-acceptance.md)
3. **계정과 개인정보.** 실제 회원가입을 제공하는 제출본에는 앱 안에서 계정 삭제를 시작할 수 있는 경로가 필요하다. Google Play에 제출할 삭제 요청 웹 주소와 개인정보 처리방침, 데이터 공개 항목도 검증한다. [Apple 계정 삭제 안내](https://developer.apple.com/support/offering-account-deletion-in-your-app/) · [Google Play 계정 삭제 요구사항](https://support.google.com/googleplay/android-developer/answer/13327111)
4. **설치 후보 검수.** 승인된 iOS·Android 내부 테스트용 서명 빌드에서 같은 근무표 카드를 각각 세 번 열고 브라우저 복귀 직후의 권한과 표시를 확인한다. 영수증 업로드가 포함된 경로는 승인된 테스트 사업장의 합성 자료로 검수한다. 운영 배포·스토어 제출·서버 트래픽 전환은 검수와 승인 이후에 진행한다.

## iOS 운영 빌드 설정

`production` 스킴은 `Release-production`에서 `lib/main_production.dart`와 현재 `AppIcon`을 사용한다. 빌드용 외부 Xcode 설정 파일에서 `TIMEFIT_PRODUCTION_BUNDLE_IDENTIFIER`를 기존 TimeFit 앱 ID로 지정한다.

공개 클라이언트 설정 파일에 운영 Supabase Auth 주소와 publishable key, 인증 채팅 활성화, 검증된 고정 AX HTTPS 주소를 지정한다. 빌드 단계에서 QA 주소와 QA 설정, 잘못된 번들 ID를 거부한다. 다음 명령은 서명 전 iOS 아카이브를 만든다.

```sh
XCODE_XCCONFIG_FILE="$timefit_ios_release_settings" \
  flutter build ipa --release --no-codesign --flavor production \
  --target lib/main_production.dart \
  --build-name "$timefit_release_version" --build-number "$timefit_release_build" \
  --dart-define-from-file="$timefit_production_client_settings"
```

심사 전에 실제 운영 주소에서 로그인과 채팅을 검증한다. 계정 삭제 시작 경로, 제삼자 AI에 개인 데이터를 보내기 전 고지와 동의, 심사용 데모 계정도 확인한다. [Apple 심사 가이드라인](https://developer.apple.com/app-store/review/guidelines/)
