# Trenchcoop · 목표 진행표

- [x] Phase 0 저장소 기준선과 자동 검증 — `.tmp/p0-{audit,orders,typecheck,lint,build}.log` GLB 44·WAV 9, 240/1200 시드×2, 스크립트 73개와 리소스 437개, 전부 exit 0.
- [x] Phase 1 작전·재시도·난이도·저장과 복구 — `.tmp/p1-{curve,patrol,profile,run,walk,edge,typecheck,lint,build}.log` 난이도 3종·저장 40건·솔로/3인 순찰·전 단계·기록 재열기 exit 0.
- [x] Phase 2 캐릭터·장소·조명·후처리 — `.tmp/p2-{audit,orders,walk,visuals,typecheck,lint,build}.log` GLB 45·부착 13·공간 7·카메라 14·캡처 22·PCK 438 exit 0.
- [x] Phase 3 충격 피드백·풀·음악과 효과음 — `.tmp/p3-{effects,audio,foley,score,voice,walk,edge,patrol,typecheck,lint,build}.log` 3틱·VFX 58/82 재사용·효과음 42+33·블립 4화자·음악 10상태 exit 0.
- [ ] Phase 4 PC 조작·성능·충돌·통합 실행

| 항목 | 보존할 기준과 확인 방법 |
|---|---|
| 플레이타임 | CrewRelay.SECONDS의 무제한·240초·150초, REVIEW_SECONDS 2.8초, 준비 24개·마트 72개, 냉동·궤도 각 3개소. 선택 난이도 하한·실패 누적·최고 기록과 재실행 검사 |
| 메시 | assets/models 전체 GLB의 파트·정점·재질을 계수. 삼총사와 변장·장갑·신발, 점원·순찰 두 명·로봇·진열 캐릭터, 로비·준비·연습·이동·마트·냉동·궤도를 실제 인스턴스로 검사 |
| 화면 | 역할별 가시 레이어와 카툰 질감 보존. 광원·Filmic·SSAO·glow·색 보정 및 장면별 패스 실측, Vulkan 캡처 |
| 오디오 | 24 kHz, 38.4초 동기화 9트랙, 기존 폴리 20종 33변형과 40 ms 블립. 이벤트별 요청·재생, 상태 전환·볼륨·음소거 검증 |
| VFX·성능 | 충돌 충격 정지·반동·흔들림, 버스트·링 풀. 실제 순찰 다수와 동시 VFX, 렌더된 프레임 16.6 ms 예산, 재사용·충돌 수치 기록 |

## Commands

루트에서 `pwsh -File tools/goal.ps1 <작업> -Phase <번호>` 실행. 각 기록은 `.tmp/p<번호>-<작업>.log`에 보존한다.

- 모든 단계에서 audit / typecheck / lint / build 중 적용 항목을 실행한다. build는 tools/build_windows.ps1의 내보내기·PCK 대조·부팅을 포함한다.
- Phase 1은 profile / run / walk / edge, Phase 2는 visuals, Phase 3은 effects / score / audio, Phase 4는 smoke / restart / stress / collision 및 회귀 검사를 실행한다.

## Decisions

- 기존 작전의 전투는 순찰 직원과의 탐지·위장 방어 및 충돌·회피로 검증한다. 전투 전용 룰을 더하면 GAME_DESIGN.md의 비대칭 잠입 루프가 달라진다.
- 플레이타임은 기존 단계별 제한과 실제 누적 기록을 검증한다. 세션 체크포인트의 유효 범위는 GAME_DESIGN.md의 재도전 규칙을 따른다.
- 성능 기준은 기본 1366×768 Vulkan에서 워밍업 후 실시간 프레임 평균과 p95 모두 16.6 ms 이내로 둔다. p99·최대·초과 장수도 공개해 긴 프레임을 남긴다.
- 목표 시작 전 작업 트리에만 있던 세 단계와 런타임 자산·테스트는 재현에 필요한 기준선으로 보존한다. 별도 시안과 무관한 로컬 문서는 제외한다.
- 린트는 gdtoolkit 4.8.0의 정확성 규칙과 파일 경로 대소문자 검사를 적용하고 저장소의 기존 코드 배치·길이 규약을 따른다.
- 저장은 기존 ConfigFile과 호환되는 해시 주석과 이전 세대 백업을 쓴다. 소수점 왕복 변환 오류는 원본 바이트와 파싱을 각각 확인해 수정했다.
- 캐릭터 실루엣은 기존 피벗에 Blender 장식을 연결해 유지한다. 장소별 단일 장식 메시와 조명·원경 색 보정을 쓰고 제품 검사와 신발은 시야를 분리한다.
- 충격 정지는 연출 1~3틱에 한정해 조작·온라인 시계를 유지한다. 움직임 줄이기는 충격 연출을 끈다.
- 버스트 64·링 32 한도에서는 가장 오래된 잔상을 먼저 교체한다. 합성음은 짧은 소리의 출력 지연을 줄이기 위해 73 ms 버퍼와 일괄 믹싱을 쓴다.
