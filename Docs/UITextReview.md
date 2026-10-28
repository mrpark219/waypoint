# 스플래시와 한국어 UI 리뷰 · 2026-10-28

## 반영한 디자인

시작 화면은 기존 아이콘의 차창과 두 줄 철로를 간결한 벡터로 재구성했습니다. 아이보리 배경, 짙은 창, 작은 Waypoint 워드마크만 남겼습니다. 다크 모드에서는 배경과 워드마크가 시스템 외형을 따릅니다. 심볼 아래쪽에서도 두 레일이 이어집니다.

`LaunchScreen.storyboard`를 실제 iOS Launch Screen으로 지정했습니다. Auto Layout으로 심볼 크기와 중앙 배치를 정하고, 이 리뷰 시점에는 앱에 별도 재생 애니메이션을 넣지 않았으며, 이후 사용자 요청에 따른 철로 애니메이션은 아래 후속 항목에 기록했습니다. 테스트용 시작 화면 미리보기도 이 storyboard 자체를 읽습니다. 실제 시작 화면의 표시 시간과 캐시는 iOS가 관리합니다.

## 리뷰에서 발견한 문제와 수정

| 영역 | 발견한 문제 | 반영 |
| --- | --- | --- |
| 홈·승차권·결과 | 긴 한글 문장이 음절 단위로 이어져 읽기 불편함 | 시스템 `hangulWordPriority` 기반의 `KoreanText`로 단어 우선 줄바꿈 |
| 홈의 요약 카드 | 최대 글씨에서 ‘오늘 / 의 / 집중’처럼 짧은 항목도 쪼개짐 | 접근성 글씨 크기에서는 두 항목을 세로로 배치, 제목 영역 확대 |
| 목표 목록 제목 | 큰 글씨에서 제목과 추가 버튼이 가로 공간을 나눠 가짐 | 접근성 글씨에서는 제목·추가 버튼을 서로 다른 행에 배치 |
| 집중 승차권 | 긴 시작 버튼이 임의 위치에서 줄바꿈될 수 있음 | 큰 글씨에서 ‘25분 / 집중 시작’처럼 의미 단위로 줄바꿈 |
| 집중 화면 | 출발·종료 예정 시각을 한 행에 고정해 큰 글씨에서 공간 부족 | 여유가 없으면 시간표를 두 행으로 배치 |
| 여정 상세 | 복귀 버튼 문구가 길어짐 | ‘집중으로 돌아가기’로 간결하게 수정 |
| 출발 약속 | 알림 설명이 긴 문단으로 표시됨 | 안내 문단에 단어 우선 줄바꿈과 Dynamic Type 적용 |
| 실시간 현황 | StandBy의 긴 역 이름과 안내문이 좁은 영역에서 음절 단위로 줄바꿈될 수 있음 | 이름은 한 줄·가운데 말줄임, 안내는 짧은 문구로 정리 |

`KoreanText`는 UIKit의 기본 조판을 사용하고 원문에 숨은 공백이나 결합 문자를 삽입하지 않습니다. Dynamic Type과 시스템 글자색을 따르며 VoiceOver에는 원문을 전달합니다. 일반 본문은 높이를 늘려 보여주고, 내비게이션 바·실시간 현황처럼 면적이 제한된 곳은 의도적으로 말줄임을 허용합니다. 전체 목표 이름은 앱 본문에서 확인할 수 있습니다. 화면보다 긴 공백 없는 사용자 입력은 시스템의 불가피한 줄바꿈 또는 제한 영역의 말줄임 대상입니다.

## 검증 범위

긴 목표 이름 ‘나만의 앱을 완성하고 꾸준히 성장하기’를 사용해 홈 → 상세 → 승차권 → 집중 → 결과를 기본 글씨와 최대 접근성 글씨로 실행합니다. 스크린샷을 직접 확인하며, 버튼의 존재뿐 아니라 실제 출발과 종료도 UI 테스트로 확인합니다. 큰 글씨에서는 본문을 스크롤해서 읽고 주요 집중 조작은 하단에 유지하는 방식입니다.

시작 화면 라이트·다크, 공용 Live Activity 레이아웃 갤러리의 7개 상태, 시작 시각 저장도 검증합니다. 갤러리는 시스템 Dynamic Island의 직접 캡처와 구분합니다. 이전에 기록한 실제 시스템 Dynamic Island의 검은 캡처 문제는 이번 한국어 조판 수정으로 해결됐다고 간주하지 않습니다.

참고: [Apple 한국어 단어 우선 조판](https://developer.apple.com/documentation/uikit/nsparagraphstyle/linebreakstrategy-swift.struct/hangulwordpriority), [Apple Launch Screen](https://help.apple.com/xcode/mac/current/en.lproj/dev765148f31.html).

## 확인 결과

- iPhone 17 (402pt), iPhone 17e (390pt) / iOS 27.0 Simulator에서 기본 및 최대 접근성 글씨의 한국어 흐름을 확인했습니다.
- 로직·저장소 테스트 31개 통과: `/private/tmp/WaypointKoreanNarrow.xcresult`.
- UI 시나리오 5종 통과: 기본 집중 흐름, 긴 한글 목표의 기본/최대 글씨 흐름, 시작 화면 라이트/다크, 실시간 현황 갤러리 7개 상태, 시작 시각 저장.
- 큰 글씨 요약 카드의 수정 후 캡처에서 ‘오늘의 집중’과 ‘도착한 역’이 온전하게 표시되는 것을 확인했습니다. 시작 화면의 다크 배경·흰 워드마크와 최종 철로 심볼도 확인했습니다.
- 최종 한국어/스플래시 캡처: `/private/tmp/WaypointSplashScreensFinal.xcresult`, 갤러리·예약 설정: `/private/tmp/WaypointSplashFinalPass.xcresult`.
- Debug 및 Release Simulator 빌드 성공. Release 앱에 `LaunchScreen.storyboardc` 포함 및 `UILaunchStoryboardName` 설정을 확인했습니다. Release 로그: `/private/tmp/WaypointSplashRelease.log`.
- 테스트는 메모리 저장소와 별도 시뮬레이터를 사용했습니다. 사용자가 실행 중인 iPhone 18 Pro의 데이터는 건드리지 않았습니다. 실제 기기의 VoiceOver 읽기·iOS 18 실행·시스템 Dynamic Island 표시는 별도 확인 대상입니다.


## 후속 요청: 철로가 그려지는 시작 애니메이션

사용자 요청으로 정적 시작 화면의 심볼을 빈 차창으로 바꾸고, 앱 내부에서 두 레일이 약 0.6초에 걸쳐 그려진 다음 다섯 가로 침목이 위에서 아래로 차례로 나타나도록 했습니다. 약 1.2초 후 0.18초 페이드로 홈에 연결합니다. 로딩을 기다리는 척하는 진행 표시가 아니라 정해진 길이의 시작 연출입니다.

앱을 처음 열 때만 재생하고, 다른 앱에서 복귀할 때 반복하지 않습니다. 실행·일시정지 중인 집중의 복원, 외부 URL·알림 진입, 앱이 비활성화되는 상황에서는 연출을 생략합니다. 시스템의 ‘동작 줄이기’를 켜면 즉시 홈으로 이동합니다. 시작 화면이 떠 있는 동안에도 기록 복원은 진행됩니다.

- UI 테스트 3개 통과: 애니메이션 후 홈 진입·복귀 시 재생 방지, 동작 줄이기·도형 단계별 캡처, 기존 목표 생성→집중→기록 후 종료.
- 결과: `/private/tmp/WaypointAnimatedLaunchPass.xcresult`.
- Debug 및 Release Simulator 빌드 성공: `/private/tmp/WaypointAnimatedRelease.log`.
- 실제 iPhone 17 Simulator 화면 녹화의 프레임에서 두 레일이 그려지는 중간 상태, 가로 침목이 모두 생긴 상태, 홈 전환을 확인했습니다. 영상: `/private/tmp/WaypointLaunchAnimation-iPhone17.mp4`.
- 단계별 정지 화면은 실제 애니메이션과 같은 SwiftUI 도형을 사용합니다. 일반 UI 테스트에서는 시작 연출만 생략해 화면 검증을 안정적으로 유지하며, 전용 테스트에서는 실제 시작 연출을 실행합니다.
- iOS 정적 Launch Screen과 앱 내부 연출을 구분하는 근거: [Apple 시작 화면 설정](https://developer.apple.com/documentation/xcode/specifying-your-apps-launch-screen).
