# monitorad

![monitorad 앱 아이콘](App/Resources/Assets.xcassets/AppIcon.appiconset/icon_256.png)

macOS Tahoe(26)의 시스템 HUD를 Sequoia 시절의 모습으로 되돌리고, HUD로 표시되는 시스템
지표(볼륨·밝기)를 메뉴바에 상시 보여 주는 유틸리티입니다.

- 문제와 목표: [`docs/product/brief.md`](docs/product/brief.md)
- 결정 기록: [`docs/adr/`](docs/adr/) (0001~0004)
- 도메인 용어: [`CONTEXT.md`](CONTEXT.md)
- 실행가능성 조사: [`docs/research/tahoe-hud-feasibility.md`](docs/research/tahoe-hud-feasibility.md)

## 현재 상태 (v0.2)

v0.2는 **메뉴바 인디케이터·팝오버에 더해 legacy HUD 오버레이와 replacement 모드**까지 제공합니다.

- **메뉴바 인디케이터**: 볼륨·디스플레이 밝기를 초록 링(#30D158)으로 상시 표시합니다. 링 안 글리프는 메뉴바 밝기에 적응합니다(라이트=검정, 다크=흰색). 지표 1개는 큰 링(22pt), 2~3개는 작은 링(17pt)을 나란히 그립니다.
- **팝오버**: 지표 선택(최대 3개·최소 1개), 드래그 순서 변경, HUD 표시 시간(0.5~2.0초), 로그인 시 시작, HUD 대체 토글, 종료를 지원합니다. 메뉴바 아이콘 바깥을 클릭하면 닫힙니다.
- **legacy HUD 오버레이**: 볼륨·밝기 변화 시 동작 시점의 포인터가 있는 디스플레이(없으면 주 디스플레이) 하단 중앙에 16블록 미터 HUD를 표시하고, 설정된 표시 시간이 지나면 페이드합니다.
- **replacement 모드**: HUD 대체 토글을 켜고 Accessibility 권한을 허용하면 미디어 키를 가로채 시스템 HUD 대신 legacy HUD를 표시하고 값을 직접 바꿉니다. 토글이 꺼져 있거나 권한이 없으면 companion 모드(시스템 HUD 유지 + 우리 HUD 추가)로 동작합니다.
- 메뉴바 전용 앱(`LSUIElement`)이라 Dock 아이콘이 없습니다.

**아직 없는 것**: v2의 블루투스 기기 배터리 지표(#7)·블루투스 기기 연결·해제 HUD(#20)·디스플레이 프로파일별 HUD 세로 위치 설정(#15), v2.1의 키보드 백라이트 지표.
(로드맵은 [`docs/product/brief.md`](docs/product/brief.md) 참고)

## 설치

### 경로 1: GitHub Releases에서 설치

1. [Releases](https://github.com/RaeunYu/monitorad/releases)에서 최신 **ad-hoc 서명 빌드**(`Monitorad.zip` 등 릴리스 아티팩트)를 내려받습니다.
2. 압축을 풀고 `Monitorad.app`을 `/Applications` 폴더로 옮깁니다.
3. 처음 실행하면 Gatekeeper 경고가 나타날 수 있습니다. [Gatekeeper 안내](#gatekeeper-안내)를 따라 한 번만 허용합니다.

> Releases 빌드는 ad-hoc 서명된 **배포용** 빌드입니다. Xcode로 직접 빌드하는 **개발용** 빌드와 다릅니다.

### 경로 2: 소스에서 빌드

공개 릴리스가 아직 없거나 직접 빌드하려면 아래 [요구 사항](#요구-사항)과 [빌드·실행](#빌드실행)을 따릅니다.

## 요구 사항

- macOS 26 이상 (arm64)
- Xcode 26
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.48.0 — `project.yml`에서 프로젝트를 재생성할 때만 필요합니다.
  저장소에 `Monitorad.xcodeproj`가 커밋되어 있어 XcodeGen 없이도 바로 빌드할 수 있습니다.

## 빌드·실행

### Xcode에서 실행

1. `Monitorad.xcodeproj`를 Xcode로 엽니다.
2. 스킴 `Monitorad`를 선택하고 Run(⌘R)합니다.
3. 메뉴바 오른쪽에 링 인디케이터가 나타납니다. Dock 아이콘은 없습니다.

### 터미널에서 빌드

```bash
xcodebuild \
  -project Monitorad.xcodeproj \
  -scheme Monitorad \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  build

open build/DerivedData/Build/Products/Debug/Monitorad.app
```

### 프로젝트 재생성

`project.yml`을 수정했다면 XcodeGen 2.48.0으로 `Monitorad.xcodeproj`를 다시 만듭니다.
커밋된 `.xcodeproj`와 결과가 달라지면 CI 드리프트 검사가 실패합니다.

```bash
# 예: Homebrew로 설치 — brew는 최신 버전을 설치하므로 버전을 확인한다.
brew install xcodegen
xcodegen --version   # 2.48.0인지 확인. 다르면 GitHub Releases의 2.48.0 바이너리를 사용한다.
xcodegen generate
```

## 사용법

- **메뉴바 링**: 볼륨·밝기 변화가 초록 링(#30D158)에 실시간으로 반영됩니다. 링 안 글리프는 메뉴바 밝기에 적응하고, 음소거 상태의 볼륨 링은 비어 있습니다.
- **legacy HUD**: 볼륨·밝기·음소거 변화가 있으면 동작 시점의 포인터가 있는 디스플레이 하단 중앙에 16블록 HUD가 나타났다가 설정된 표시 시간만큼 뒤 페이드됩니다. 표시 시간은 팝오버에서 0.5~2.0초(기본 1.0초)로 조절합니다.
- **미디어 키**: HUD 대체 토글이 켜져 있고 Accessibility 권한이 있으면 볼륨·밝기·음소거 미디어 키를 앱이 가로채 시스템 HUD 없이 legacy HUD를 표시하고 값을 직접 바꿉니다. 그 외에는 시스템 HUD가 그대로 동작하고 우리 HUD가 추가로 표시됩니다.
- **팝오버**: 링을 클릭하면 열리고, 바깥(바탕화면·다른 앱 창)을 클릭하면 닫힙니다.
  - 지표 체크리스트: 표시할 지표를 고릅니다(최대 3개, 최소 1개). 손잡이를 드래그해 순서를 바꿉니다.
  - HUD 표시 시간: 0.5~2.0초, 0.1초 단위. 변경한 값은 다음 HUD 표시부터 적용됩니다.
  - 로그인 시 시작: `SMAppService`로 등록합니다.
  - HUD 대체: replacement 모드 토글입니다. 켜면 Accessibility 권한을 확인/요청하고, 끄면 companion 모드로 동작합니다.
  - Accessibility 안내: 권한이 없으면 안내 행과 "시스템 설정 열기" 버튼이 나타납니다.
  - 종료: 앱을 종료합니다.

설정은 `UserDefaults`에 저장되어 앱을 다시 실행해도 유지됩니다.

## Gatekeeper 안내

배포 빌드는 Developer ID 서명·공증 없이 **ad-hoc 서명**으로 만듭니다([ADR-0004](docs/adr/0004-distribution-and-signing.md)).
다운로드한 앱을 처음 실행하면 Gatekeeper 경고가 나타날 수 있습니다. macOS 15 이상에서는
우클릭 ▸ 열기 우회가 없으므로 다음 중 하나로 허용합니다.

- **시스템 설정 ▸ 개인정보 보호 및 보안**에서 차단된 앱의 **"그래도 열기"**를 선택한 뒤 다시 실행
- 터미널에서 격리 속성 제거:

  ```bash
  xattr -d com.apple.quarantine /Applications/Monitorad.app
  ```

허용 후 앱이 실행되면 [권한](#권한) 절에서 필요한 권한을 확인하세요.

## 권한

- **기본 상태**: 권한이 필요하지 않습니다. 볼륨은 CoreAudio(public), 밝기는 private `DisplayServices`를 읽기만 합니다.
- **replacement 모드**: 미디어 키 가로채기를 **켤 때만**(팝오버의 HUD 대체 토글 on) **Accessibility(손쉬운 사용) 권한**이 필요합니다.
  토글을 켜면 macOS 권한 프롬프트가 나타나고, 허용 전까지는 companion 모드(시스템 HUD 유지 + 우리 HUD 추가)로 동작합니다.
  권한을 바꾼 뒤 앱으로 돌아오면 권한 상태를 다시 평가해 자동으로 replacement/companion을 전환합니다.
  권한이 없으면 팝오버에 안내 행과 "시스템 설정 열기" 버튼이 나타납니다.
  replacement가 동작하지 않을 때는 팝오버의 상태 한 줄(HID tap 활성·권한 필요·session 폴백·tap 미설치)과
  다음 진단 로그로 원인을 확인할 수 있습니다:
  `log stream --predicate 'subsystem == "com.raeunyu.monitorad"' --level debug`
  같은 내용이 `~/Library/Logs/Monitorad/replacement.log`에도 기록됩니다(512KB 초과 시 새로 시작).
- **설정 위치**: 시스템 설정 ▸ 개인정보 보호 및 보안 ▸ 손쉬운 사용에서 **monitorad**를 허용합니다.
  팝오버의 "시스템 설정 열기" 버튼을 눌러 같은 화면을 열 수도 있습니다.

## 개발

### 구조

```
App/MonitoradApp/        앱 타깃 (AppDelegate, NSStatusItem, NSPopover, HUD 패널·replacement tap, 권한·로그인 시작)
App/Resources/           앱 아이콘 asset catalog, ko.lproj(Localizable.strings)
Packages/MonitoradCore/  AppKit 비의존 코어 (지표 추상화·설정·레이아웃·어댑터, 단위 테스트 대상)
Packages/MonitoradUI/    SwiftUI 뷰 (링 인디케이터·팝오버)
Tests/MonitoradCoreTests/ Core 단위 테스트 타깃
Scripts/                 앱 아이콘 생성 스크립트 등
```

### 테스트

```bash
xcodebuild \
  -project Monitorad.xcodeproj \
  -scheme Monitorad \
  -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  test
```

`MonitoradCoreTests`가 설정 규칙·지표 registry·레이아웃·어댑터 실패 경로·표시 조합 등을 검증합니다.
테스트용 목업 지표(`AdjustableMetric` 구현체)로 3링·최대 3지표 시나리오도 확인합니다.

### CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml)이 push/PR(main)에서 다음을 수행합니다.

- XcodeGen 2.48.0 재생성 후 diff가 없는지 확인(프로젝트 드리프트 검사)
- `macos-26` 러너에서 `xcodebuild build`와 `xcodebuild test`

> DSH(에이전트) 샌드박스 개발 환경에서는 중첩 sandbox 제약 때문에 로컬 전용 헬퍼
> `.tools/verify-local.sh`를 사용합니다. 이 파일은 저장소에 포함되지 않으며 일반 개발에는 필요 없습니다.

### 앱 아이콘 재생성

아이콘은 코드로 렌더링합니다. 디자인을 바꾸려면 `Scripts/generate-app-icon.swift`를 수정하고:

```bash
swift Scripts/generate-app-icon.swift
```

16/32/64/128/256/512/1024 PNG와 asset catalog `Contents.json`이 다시 생성됩니다.

## 후속 이관

v0.1 문서·브랜딩 PR에서 아래 항목은 범위에서 제외하고 후속으로 이관했습니다.

- **아이콘 재생성 드리프트 CI 검사**: 현재 CI는 XcodeGen 프로젝트 드리프트만 검사하며, 아이콘 PNG 재생성 결과 검사는 아직 없습니다.
- **`LocalizedStrings` 폴백 명시 단위 테스트**: 현재는 문자열 단언 테스트가 앱 번들이 없는 테스트 러너에서 폴백 경로를 간접 검증합니다.
- **README 화면 스크린샷**: GUI 캡처 제약으로 이번 PR에서 제외했습니다.

## 로드맵

- **v0.1 (완료)**: 스캐폴드 + 지표 추상화 + 메뉴바 인디케이터 + 팝오버
- **v0.2 (완료)**: legacy HUD 오버레이 + replacement(키 가로채기) + Accessibility/companion + HUD 표시 시간 소비 + 인디케이터 색상·글리프 정책(링 밝은 초록 #30D158·글리프 메뉴바 밝기 적응) + 팝오버 바깥 클릭 닫기
- **v2**: 블루투스 기기 배터리 지표(#7, Apple HID 우선 + iPhone·Watch·AirPods), 블루투스 기기 연결·해제 HUD(#20, 연결·해제 모두 표시·배터리 블록 초록 #30D158), 디스플레이 프로파일별 HUD 세로 위치 설정(#15), 영어 localization — 외장 모니터 밝기 제어(DDC)는 제외(후속 검토)
- **v2.1**: 키보드 백라이트 지표 + HUD(#6) — 클램쉘 운용으로 시각 검증 불가, v2 이후 연기

자세한 내용은 [`docs/product/brief.md`](docs/product/brief.md)를 참고하세요.

## 라이선스

[MIT License](LICENSE)

## 크레딧

- [volumeHUD](https://github.com/dannystewart/volumeHUD) (MIT) — legacy HUD의 동작·레이아웃 참고.
  코드는 복사하지 않았습니다.
- Apple 시스템 HUD 자산(OSDUIHelper 리소스 등)은 재배포할 수 없어 사용하지 않았습니다.
  글리프·아이콘은 실측 비율을 참고해 직접 그립니다.
