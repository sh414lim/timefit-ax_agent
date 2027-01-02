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

## 맥미니 공개 연결 검수

스토어 배포용 앱은 일반 Wi-Fi와 셀룰러에서 같은 공개 HTTPS 호스트의 `POST /v1/ws-tickets`와 `/v1/chat/ws`에 접속해야 한다. 고정 호스트명을 사용하면 맥미니의 네트워크 주소와 터널을 교체해도 앱의 접속 주소를 유지할 수 있다. 승인된 QA 호스트를 별도로 만들고, 공인 TLS와 WebSocket을 제공하는 터널을 해당 맥미니의 검수 컨테이너에 연결한다. Cloudflare Tunnel을 쓸 경우 공개 경로는 상태 조회, 티켓 발급, 채팅 WebSocket으로 제한하고, 맥미니의 컨테이너 연결에도 서버 인증서 검증을 적용한다. [Cloudflare Tunnel의 WebSocket 지원](https://developers.cloudflare.com/cloudflare-one/faq/cloudflare-tunnels-faq/)

맥미니 담당자가 확인한 공개 주소, 리비전, 릴리스 ID로 빌드 전 접속을 검증한다. 아래 변수는 검증할 후보의 실제 값으로 설정한다.

```sh
python3 -B scripts/verify_ax_public_release.py \
  --origin "$AX_PUBLIC_QA_ORIGIN" \
  --revision "$AX_MACMINI_REVISION" \
  --release "$AX_MACMINI_RELEASE_ID"
```

도구는 공개 DNS, 기본 TLS 신뢰, 버전 일치, 준비 상태 3회, 미인증 티켓 `401`과 티켓 없는 WSS `403`을 확인한다. 동일한 명령에 `--defines /path/to/public-staging.json --build-staging`을 추가하면 검증된 주소로 Android 스테이징 AAB와 서명 전 iOS 스테이징 앱을 만든다. JSON에는 같은 AX 공개 주소, 승인된 QA TimeFit 웹 주소, AX가 검증하는 Supabase 주소와 공개 키를 넣는다. 공개 검수는 전체 기능 모드의 인증 채팅과 기본 TLS 신뢰를 사용한다.

마지막으로 Tailscale을 사용하지 않는 외부 회선에서 iOS·Android 내부 테스트용 서명 후보를 설치한다. 실제 검수 계정으로 티켓 `200`, WSS `101`, GPT 답변, 재접속 후 원래 대화 복원, 근무표 카드 재오픈을 확인한다. 네트워크 사전 검증과 스토어용 앱 ID·서명 승인, 운영 전환 승인에는 각각 별도 증빙을 남긴다.

## 운영 제출 전 남은 작업

1. **스토어 대상과 서명 확정.** 기존 DevGym 레코드 재사용 계획에 따라 [REL-001 접근 확인](rel-001/production-access-matrix.md)과 [릴리스 승인 절차](145-timefit-native-app-repository-migration-plan-2026-10-16.md)를 완료한다. 실제 앱 ID와 서명 연속성, 스토어의 다음 버전·빌드 번호를 확정한 뒤 운영 앱 구성을 추가한다. iOS 제출 빌드는 Xcode 26과 iOS 26 SDK 이상을 사용한다. [Apple SDK 요구사항](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a/)
2. **인증 채팅 검수.** 별도 QA Auth와 검증된 AX 주소를 지정하면 스테이징 Release에서도 로그인과 인증 채팅에 진입한다. 실제 QA 기기에서 티켓·WSS, 근무표, 일반 질문, 앱 재시작 후 복원과 중복 방지를 검수한다. 운영 인증과 스토어 구성에는 별도 배포 승인이 필요하다. [인증 채팅 검수 설정](authenticated-external-chat-acceptance.md)
3. **계정과 개인정보.** 실제 회원가입을 제공하는 제출본에는 앱 안에서 계정 삭제를 시작할 수 있는 경로가 필요하다. Google Play에 제출할 삭제 요청 웹 주소와 개인정보 처리방침, 데이터 공개 항목도 검증한다. [Apple 계정 삭제 안내](https://developer.apple.com/support/offering-account-deletion-in-your-app/) · [Google Play 계정 삭제 요구사항](https://support.google.com/googleplay/android-developer/answer/13327111)
4. **설치 후보 검수.** 승인된 iOS·Android 내부 테스트용 서명 빌드에서 같은 근무표 카드를 각각 세 번 열고 브라우저 복귀 직후의 권한과 표시를 확인한다. 영수증 업로드가 포함된 경로는 승인된 테스트 사업장의 합성 자료로 검수한다. 운영 배포·스토어 제출·서버 트래픽 전환은 검수와 승인 이후에 진행한다.
