# 작업 지침

## 범위

- 이 저장소는 TimeFit Flutter 네이티브 iOS/Android 앱의 실제 소스 저장소다.
- 기존 TimeFit 저장소 <https://github.com/sh414lim/time-fit>는 읽기 전용 참고 대상으로만 사용한다.
- 기존 계획 문서의 `timefit-mobile`은 이 저장소를 가리킨다. 별도 `timefit-mobile` 저장소를 만들거나 두 저장소를 병행한다고 가정하지 않는다.

## 저장소 경계

- 기존 TimeFit 원본 파일을 복사하거나 수정하지 않는다.
- 기존 TimeFit을 submodule, vendored source 또는 빌드 의존성으로 연결하지 않는다.
- 교차 저장소 변경이 필요하면 별도 티켓과 명시적 승인을 먼저 받는다.
- 각 프로젝트의 Git 이력, 빌드 산출물, CI/CD 및 배포 권한을 독립적으로 유지한다.

## 로컬 참고 접근

- 개발자별 TimeFit 로컬 경로는 Git에서 제외된 `.timefit-reference.local`에만 둔다.
- 로컬 절대 경로를 README, 코드, 테스트, CI 또는 커밋 가능한 설정에 기록하지 않는다.
- 참고 접근은 이미 부여된 읽기 권한만 사용하고 새 토큰이나 지속 접근 권한을 만들지 않는다.

## AX 디자인 검수

- 화면 검수는 `bash scripts/run_ax_design_simulator.sh`로 시작한다. `TimeFit AX Design Comparison`(iPhone 14, iOS 18.1)에 현재 작업본의 스테이징 앱을 설치하고 실행한다. 여러 기기 창이 열려 있으면 Simulator의 `Window` 메뉴에서 이 이름의 창을 선택해 화면을 확인한다.

## 비밀값과 배포

- 토큰, API 키, 비밀번호, 인증서, 서비스 계정, `.env` 운영값을 커밋하지 않는다.
- 자격증명을 기존 TimeFit에서 복사하지 않는다.
- 외부 서비스 연결, 운영 배포, OAuth 설정, 권한 확장은 명시적 승인 전까지 금지한다.

## 변경 전 확인

- 커밋 전에 추적 파일 목록과 diff를 검토한다.
- 로컬 경로, 비밀값, 자격증명, 기존 TimeFit 원본 코드가 포함되지 않았는지 검사한다.
- 요청 범위를 벗어난 구현 파일이나 배포 설정을 추가하지 않는다.
