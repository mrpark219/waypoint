# Waypoint

**Stay on Track. 목표는 바뀌어도, 선로는 이어집니다.**

살아가며 생기는 목표들을 한 역씩 함께하는 iPhone 집중 앱. 오늘의 집중과 지나온 기록이 다음 목표로 이어지도록 설계합니다. [브랜드 원칙](Docs/Brand.md)에 기차의 의미와 UI·UX 적용을 정리했습니다.

## 환경 및 실행

- iOS 18 이상, iPhone 전용. Swift 6 / SwiftUI / SwiftData.
- 외부 패키지, 로그인, 결제, 서버, iCloud 동기화 없음.
- `Waypoint.xcodeproj`를 열고 공유 스킴 `Waypoint`를 선택합니다.
- 실기기 실행은 앱과 `WaypointWidgets` 양쪽에 자신의 Team 및 고유한 Bundle Identifier를 설정해야 합니다. 위젯 Bundle Identifier는 앱 식별자에 `.widgets`를 붙입니다.
- `NSSupportsLiveActivities`, Widget Extension 임베딩, `waypoint://focus/...` URL Scheme은 구성되어 있습니다.
- 기본 빌드에는 App Groups entitlement가 없습니다. 무료 Personal Team의 공유 컨테이너 제약을 우회하지 않습니다.

## 구현 기능

- 여러 목표의 생성·편집·삭제, 역 추가·수정·삭제·순서 변경, 역별 목표 시간(1~480분).
- 빈 상태 화면, 목표·역별 진행률, 집중 기록, 라이트/다크 모드 및 기본 시스템 글꼴.
- 출발·일시정지·재개·기록 후 종료·기록 없이 취소, 세션 자동 완료 및 재실행 복원.
- SwiftUI cubic Bézier 경로와 동일한 좌표 계산으로 움직이는 기차, 완료 구간 강조, Reduce Motion 지원.
- ActivityKit 시작·정차·재개·종료, Dynamic Island의 compact/minimal/expanded 레이아웃, 잠금 화면과 StandBy 전체 화면 레이아웃.
- 소형·중형 여정 위젯과 소형 오늘의 집중 위젯. 소형 위젯은 시스템의 StandBy 위젯 선택 화면에서도 사용할 수 있습니다.
- App Groups 사용 가능 시 위젯용 JSON 스냅샷을 원자적으로 공유합니다. 위젯은 SwiftData 저장소를 직접 열지 않습니다.

## 폴더 구조

```text
Waypoint/
  App/              앱 진입점, 저장소 오류 화면, 생명주기 및 딥링크
  Models/           Goal, Station, FocusSession
  Core/             집중 코디네이터, 노선 기하학과 공용 노선 View
  Features/         목표 목록·편집·여정 상세·집중 타이머
  Item.swift        이전 템플릿 저장소와의 호환을 위해 유지
Shared/             ActivityAttributes, 위젯 스냅샷, 공유 저장·읽기, 시간 표시
WaypointWidgets/    홈 화면·StandBy 위젯 및 Live Activity
Configuration/      URL Scheme, 선택적 App Groups 구성
WaypointTests/      시간·관계·저장·진행률·기하학·공유 데이터 검증
WaypointUITests/    실제 목표 생성 → 출발 → 집중 → 일시정지 → 재개 → 종료
```

## 데이터와 진행 규칙

`Goal → Station → FocusSession` 관계입니다. 앱의 목표 삭제는 세션을 먼저 분리해 목표/단계 이름과 태그를 보존합니다. 기본 관계의 cascade 규칙과 편집 화면의 역 삭제는 유지합니다. 각 모델에 UUID가 있고 역의 정렬 순서를 저장합니다. 목표 시간과 실제 집중 시간을 별도로 유지합니다. 구 모델 `Item`은 삭제하지 않아 기존 템플릿 데이터를 파괴하지 않습니다.

역 상태는 대기 → 진행 중 → 도착 → 완료입니다. 역의 유효 누적 시간이 목표에 도달하면 도착하며, 다음 역으로 직접 출발할 때 이전 역이 완료됩니다. 마지막 역 도착 시 목표는 완료 상태가 됩니다. 목표를 편집하면 기록을 유지한 역의 새 시간·순서에 맞춰 역 상태를 다시 정리하며, 미달 역은 수동 출발을 기다립니다. 집중 중인 목표 편집·삭제는 잠급니다.

진행률은 `역별 min(실제 집중 시간, 목표 시간)의 합 / 전체 목표 시간`입니다. 초과 시간은 해당 역의 실제 집중 기록에 보존되고 다음 역으로 이월되지 않습니다. 세션 시간을 현재 역의 남은 시간보다 길게 설정하면 초과 집중을 기록할 수 있습니다.

## 타이머와 복구 정책

1. 시작 시 `startedAt`, `activeSince`, `plannedSeconds`를 즉시 저장합니다.
2. 현재 시간은 `accumulatedSeconds + now - activeSince`로 계산합니다. 1초 주기는 화면 갱신과 완료 감지용이며 초를 더해 기록하지 않습니다.
3. 일시정지 시 실제 집중 구간을 저장하고 `activeSince`를 비웁니다. 재개 시 새로운 구간을 시작합니다.
4. 종료된 세션은 변경하지 않아 반복 완료 호출로 누적 시간이 중복되지 않습니다. 취소 세션은 진행률과 오늘 집계에서 제외됩니다.
5. 집중 구간을 날짜 경계와 교차 계산하므로 자정을 넘긴 세션과 일시정지 구간을 정확하게 구분합니다.
6. 앱 종료/강제 종료 중에도 마지막 저장 상태가 실행 중이면 **설정한 세션 종료 시각까지 집중이 계속된 것으로 취급**합니다. 일시정지는 그대로 유지합니다. 재실행 시 만료된 세션을 정확한 예약 종료 시각으로 완료 처리합니다.
7. 동시에 하나의 세션만 허용합니다. 복원 중 충돌 기록이 발견되면 가장 먼저 시작한 세션을 유지하고 나머지는 취소합니다.
8. 저장 실패는 rollback 후 사용자에게 알립니다. 저장소 초기화 실패 시 기존 데이터를 삭제하거나 임시 저장소로 바꾸지 않습니다.

백그라운드에서 앱 코드가 매초 실행되거나 예약 시각에 실행될 것을 가정하지 않습니다. 활성 앱은 주기적으로 완료를 감지하고, 백그라운드/강제 종료 상태의 저장 확정과 다음 역 상태 반영은 복귀 시 이루어집니다.

## Live Activity · Dynamic Island · StandBy

공유 `FocusAttributes.ContentState`는 Codable/Hashable/Sendable이며, 목표·구간·역·남은 시간·시작/종료 날짜·정차/종료 상태·진행률을 전달합니다. ActivityKit 객체는 동시성 작업 안에서 처리하고 전환을 직렬화하여 빠른 정차·재개·종료 호출이 뒤바뀌지 않게 합니다.

- 날짜 범위 기반 `Text(timerInterval:)`과 `ProgressView(timerInterval:)`을 사용합니다. 매초 ActivityKit 업데이트를 호출하지 않습니다.
- 상태 변화와 앱 복귀 시 동기화하고, 종료 시 최종 상태를 보낸 뒤 60초 후 제거하도록 요청합니다.
- 예약 종료를 `staleDate`로 전달합니다. 앱이 정지된 동안 시스템이 stale 상태를 표시하면 시간을 종료한 것으로 안내하며, 기록은 앱 복귀 시 확정합니다.
- `isActivityFullscreen`으로 StandBy 전체 화면에 큰 타이머와 여정 정보를 배치합니다.
- 시스템이 Live Activity 노출, 수명, StandBy 실행 여부를 관리합니다. 앱에서 강제 실행하거나 무기한 유지하지 않습니다. 세션은 최대 8시간이며 오래 일시정지하면 Live Activity 수명이 먼저 끝날 수 있습니다.
- Live Activity 탭은 현재 집중 화면으로 이동합니다. 실시간 현황 비허용 및 시작 실패는 집중 화면에 안내합니다.
- 위젯은 최근 스냅샷과 기준 시각을 표시하며 매초 갱신하지 않습니다. 앱의 데이터 변경/생명주기 시 스냅샷을 갱신하고 재로드를 요청합니다. 일반 위젯 Timeline은 30분 이후 재로드 및 자정 초기화 항목을 제공합니다. 실제 갱신 시점은 시스템이 결정합니다.

공식 참고: [Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities), [StandBy 전체 화면 환경값](https://developer.apple.com/documentation/swiftui/environmentvalues/isactivityfullscreen).

## App Groups와 무료 계정 제한

Apple은 멤버십과 프로비저닝에 따라 Capability를 제한합니다. App Groups는 무료 Personal Team에서 사용할 수 없는 기능으로 취급하며, 이 프로젝트는 기본적으로 이를 활성화하지 않습니다. 실제 선택한 팀의 권한과 프로파일은 Xcode에서 확인해야 합니다.

App Groups를 사용할 수 없으면 앱 본체와 로컬 ActivityKit 구성은 그대로 유지되지만 **일반 위젯은 앱의 목표 데이터를 공유할 수 없습니다.** 위젯에 설정 필요 상태를 표시하고, 가짜 데이터나 비공식 공유 경로로 대체하지 않습니다. 대안은 앱 안의 여정 화면·Live Activity를 사용하거나, App Groups 사용 가능한 멤버십으로 전환하는 것입니다.

사용 가능한 팀에서는 다음을 설정합니다.

1. Developer 계정에서 고유한 App Group을 등록하고 앱 및 위젯 App ID 양쪽에 할당합니다.
2. `Configuration/AppGroups.xcconfig`의 `WAYPOINT_APP_GROUP_ID`를 등록한 ID로 바꿉니다.
3. Xcode 프로젝트 Info → Configurations에서 **앱과 위젯 타깃의 Debug/Release** Base Configuration을 `AppGroups.xcconfig`로 지정합니다. 테스트 타깃에는 지정하지 않습니다.
4. 두 타깃의 Signing & Capabilities에 같은 App Group이 나타나고 프로파일에 포함되는지 확인합니다. 이 설정은 `CODE_SIGN_ENTITLEMENTS`와 공유 ID Info.plist 값을 양쪽에 전달합니다.
5. 앱을 실행해 목표를 저장한 뒤 위젯을 추가하고 공유 데이터를 확인합니다.

서명 자산을 임의로 생성하거나 계정 Capability를 변경하지 않습니다.
공식 참고: [지원 Capability](https://developer.apple.com/help/account/reference/supported-capabilities-ios), [App Groups 설정](https://developer.apple.com/documentation/xcode/configuring-app-groups).

## 검증 명령

터미널 기본 도구 경로를 변경하지 않고 Xcode를 명령에만 지정합니다.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project Waypoint.xcodeproj -scheme Waypoint -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/WaypointBuild CODE_SIGNING_ALLOWED=NO build

DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project Waypoint.xcodeproj -scheme Waypoint \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' \
  -derivedDataPath /tmp/WaypointBuild CODE_SIGNING_ALLOWED=NO test
```

테스트는 in-memory 저장소 및 별도의 임시 디스크 저장소를 사용합니다. UI 테스트의 `-ui-testing` 인자는 메모리 저장소를 쓰고 ActivityKit/위젯 외부 연동을 비활성화하므로 개인 기록을 수정하지 않습니다. 이 인자는 일반 실행에는 넣지 마세요.

## 실기기에서 확인할 항목

- iPhone 17 Pro에서 기본·큰 글씨·VoiceOver·다크 모드·동작 줄이기의 레이아웃.
- 1분 세션의 잠금·백그라운드·강제 종료·재실행·일시정지 복원, 자정 경과 기록.
- Dynamic Island compact/minimal/expanded, 잠금 화면, 비허용 상태, 탭 후 집중 화면 이동.
- 충전 중 가로 거치 StandBy의 전체 화면 Live Activity 및 일반 위젯.
- App Groups 설정 가능한 계정에서 앱/위젯 실제 공유, 삭제·수정 후 갱신, 공유 파일 읽기 실패 안내.
- 앱과 확장 모두의 실기기 프로파일·서명. 시뮬레이터 성공은 실기기 서명/Capability 성공을 뜻하지 않습니다.
- iOS 18 런타임은 로컬에 설치되어 있지 않아 최소 지원 버전의 실제 실행도 별도로 확인해야 합니다.

## 이후 개선

실기기 피드백을 바탕으로 접근성과 StandBy 시각화를 다듬고, 앱 아이콘·String Catalog 지역화·정식 스키마 마이그레이션 계획·대량 역 편집을 확장할 수 있습니다. App Intents로 외부에서 세션을 제어하는 기능은 현재 범위에 포함하지 않았습니다.

## 이번 구현의 검증 결과 (2026-10-28)

| 항목 | 결과 |
| --- | --- |
| Xcode | 27.1 (27A9275) |
| 앱/위젯 최소 버전 | iOS 18.0, iPhone 전용, Swift 6 |
| Debug 및 Release Simulator 빌드 | 성공, Widget Extension 임베딩 확인 |
| 테스트 환경 | iPhone 17 / iOS 27.0 Simulator |
| Swift Testing | 17개 통과 |
| UI 테스트 | 1개 통과: 목표 생성부터 집중 종료까지 |
| UI 확인 | 테스트 스크린샷에서 여정 상세·정차 타이머 레이아웃 확인 |
| 실기기 서명 빌드 | 실패: 앱과 위젯의 iOS App Development 프로파일 없음 |
| App Groups | 기본 비활성, 실제 계정 Capability 및 기기 공유 미검증 |
| iOS 18 / iPhone 17 Pro | 해당 런타임·기기가 없어 실행 미검증 |

테스트는 날짜 경과·반복 정차/재개·자동 종료·취소·중복 세션·초과 집중·수동 다음 역 출발·역 편집과 정렬·cascade 삭제·디스크 복원·자정 집계·Activity 상태 직렬화·스냅샷 손상·곡선 좌표 및 복원 후 취소 회귀를 포함합니다.

최종 결과 파일은 `/private/tmp/WaypointTests-complete.xcresult`, 빌드 로그는 `/private/tmp/WaypointRelease-complete.log`입니다. 임시 산출물은 Git에 포함하지 않습니다.

검토한 경고: App Intents 미사용으로 인한 메타데이터 추출 생략 메시지는 초기 검증에서 발생했으며 해당 기능을 추가하지 않아도 빌드는 가능합니다. Xcode/Simulator의 SDK 빌드 번호 파싱(`invalidDigitCount`), debugger version, 접근성 런타임 중복 클래스 진단도 관찰됐으나 최종 테스트는 성공했습니다. 시스템 런타임 파일은 수정하지 않았습니다.

## UX 개선

GPT-6.1 Terra의 리뷰를 반영해 홈 대시보드, 집중 승차권과 한 번에 출발하는 흐름, 고정된 타이머 조작부, 상황별 집중 결과 화면을 추가했습니다. 시간은 프리셋이나 숫자로 설정하며, 처음에는 목표 이름만 입력해도 기본 역으로 시작할 수 있습니다. 구체적인 문제와 변경 이유는 [디자인 리뷰](Docs/DesignReview.md)에 정리했습니다.

후속 논의에서는 운행 중 닫기 대신 화면 유지에 집중하도록 바꾸고, 실제 세션 진행률로 Live Activity의 표시 의미를 통일했습니다. 새 앱 아이콘을 적용했습니다. 자유 집중·플랜·여러 태그·일/주/월 통계의 다음 구현 방향은 [기능 정리](Docs/ProductDirection.md)에 있습니다. Dynamic Island 시스템 캡처의 검은 영역 문제는 아직 실제 콘텐츠 표시 검증이 완료되지 않았으므로 [검증 결과](Docs/DesignReview.md)를 확인해 주세요.

## 여러 목표와 다음 집중, 시작 알림

여러 목표를 함께 관리하면서 실행·일시정지 상태의 집중은 전체에서 하나만 유지합니다. 결과 화면에서 같은 역에 이어서 집중하거나, 다음 역으로 직접 출발하거나, 도착한 역에서 한 번 더 집중할 수 있습니다. 기존 기록을 초기화하지 않습니다. 집중 중의 ‘시간 추가’와 역 자체의 ‘목표 시간 추가’는 별도 행동입니다.

목표 생성·편집의 ‘출발 약속’에서 시작 시각과 1회 로컬 알림을 설정합니다. 알림 권한을 거부해도 목표는 저장되고, 알림을 탭해도 타이머가 자동 실행되지 않습니다. 수정·삭제·직접 출발 시 예약을 갱신합니다. 구체적인 동작과 후속 범위는 [기능 정리](Docs/ProductDirection.md#플랜의-다음-운행과-출발-약속-2026-10-28-구현)에 정리했습니다.

이번 추가 기능은 iPhone 17 / iOS 27.0 Simulator에서 로직·저장소 테스트 31개로 검증했습니다. 한 번만 실행되는 알림 요청 구성, 권한 거부 후 복구, 예약 수정·삭제·직접 출발 시 제거, 여러 목표의 단일 실행 제한, 반복 집중 기록 보존, 시간 추가와 만료 처리를 포함합니다. 시스템 권한 응답은 주입한 알림 클라이언트로 검증하며, 실제 기기에서 알림 수신·알림 탭·Focus 모드·앱 종료 상태의 동작은 별도로 확인해야 합니다. 기존 저장소에서의 실제 버전 업그레이드도 실기기 검증 항목입니다.

추가 검증 결과: Debug/Release Simulator 빌드 성공, UI 시나리오 4개(기본 생성·출발·종료, 최대 글씨 조작, 시간 연장 후 같은 화면에서 이어서 출발, 알림 권한 없이 시작 시각 저장) 통과. 출발 약속·결과·최대 글씨 화면의 첨부 캡처를 확인했습니다. 로직 테스트 결과는 `/private/tmp/WaypointContinuationFinal.xcresult`, UI 최종 결과는 `/private/tmp/WaypointScheduleUI.xcresult` 및 `/private/tmp/WaypointContinueRetest.xcresult`, Release 로그는 `/private/tmp/WaypointContinuationReleaseFinal.log`입니다.

## 스플래시와 한국어 레이아웃 리뷰

차창과 연속 철로를 단순한 벡터로 정리한 iOS 시작 화면을 추가했습니다. 라이트·다크 배경을 지원합니다. 후속 요청에 따라 정적 시작 화면 직후 약 1.2초 동안 두 레일과 가로 침목을 그리는 앱 내부 애니메이션을 추가했습니다. 동작 줄이기·기존 집중 복원·알림 링크 진입에서는 생략합니다. 긴 한글 본문은 단어 우선으로 줄바꿈하며, 큰 글씨에서 요약·시간표·버튼의 배치를 조정했습니다. 발견한 문제와 캡처 검증 결과는 [한국어 UI 리뷰](Docs/UITextReview.md)에 있습니다.


## 자유 집중과 전체 UI 정리

첫 화면에서 시간만 고르고 시작할 수 있습니다. 자유 집중은 목표와 역 없이 독립 저장되며, 기존 목표 집중과 단일 실행 제한·정차/재개·시간 연장·복원을 공유합니다. 집중/목표/기록 탭으로 나누고 상단 안내·앱 이름·플러스와 긴 설명 문구를 제거했습니다. GPT-6.1 Terra와 검토해 숫자 중심의 계층, 녹색 강조색, 큰 글씨 조작을 정리했습니다.

잠금 화면 소형 위젯(accessory 원형/직사각형/한 줄)을 추가했고 홈 화면·StandBy 위젯 및 Live Activity와 공용 표시 컴포넌트를 사용합니다. 디자인 미리보기는 샘플 데이터이며 실제 시스템 캡처가 아닙니다. 실제 기록 공유에는 App Groups 설정이 필요하고, 실제 Dynamic Island의 검은 캡처 문제는 별도 검증 대상으로 남습니다. 구현·시각 리뷰·검증 범위는 [자유 집중 및 시스템 화면 리뷰](Docs/FreeFocusReview.md)에 정리했습니다.

## 흰색 기본 테마와 다음 개발 항목

앱·홈 위젯·잠금 Live Activity는 흰색 기본 바탕과 시스템 다크 모드를 지원합니다. StandBy는 어둡게 유지하며 Dynamic Island 배경은 iOS 제약상 검은색입니다. UI 시나리오 6개 및 Debug/Release Simulator 빌드를 확인했습니다. 종료 알림·위젯 실제 연동·기록 보존부터 여러 태그·기간별 통계까지 필요한 작업과 완료 기준을 [추가 개발 목록](Docs/DevelopmentBacklog.md)에 정리했습니다.

## 목표·기록 관리와 여러 태그 (2026-10-29)

목표 아이콘 선택, 목표 상세의 삭제, 단계/목표 조기 완료, 기록별 삭제를 지원합니다. 조기 완료는 진행 상태만 완료로 만들며 실제 집중 시간을 늘리지 않습니다. 여러 태그를 목표 기본값과 자유/목표 집중에 적용하고, 과거 기록의 태그를 편집하거나 태그로 기록 목록을 거를 수 있습니다. 일·주·월 태그 통계와 전역 태그 이름/색 변경은 후속입니다. 스플래시의 두 세로 레일과 가로 침목은 아래에서 위로 나타납니다.

목표 집중은 남은 시간을 기본으로 시작하며 1분 미만도 정확히 이어집니다. 메인의 장식 아이콘은 제거했고 창 아래 기차가 집중 진행률을 표시합니다. 나의 노선은 긴 역 이름을 생략하지 않는 세로 철로이며, 예상 시간(조기 완료 후 실제 시간)에 따라 구간 길이가 달라집니다.

## 시스템 표시와 위젯 연결 (2026-10-30)

시뮬레이터의 공유 그룹은 앱·확장에 자동 적용됩니다. 실기기는 지원되는 팀의 App Group 등록 및 양쪽 타깃 서명이 별도로 필요합니다. 선택 설정은 `Configuration/AppGroups.xcconfig`입니다. 자세한 검증 범위는 [자유 집중 리뷰](Docs/FreeFocusReview.md)에 있습니다.

Dynamic Island는 축소·확장 모두 남은 시간을 분으로 표시합니다. 전체 화면 StandBy의 Live Activity는 KTX에서 따온 기차로 최근 진행 위치를 표시합니다. 기차 위치는 앱이 보낸 실시간 현황 업데이트로 갱신되고, iOS가 앱 실행을 멈춘 동안에는 시간과 진행선이 계속 갱신됩니다. 시계와 나란히 보려면 StandBy의 위젯 화면에서 한쪽을 길게 누르고 **Waypoint → 현재 집중** 소형 위젯을 추가합니다. 이 위젯은 홈 화면에도 추가할 수 있으며, 진행 중인 세션을 탭하면 집중 화면이 열립니다.
