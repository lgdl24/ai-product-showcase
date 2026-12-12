# Selected product projects | 이규동

AI와 협업해 만든 실제 앱과 제품 기획의 공개용 증빙입니다. 상세 소개, 스크린샷 및 검증 자료를 한곳에서 볼 수 있습니다.

[프로젝트 소개 페이지](https://lgdl24.github.io/ai-product-showcase/)

## P2J iOS

개인 일정·할 일 관리 앱 (SwiftUI, 2026.04–05). 일정과 상황별 알림 조건을 구체화하고, 생성한 앱을 실행하면서 수정 요청을 반복했습니다.

- 실제 iPhone 시뮬레이터 화면: [오늘·일정](p2j-today.jpg), [활동 리포트](p2j-summary.jpg)
- [실제 코드 발췌: 빠른 일정 추가 파서](P2J-QuickAddParser.swift) — 원본 앱에서 발췌한 파일이며 단독으로 빌드 가능한 프로젝트는 아닙니다.
- 원본 저장소는 비공개로 유지합니다. 출시·사용자 수는 검증하지 않았습니다.

## SpeakPocket

ChatGPT와 협업해 제작한 개인 토익스피킹 연습 앱 (SwiftUI, 2026.10). 10회차 110문항, 준비/답변 타이머, 녹음 및 복습·진행 기록.

- 실제 iPhone 시뮬레이터 화면: [학습 홈](speak-home.jpg), [문제 연습](speak-practice.jpg)
- [Xcode 프로젝트 소스 ZIP](SpeakPocket-Xcode-source.zip) (개인 서명 설정 제거)
- 실제 Swift 코드: [세션 엔진](SpeakPocket-SessionEngine.swift), [학습 기록 저장](SpeakPocket-StudyStore.swift), [데이터 검증](SpeakPocket-Verify.swift)
- [2026.12.12 검증 실행 결과](SpeakPocket-verification.txt): 데이터/저장 58개 통과. 기존 시뮬레이터 빌드 성공. 실기기 마이크·음질 및 배포 미검증.
- 문항과 이미지 자료는 자체 제작 및 AI 생성 자료이며 ETS 공식 앱 또는 공식 문제 세트가 아닙니다.

## 하루코스

UMC 11기 PM 기획 프로젝트. 함께 장소를 선택하고 일정에 합의하는 흐름을 설계했습니다.

- 탐색 설문 30명: 기본 추천 선호 23명, 장소를 고르는 과정이 번거롭다고 응답 13명.
- 기획 결정: 장소 비교를 우선하고 펫 기능을 초기 범위에서 제외. 미확인 가격과 무료를 구분하고 운영 정보의 출처를 대조.
- 개인 역할과 집계 결과만 공개합니다. 팀 내부 설계·Figma·원본 설문은 공개하지 않습니다. 실제 출시 및 운영 성과가 아닙니다.

## 추가 공개 프로젝트

- [K-Beauty Insight 구현 코드](https://github.com/lgdl24/kbeauty-insight-portfolio) · [공개 브리핑](https://lgdl24.github.io/kbeauty-insight/)
- [카드뉴스 자동화](https://github.com/lgdl24/Cardnews-automation)
- [Tenure 프론트엔드](https://github.com/Tenure-dev/Tenure_FE)
