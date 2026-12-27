# CLAUDE.md — TOTALLY EARTHLING! (Godot 4.7.2 3인 비대칭 협동 게임 가이드)

이 저장소는 **Godot 4.7.2 (Forward+, Vulkan)** 기반의 3인 1인칭 감각 비대칭 협동 게임 **《TOTALLY EARTHLING! (트렌치코트 3인조의 생일 선물 배달 작전)》** 프로젝트입니다.

코드를 수정하거나 검증할 때는 반드시 아래의 **현행 확정 규칙과 아키텍처**를 기준으로 작업하세요(초기 9상품 프로토타입이나 제거된 계산대 문양 암호 규칙으로 되돌리지 말 것).

---

## 1. 로컬 실행 및 검증 환경 (Windows)
- **프로젝트 경로**: `C:\Trenchcoop` (브랜치: `feat/totally-earthling`)
- **Godot 4.7.2 콘솔 실행 파일**:
  `C:\Users\kohju\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`
- **Blender 5.3 실행 파일**:
  `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`
- **표준 자동 검증 러너 (`tools/goal.ps1`)**:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/goal.ps1 lint -Phase 4
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/goal.ps1 audit -Phase 4
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/goal.ps1 typecheck -Phase 4
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/goal.ps1 orders -Phase 4
  ```
  - 모든 QA 실행은 `.tmp/qa-user`로 `APPDATA`를 격리하여 플레이어 세이브(`user://trio.cfg`)를 오염시키지 않습니다.

---

## 2. 현행 핵심 게임 설계 (회귀 금지 기준)

### 아트 & UI 방향
- ***PEAK*** × ***BOMBANANA!*** 스타일의 화사한 카툰 3D 비주얼 + 크림 양피지·굵은 잉크 테두리 스티커 UI (`scripts/Sticker.gd`).
- **이모티콘(Emoji) 사용 금지** — 모든 역할·촉감·돌발·표정·체크 아이콘은 `assets/icons/*.svg`를 사용합니다.
- 영어(`en`) 기본 실행, 한국어(`ko`) 즉시 전환 지원 (`scripts/GameProfile.gd`, `scripts/English.gd`).

### 1단계 지구마트: 72종 상품 추리 및 제출 루프
- **진열 구조 (`scripts/StockPlan.gd`)**: 3구역(냉장·간식·음료) × 진열대 2개(A–F) × 3단 × 4열 = **72개 상품** (18브랜드 × 4맛).
- **18 / 9 / 12 → 3 → 1 후보 수렴**:
  - **머리 (`[1]` HEAD, 후보 18개)**: 진열대별 주문 그림 3장 열람. `X`를 누른 채 좌클릭 드래그·휠로 상품을 3D 회전/확대해 앞면 브랜드·옆면 추가 재료·뒷면 `LOT` 번호 확인 (`scripts/PackInspection.gd`). `Q/E/F`로 콧수염·눈·입 위장 복구, `Z`로 칸 핀/의견 공유.
  - **몸통 (`[2]` ARMS, 후보 9개)**: 상품 외형과 그림자가 숨겨지고 모든 상품이 동일한 중립 구름(`scripts/MysteryCloud.gd`)으로만 표시됨. 사전 `R` 도장 없이 **좌클릭 0.65초 홀드(`scripts/GloveProbe.gd`)로 즉시 집기**. 든 상태에서 좌클릭 좌우 문지르기(표면 마찰)·상하 들기(무게/손목 처짐)·빠른 왕복 흔들기(다리용 소리 발생), 우클릭 0.25초+ 쥐기(탄성·온도 서리/맥동)로 감별 (`scripts/GloveSense.gd`). `Shift` 손 숨기기/물건 보호, `G` 반납 및 벨트 놓기.
  - **다리 (`[3]` LEGS, 후보 12개)**: 매장 시야 완전 차단(`BOOT_LAYER` 운동화만 표시). `WASD` 이동·회전, `Q/E` 옆걸음, `Space`/`C` 높이 조절, `F` 반경 8m 진동 소나(3초 쿨타임). `X`로 주문 소리를 듣고 몸통이 상품을 흔들 때만 들리는 6종 공명음(`scripts/ParcelFoley.gd`, `scripts/ParcelRelay.gd`)과 비교.
- **운반·위기 대응·계산대 제출**:
  - 급회전·충돌 시 균형(`balance`)이 흔들리며 놓치면 자동 반납 + 의심 `+10%`.
  - 상품을 든 채 순찰 직원과 마주치면 위장 인사(`scripts/CoverAct.gd`: 머리 `R` 인사 + 몸통 `Shift` 손 숨기기 + 다리 `C` 낮추기)로 의심 `14%` 완화 가능.
  - **계산대 제출 (문양 암호 없음)**: 몸통 `G` 벨트 놓기 → 직원 바코드 스캔 → 다리 `F` 벨트 고정 + 머리 `Q/E/F` 빨간 표정 복구 → 몸통 `F`/좌클릭 최종 제출 → **2.8초** 로봇 심사(`scripts/CrewRelay.gd`: 승인 시 자동문 개방, 반려 시 어긋난 역할만 안내하고 의심 `+18%`).

### 캠페인·보너스·돌발·AI·멀티플레이
- **연속 작전**: 합동 연습(24상품, 무제한/무의심) → 1단계 지구마트 → 2단계 냉동 물류센터(`scripts/FrostHall.gd`) → 3단계 궤도 우주항(`scripts/OrbitDock.gd`, `scripts/FieldMission.gd`). 완주 시 보너스 **달빛 세탁소**(`scripts/EncoreHall.gd`, `scripts/EncoreMission.gd`) 해금.
- **돌발 상황 (`scripts/Mishaps.gd`)**: 스테이지별 3종씩 총 9종 위기 카드. `B` 키 릴레이/동시 대응 및 정지·자세·보호막 회피, 성공 시 9종 돌발 스티커 수집.
- **솔로 & AI 동료 (`scripts/BotCrew.gd`)**: 일반 솔로(`1/2/3` 시점 전환, `Tab` 이동 모드 전환) 및 1역할 전담 + 2역할 오프라인 AI 동료 테스트 지원.
- **호스트 권위 멀티플레이 & 음성**: ENet UDP `7777`(방 검색 `7778`), 사전 인증 핸드셰이크(`TC1|...`), 임시 UPnP 포트 매핑(`scripts/InternetInvite.gd`), 선택적 GodotSteam 브리지(`scripts/SteamRooms.gd`), 내장 16kHz 컴팬딩 8비트 PTT 음성 채팅(`scripts/VoiceChat.gd`, `V` 키).

---

## 3. Godot 4.7.2 기술 및 렌더링 규칙
1. **비주얼 레이어 (`layers` / `cull_mask`)**:
   - `1`: 공통 배경·매장 구조물·직원
   - `2`: 다리 소나 전용 레이어
   - `4`: 몸통 전용 장갑·중립 구름 (`cam_arms.cull_mask = 5`)
   - `8`: 머리 전용 위장 소품·외곽선 렌즈 (`cam_head.cull_mask = 25` = `1 | 8 | 16`)
   - `16`: 머리/로비 전용 실제 상품 패키지·라벨·마스코트 (`_lobby_cam.cull_mask = 17`)
   - `32` (`EXTERIOR_LAYER`): 외부 3인칭 코트(`_disguise`), 1인칭 세 카메라 모두에서 제외
   - `64` (`BOOT_LAYER`): 다리 전용 1인칭 운동화 (`cam_legs.cull_mask = 64`)
2. **런타임 에셋 로더 & 스크립트 규칙**:
   - 에디터 `--import` 없이도 즉시 실행되도록 `VisualAssets.gd`가 GLB/PNG/SVG/셰이더를 로드하며, 전역 `class_name` 대신 `preload("res://scripts/...")` 상수를 사용합니다.
   - `GameProfile.gd`는 `; trio-v1 sha256 ` 해시 헤더와 `.tmp` → `.bak` 원자적 교체로 세이브 무결성을 검증합니다.
