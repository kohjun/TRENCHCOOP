# 분장실과 변장 버전 검증 기록

Windows x64에서 Blender 5.3과 Godot 4.7.2를 사용했다. 게임은 [배포용 ZIP](builds/Trenchcoop-Windows-x64.zip) 또는 [실행 파일](builds/Trenchcoop/Trenchcoop.exe)로 열 수 있다. ZIP을 풀 때는 같은 폴더의 PCK도 함께 둔다.

## 변경 기능과 회귀 검사

| 범위 | 확인한 흐름 | 결과 |
| --- | --- | --- |
| 캐릭터 원본 | 리메시·눈 주위 면 재배치, 세 캐릭터의 피부와 렌즈, 코트·부츠·장갑, 어깨에 올라서는 전신 포즈 | 편집망과 세분화한 얼굴 모두 뒤집힌 면, 자체 교차, 열린 모서리가 없었다. 저장한 리그에서 텍스처 18개가 내장됐고 GLB 표면 110개 모두 UV와 접선을 갖는다. |
| 포즈 | [TrioRig](art_source/cast_variants/mochi/TrioRig.blend)를 닫고 다시 열어 [본과 정점 검사](tools/cast_variants/check_rig.py) | 본 61개, 메시 369개, 정점 53,780개. 97프레임에서 어깨와 발바닥 접촉 오차 최대 0.00018mm, 첫 자세 복귀 오차 0.0017mm 이내. |
| 조각 합본 | [Cast.blend](art_source/cast_variants/mochi/Cast.blend)를 다시 열어 313프레임, 첫 프레임, 코트 안쪽과 복귀 확인 | 총 456프레임. [정면](builds/characters/tower.png), [옆면](builds/characters/tower_side.png), [회전 영상](builds/characters/tower.mp4)을 별도로 생성했다. |
| 방과 합체 | [방 만들기](tests/rooms.ps1), [실제 창 세 개의 입력](tests/prep.ps1), [손님의 화면과 채팅](tests/guest.ps1) | 잘못된 코드, 인원 부족·초과, 늦은 입장 차단, 준비 중 이탈과 같은 초대로 재접속, 권한 없는 코트 변경·조이기·입장 거부, 올라타기와 내려오기, 역할을 바꿔 두 번째 입장까지 통과했다. |
| 화면 | [분장실](builds/preview/prep.png), [세 명 합체](builds/preview/assembly.png), [변장](builds/preview/disguise.png), [머리](builds/preview/mirror.png), [몸통](builds/preview/glove_closeup.png), [다리](builds/preview/blind.png) | 960×540, 1280×720, 1366×768, 1600×900 및 4대3 1024×768, 1280×960에서 관련 흐름을 촬영했다. 세 창 합체 검사는 42장이다. |
| 구매와 실패 | [1·2·3인](tests/coop.ps1), [연속 작전](tests/run.ps1), [계산대](tests/RobotFlow.gd), [주문 생성](tests/MartOrders.gd) | 상품 9개 체계에서 1,200개 시드 두 번, 단서 및 구름 전용 레이어, 잘못 제출해 의심이 82에서 100이 되는 경계, 판정 전 결과 비공개, 낙하 복구·결제·탈출, 연속 작전 재시도와 기록 재열기를 확인했다. |
| 로비와 저장 | [UIFlow](tests/UIFlow.gd)에서 코트 보기와 회전, 색상, 개인 설정, 전체 화면, 음소거, 자막, 잘못된 주소와 연결 시간 초과, 새 프로세스로 재실행 | 1600×900에서 옵션과 복구, 960×540에서 오답, 1280×960에서 일반 흐름을 통과했다. |
| 배포 | [Windows 빌드](tools/build_windows.ps1), PCK 대조, 부팅, 압축 무결성 및 git diff --check | 131개 리소스와 셰이더 대조 및 부팅과 ZIP 검사를 통과했다. 마트 점원과 심사 로봇 GLB 해시는 이전 버전과 같다. |

## 수정하고 다시 확인한 문제

- Blender의 뷰포트 색만 설정한 분장실이 게임에서 하얗게 보였다. Principled BSDF의 색을 연결해 GLB에서 22가지 색을 확인하고 다시 입장했다.
- 일부 다각형에서 접선을 내보내지 못했다. 내보낼 때만 오각형 이상의 면을 삼각화했다. Blender 원본의 편집 가능한 면은 유지했다.
- 다리 시점에 선반과 구역 번호가 보였다. 신발 전용 카메라와 한시적인 진동계로 바꾸고 매장 레이어가 차단되는지 검사했다.
- 반짝임이 사라질 때 영에 가까운 크기에서 다각형 그리기 오류가 났다. 너무 작은 별은 생략했고 세 창에서 두 번의 입장을 다시 실행해 로그와 화면을 확인했다.

## 검증 범위

같은 PC에서 분리된 게임 프로세스들이 실제 ENet으로 연결됐다. 다른 집에서 공유기와 방화벽을 거치는 연결 및 저사양 GPU 성능은 확인하지 않았다. 리그는 Blender에서 편집하고 게임은 역할별 분리와 조립을 지원하는 피벗을 사용한다. 72개 상품과 이동 장치는 [다음 설계안](ASSORTMENT_KO.md)이며 별도 검사 범위는 후보 수와 정답 유일성이다.
