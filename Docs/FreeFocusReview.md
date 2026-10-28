# 자유 집중과 전체 UI 리뷰

2026-10-28. 사용자 요청으로 자유 집중을 먼저 구현하고, 긴 설명 문구와 상단 ‘안내 / Waypoint / 추가’ 구성을 제거했습니다. 세계 역 연결·태그·주/월 통계는 이번 구현에 포함하지 않았습니다.

## 실제 동작

- 첫 화면은 시간 선택과 시작입니다. 15/25/50/90분 프리셋과 1~480분 휠을 지원합니다.
- 집중·목표·기록 탭을 나눴습니다. 목표 생성은 목표 탭으로 옮겼습니다.
- 자유 집중은 Goal이나 Station을 생성하지 않는 독립 FocusSession입니다. 기존 optional 관계를 활용해 저장 필드나 관계 스키마를 바꾸지 않았습니다.
- 실행·일시정지 상태의 집중은 자유/목표 전체에서 하나만 허용합니다. 메모리의 active 값과 저장소를 함께 확인합니다.
- 실제 집중 시간만 누적하고 일시정지 시간은 제외합니다. 연장·취소·앱 재실행 복원·만료 시 예정 시간 제한을 기존 타이머와 공유합니다.
- 한 번 더 집중하면 새 세션으로 저장합니다. 자유 집중은 목표 삭제와 무관하게 보존됩니다.
- 기록 탭은 목표/자유 집중을 합쳐 오늘의 합계와 개별 기록을 표시합니다. 취소는 집계와 기록 목록에서 제외합니다. 기간별 통계는 후속 기능입니다.
- 위젯 링크는 집중 홈을 열고, 진행 중인 세션이 있으면 해당 집중으로 이동합니다. 자동으로 새 집중을 시작하지 않습니다.

## GPT-6.1 Terra와 검토한 내용

사용자가 지정한 GPT-6.1 Terra로 전체 UI와 시스템 화면을 리뷰하고 후속 캡처를 다시 확인했습니다.

| 발견 | 반영 |
| --- | --- |
| 큰 카드·빈 공간·버튼이 분리돼 투박하게 보임 | 홈의 흰 대형 카드를 제거하고 작은 심볼·타이머 숫자·프리셋을 같은 흐름으로 배치 |
| 격려/설명 문구가 동작보다 많음 | ‘시작’, ‘계속’, ‘저장됨’ 등 상태와 동작 위주로 축약 |
| 앱 녹색과 시스템 파란색이 불일치 | 깊은 녹색·민트·중립색으로 통일 |
| 실행 화면에서 진행선과 철로 그림이 중복됨 | 진행선은 제거하고 철로 그림에 VoiceOver 진행률 제공 |
| 결과에 닫기·완료가 중복됨 | 닫기를 제거하고 집중 숫자·한 번 더·완료로 구성 |
| 큰 글씨에서 선택 상태와 조작 공간이 불명확 | 프리셋 2열 배치, 체크 표시, 44pt 터치 영역, 고정 시작 버튼 |
| 큰 글씨 캡처에서 프리셋이 일부 가려짐 | 스크롤로 90분을 완전히 드러내 실제 선택하는 테스트 추가 |
| StandBy 가로 캡처가 잘림 | 기기 회전과 분리해 고정 크기 SwiftUI 캔버스로 렌더링 |

## 시스템 화면의 구현과 검증을 구분

| 표면 | 코드 | 이미지의 의미 |
| --- | --- | --- |
| Dynamic Island | compact/minimal/expanded Live Activity 구성 | 실제 컴포넌트로 만든 레이아웃 미리보기 |
| 잠금 화면 Live Activity | 남은 시간·상태·한 개 진행선 | 실제 컴포넌트로 만든 레이아웃 미리보기 |
| StandBy 위젯 | systemSmall 오늘 집중 시간 위젯, 배경 제거 허용 | 같은 TodayFocusWidgetContent를 가로 캔버스에서 렌더링 |
| 홈 화면 위젯 | 오늘 집중·집중 기록, small/medium | 실제 공용 위젯 뷰 미리보기 |
| 잠금 화면 소형 위젯 | accessoryCircular/Rectangular/Inline 새 구성 | 같은 LockFocusWidgetContent 미리보기 |

모든 미리보기에 샘플 데이터와 ‘실제 시스템 캡처 아님’을 표시합니다. StandBy의 가로 미리보기는 ImageRenderer로, 나머지는 앱 안의 공용 뷰를 UI 테스트로 캡처합니다. 별도의 이미지 생성 모델을 사용하지 않습니다. OS의 실제 마스크·배경·색조·업데이트 시점과 차이가 있을 수 있습니다. StandBy의 일반 위젯은 오늘의 누적 시간이고 실시간 카운트다운이 아닙니다. 실행 중인 타이머는 별도의 Live Activity가 담당합니다.

일반·잠금 화면 위젯의 실제 기록 공유에는 App Groups 설정과 해당 계정의 서명이 필요합니다. 공유가 없거나 읽기에 실패하면 샘플 값을 표시하지 않고 연결 필요 상태를 표시합니다. 기존 실제 Dynamic Island의 검은 시스템 캡처 문제도 해결됐다고 주장하지 않습니다.

참고: [Apple 위젯 배경 처리](https://developer.apple.com/documentation/widgetkit/displaying-the-right-widget-background), [잠금 화면 rectangular 위젯](https://developer.apple.com/documentation/widgetkit/widgetfamily/accessoryrectangular).

## 최종 검증

- iPhone 17e / iOS 27.0 Simulator: 로직·저장소 테스트 36개 통과. 자유 집중의 독립 저장·목표 삭제 후 보존·디스크 복원·정차 중 전역 실행 제한·만료·취소·위젯/Live Activity 페이로드를 검증했습니다.
- UI: 자유 집중의 임의 시간 선택→연장→정차/재개→저장→한 번 더→통합 기록, 기존 목표 집중과 이어서 집중, 긴 한글 목표의 기본/최대 글씨, 일정 저장, 다크 모드, 4개 시스템 표면 및 홈 위젯 미리보기 통과.
- 최대 접근성 글씨에서는 90분 프리셋이 고정 시작 영역 위로 완전히 드러나는지 좌표로 확인한 뒤 실제로 선택·시작했습니다. 테라가 최종 캡처의 겹침/잘림을 다시 확인했습니다.
- Debug 및 Release Simulator 빌드 성공. Release 로그: `/private/tmp/WaypointReleaseFinal.log`.
- 로직/목표/시스템 미리보기: `/private/tmp/WaypointTerraFinal.xcresult`. 자유 집중 및 다크: `/private/tmp/WaypointTerraReview.xcresult`. 최대 글씨: `/private/tmp/WaypointAccessibilityFinal.xcresult`. 홈 위젯: `/private/tmp/WaypointHomeFinal.xcresult`.
- 사용자가 확인한 ‘배경화면 위젯’의 의미는 앱 아이콘과 함께 놓는 **홈 화면 위젯**입니다. 전달할 4개는 Island / 잠금 화면 Live Activity / StandBy / 홈 화면입니다. 잠금 화면 소형 위젯은 별도 구성으로 구분합니다.
- 전달 이미지는 `/Users/mrpark219/.codex/visualizations/2026/10/28/01a1808a-57a5-7ad3-a4e7-55035d043934/waypoint-review/`에 저장했습니다. StandBy만 순수 SwiftUI 텍스트 뷰를 고정 가로 캔버스로 내보냈고, 나머지는 시스템 진행선까지 렌더링된 UI 테스트 캡처입니다.
- 미리보기의 글자색 상속으로 발생한 홈 위젯의 흰색 글자/밝은 배경 대비 문제를 수정하고 최종 캡처에서 확인했습니다.
- 실제 기기 서명·App Groups 기록 공유와 시스템 Dynamic Island의 직접 시각 검증은 여전히 별도 확인 대상입니다. 사용자 실행 중인 iPhone 18 Pro나 기존 기록은 변경하지 않았습니다.

## 후속 색상 변경

사용자 요청에 따라 앱과 홈 화면 위젯, 잠금 화면 Live Activity는 라이트 모드에서 흰색 바탕을 사용하고 다크 모드에서는 시스템 외형을 따릅니다. StandBy는 어두운 구성을 유지합니다. Dynamic Island는 iOS가 검은 배경을 고정하므로 흰색으로 바꾸지 않습니다. 잠금 화면 소형 위젯도 시스템의 단색·배경 처리를 따릅니다.

근거: [Apple Live Activities 색상 가이드](https://developer.apple.com/design/human-interface-guidelines/live-activities). 추가 개발이 필요한 기능은 [개발 목록](DevelopmentBacklog.md)에 정리했습니다.
