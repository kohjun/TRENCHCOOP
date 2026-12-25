# 지구마트의 카툰 아트

## Blender 원본

Blender 5.3에서 만든 모델을 Godot으로 내보냈다. 다음 경로는 프로젝트 루트 기준이다.

| 제작 스크립트 | 수정 가능한 원본 | assets/models에 저장되는 파일 |
| --- | --- | --- |
| tools/cast_variants/build.py — mochi | [누리·모아·두리](cast_variants/mochi/trio.blend), [계산대 사장님](cast_variants/mochi/clerk.blend) | trench_trio.glb, crew_clerk.glb |
| tools/cast_variants/rig_studio.py | [61개 본과 97프레임 동작](cast_variants/mochi/TrioRig.blend) | Blender 포즈 편집과 렌더용 |
| tools/cast_variants/disguise.py | [사람으로 변장한 외관](cast_variants/mochi/Disguise.blend) | disguise.glb |
| tools/cast_variants/prep_set.py | [분장실](cast_variants/mochi/DressingRoom.blend) | dressing_room.glb |
| tools/build_mart_crew.py | art_source/mart_crew.blend | crew_citrus.glb, crew_berry.glb, snack_can.glb, snack_carton.glb, snack_flatbox.glb |
| tools/build_picker_hand.py | art_source/picker_hand.blend | picker_hand.glb |
| tools/build_mist.py | art_source/mystery_cloud.blend | mystery_cloud.glb |
| tools/build_orbit_sneaker.py | art_source/orbit_sneaker.blend | orbit_sneaker.glb |
| tools/build_mart_displays.py | art_source/mart_displays.blend | mart_penguin.glb, mart_toast.glb, mart_soda.glb, mart_scanner.glb |

아래 명령을 실행하면 원본과 GLB를 다시 만든다. 직접 편집한 .blend가 있다면 별도 이름으로 보관한다.

```powershell
$blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
& $blender --background --factory-startup -t 4 --python-exit-code 1 --python tools/cast_variants/build.py -- mochi --install
if ($LASTEXITCODE -ne 0) { throw "mochi" }
foreach ($script in "build_mart_crew", "build_picker_hand", "build_mist", "build_orbit_sneaker", "build_mart_displays") {
    & $blender --background -t 4 --python-exit-code 1 --python "tools/$script.py"
    if ($LASTEXITCODE -ne 0) { throw $script }
}
```

삼총사만 고칠 때는 build.py의 mochi 뒤에 `--trio-only --install`을 붙인다. 분장실, 사람 변장과 리깅은 삼총사를 만든 다음 아래 순서로 생성한다. 분장실은 독립적으로도 만들 수 있다.

```powershell
foreach ($name in 'prep_set','disguise','rig_studio','cast_studio') {
    & $blender --background --factory-startup -t 6 --python-exit-code 1 --python "tools/cast_variants/$name.py"
    if ($LASTEXITCODE) { throw $name }
}
& $blender --background art_source/cast_variants/mochi/TrioRig.blend --python-exit-code 1 --python tools/cast_variants/check_rig.py
```

누리는 중절모 사이로 솟은 노란 더듬이, 모아는 고리 행성 모양의 더듬이, 두리는 세 번째 눈으로 구분한다. 분장실과 대화에서 같은 초상화를 사용한다. [캐릭터 비교 화면](cast_variants/README.md)에서 계산대의 표정 변화도 확인할 수 있다. 예전 모델은 tools/build_trio.py와 tools/build_mart_crew.py에서 art_source/cast_variants/original에 따로 내보낸다.

### 얼굴, 의상과 포즈

- [Blender 커뮤니티의 얼굴 리토폴로지 사례](https://www.reddit.com/r/blender/comments/1xe74i1/retopologizing_is_hard/)와 [Blender의 리메시 설명](https://docs.blender.org/manual/en/3.0/modeling/meshes/retopology.html)을 참고했다. face_mesh.py는 재구성한 고밀도 표면에 각 눈 주변의 고리 8개와 사각형 위주의 망을 투영한다. 얼굴 하나마다 원본 제어망 3,072면, 세분화 후 12,160면이다. 얼굴 앞쪽은 UV가 끊어지지 않는다.
- [Polycount의 카툰 재질 토론](https://polycount.com/discussion/150578/hand-painted-pbr)과 [Blender glTF 안내](https://docs.blender.org/manual/en/latest/addons/scene_gltf2.html)를 참고했다. surface_pbr.py로 직물·가죽·피부·렌즈·금속·에나멜 6종의 노멀과 거칠기·금속성 맵을 만들었다. 거칠기는 G, 금속성은 B에 담는다. 얼굴과 눈에 각각 별도 색상 맵을 쓴다. 총 18개 맵이 원본에 내장된다. Godot의 alien_finish 셰이더는 같은 맵을 고정 조명의 카툰 표현에 쓴다.
- [팔이 접힐 때 생기는 변형 사례](https://blender.stackexchange.com/questions/336017/weird-bone-bending)를 참고해 팔, 손, 무릎, 허리와 장신구의 가중치를 구분했다. 편집용 TrioRig.blend는 본 61개로 구성된다. 타임라인의 1·21·42·55·67·97에서 기본 자세, 손 흔들기, 웅크리기, 점프, 착지와 복귀를 볼 수 있다. check_rig.py로 저장 후 스킨 가중치와 발판 접촉을 검사한다. 게임용 GLB는 피벗 26개를 쓴다. 모아와 두리에게는 좌우 어깨와 팔꿈치 피벗이 있어 준비실에서 다음 탑승자가 올라올 때만 양팔로 신발을 받치고, 내려가면 다시 팔을 내린다.
- 매장용 Disguise.blend에는 잠긴 앞섶, 코트 틈, 다섯 손가락 장갑, 양말, 모자와 콧수염이 있다. 분장실과 매장 거울은 이 외관을 사용한다. 카메라별 전용 손과 신발은 별도 모델이다.

코트 속에서는 두리의 어깨에 모아가, 모아의 어깨에 누리가 올라선다. tower.py의 ScoutBody, PickerBody, CaptainBody는 각자 발바닥에 원점이 있다. 어깨 높이는 두리 발바닥에서 0.71m, 모아 발바닥에서 0.79m다. 상체가 기울어도 위쪽 캐릭터가 함께 기울도록 자식으로 연결한다. 코트 속 보기에서는 Overcoat, Carry, Wave, Fedora만 감춘다.

[편집용 합본](cast_variants/mochi/Cast.blend)은 완성 포즈인 313프레임에서 열린다. 타임라인의 1~240프레임에는 모양이 잡히는 과정, 241~288에는 채색, 322~440에는 코트 속 삼총사의 회전이 담겨 있다. 원본 두 개를 재생성했다면 빈 장면에서 `tools/cast_variants/cast_studio.py`를 실행해 합본을 다시 만든다.

로비에서는 관절별 회전과 눈 깜박임을 실시간으로 적용한다. 화면을 누르면 세 외계인이 모자와 함께 튀어 오른다. 캐릭터와 소품은 cartoon_paint 셰이더의 세 단계 명암과 망점을 공유한다. portrait_ink는 로비의 3D 캐릭터 둘레에만 스티커 테두리를 그린다.

마트의 가시성 마스크는 공통 배경 1, 다리 소나 2, 촉감과 손 4, 머리 위장 8, 상품과 글자 16이다. 머리는 25, 몸통은 5, 다리는 2, 로비의 배경 카메라는 17을 사용한다. 물건의 모양, 색, 크기, 글자와 그림자를 몸통 시점에서 배제하고 모든 상품에 같은 구름을 사용한다. 손의 Grip 변형도 공통이다.

다리 카메라에만 보이는 운동화에는 고리 행성 배지와 끈, 줄무늬 양말을 달았다. TrenchcoatRig가 양발의 보폭과 발목 각도를 속도, 옆걸음, 자세, 발 구르기에 맞춰 움직인다. SonarStage는 진열대의 윤곽과 구역 표지판을 그리고 SonarDial은 같은 좌표를 작은 레이더에 투영한다. 발 구르기와 판독음은 SoundFX에서 합성한다.

마트에는 구역별 펭귄·토스트·음료수 마스코트와 계산대 스캐너를 배치했다. 손과 소매의 UV를 Blender에서 생성해 편집기에서도 접선 벡터를 만들 수 있게 했다. 코트는 개인 설정에 따라 안감, 소매, 모자와 신발 장식 색을 바꾼다.

### 신상품 72종

[진열장 전체](earth_mart_72.blend)에는 개별로 편집할 수 있는 상품 72개와 인쇄용 이미지 144장이 들어 있다. 앞면 72장, 옆면 36장, 뒷면 36장이다. Blender 진열장에는 브랜드마다 추가 재료 두 가지와 제조 번호 두 개를 조합한 네 가지 포장을 한 번씩 배치한다. 게임은 주문마다 같은 네 조합을 브랜드 안에서 다시 섞는다.

[Blender 원본](shelf_packs.blend)은 냉장·간식·음료 세 구역에 쓰는 용기 18개를 담고 있다. [생성 스크립트](../tools/build_shelf_packs.py)를 Blender 5.3에서 실행하면 `assets/models/grocery_*.glb` 18개와 원본을 다시 만든다. 한 브랜드의 네 상품이 용기 메시를 공유한다. Godot에서 `BODY`와 `TRIM`에 상품별 색을 적용하고 용기 표면의 UV에 세 종류의 인쇄를 입힌다.

| 머티리얼 | 인쇄 내용 | 파일 |
| --- | --- | --- |
| `PRINT` | 앞면의 브랜드 로고와 기본 맛 | `assets/labels/sku_NN.png` |
| `SIDE_PRINT` | 양쪽 옆면에 같은 추가 재료 그림과 이름 | `assets/wraps/side_BB_O.png` |
| `BACK_PRINT` | 뒷면의 품목·용량, `LOT` 제조 번호, 장식용 바코드 | `assets/wraps/back_BB_O.png` |

[포장 일러스트 생성기](../tools/build_grocery_prints.py)는 Pillow와 동봉된 Jua 글꼴로 `assets/labels/sku_00.png`부터 `sku_71.png`까지 그리고 [상품 목록](../scripts/GroceryCatalog.gd)도 쓴다. 상품명은 저장 키이고 순번은 그림과 외형의 연결에 쓰인다. 명칭과 순서를 바꿀 때는 이전 저장 파일의 호환성을 확인한다.

[옆면·뒷면 생성기](../tools/build_wrap_prints.py)는 인쇄용 그림과 함께 머리의 주문 그림 `assets/wraps/clue_BB_O.png` 36장과 [재료 및 제조 번호 목록](../scripts/WrapCatalog.gd)을 만든다. `BB`는 브랜드 순번 00–17, `O`는 각 면의 선택지 0 또는 1이다. 옆면과 주문 그림은 같은 추가 재료를 쓰고, 뒷면의 제조 번호는 별도로 선택한다. 게임에서 [진열 생성기](../scripts/StockPlan.gd)가 주문 그림에 맞는 로고·재료와 뒷면 번호를 결합한다.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup --python-exit-code 1 --python tools/build_shelf_packs.py
python tools/build_grocery_prints.py
python tools/build_wrap_prints.py --sheet
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup --python-exit-code 1 --python tools/build_grocery_gallery.py -- --render
```

`--sheet`는 `.shots/wrap_proofs.png`에 주문 그림과 옆면·뒷면을 나란히 저장한다. 그림을 갱신한 뒤 마지막 명령으로 진열장 파일과 렌더를 다시 만든다. [포장 셰이더](../shaders/grocery_print.gdshader)는 로고와 인쇄를 읽을 수 있도록 명암과 광택을 조절한다. 온도·질감·무게에는 `feel_*.svg`를 쓴다. 이전 상품의 `look_*.svg` 아이콘은 수집 앨범의 보관 페이지에 남긴다.

## 새로 생성한 이미지와 오디오

### 타이틀

[assets/ui/title.png](../assets/ui/title.png) · 내장 ImageGen · 배경 투명 PNG · CLI 대체 경로 사용 없음

최종 프롬프트

> Use case: logo-brand. A single finished transparent PNG English title logo for an original colorful 3D co-op indie party game. Landscape 2:1 canvas. Exact text "TOTALLY EARTHLING!" arranged as two tightly stacked rows, top line "TOTALLY" (cream white with pale peach shading), second line "EARTHLING!" (bright sunny yellow to golden orange). Big custom chunky, bouncy, characterful hand-lettered block capitals filling the frame, a slightly rising baseline, every letter sharp and readable even in thumbnail. Rich dark espresso-navy super thick outline around and between letters, navy short 3D extrusion and thin ivory die-cut sticker contour around entire silhouette, crisp highlights. Integrate a tiny tilted red flying saucer trailing a mint swoosh at upper right and two yellow four-point glints. Whimsical undercover alien grocery caper. Keep the logo tightly cropped with a small clear margin around all edges. No characters, no tagline, no other text, no panel or background. True alpha outside the silhouette.

### 바코드 스캔

[assets/audio/sfx_checkout_scan.mp3](../assets/audio/sfx_checkout_scan.mp3) · 연결된 ElevenLabs 플러그인 · eleven_text_to_sound_v2

최종 프롬프트

> A single quick and playful supermarket scanner confirmation, one short rubbery button pop followed immediately by a bright rising two-note electronic blip. Cute sneaky alien shop game, punchy cartoon interface earcon, under 0.65 seconds, clean dry sound, no music or ambience or voices.

### 상품을 놓칠 때

[assets/audio/sfx_spill.mp3](../assets/audio/sfx_spill.mp3) · 연결된 ElevenLabs 플러그인으로 만든 약 1초 길이의 효과음. 상품을 놓친 순간 재생한다. 선반 선택음, 역할별 팀 신호와 균형 경고음은 SoundFX에서 합성한다.

최종 프롬프트

> Single short comedic dropped shopping bag foley for a playful alien stealth game. Quick downward rubbery slide whistle into one soft cardboard clunk followed by two tiny springy squeaks. Crisp, tactile, close-up, dry studio, under 1.2 seconds. No voice, no music.

### 장면별 음악과 상호작용

[게임 녹화](../builds/preview/sound/market-score.mp4)에서 로비, 분장실, 마트, 계산대, 심사 순서로 소리를 들을 수 있다. 시연은 역할 배치, 이동 경로와 의심도를 지정한 [테스트 장면](../tests/ScoreTour.gd)으로 녹화했다.

- [작곡 스크립트](../tools/compose_undercover.py)는 NumPy로 음색, 리듬, 화성, 잔향을 만들고 [7개 파일](../assets/audio/score/)로 저장한다. 재생성 명령은 `python tools/compose_undercover.py`다.
- 각 트랙은 100 BPM, 16마디, 38.4초다. 24kHz 스테레오 PCM16, 채널당 921,600프레임을 공유한다. 잔향은 다음 반복의 시작에 이어진다.
- [장면별 믹서](../scripts/AdaptiveScore.gd)는 Godot의 AudioStreamSynchronized 한 개에 7개 트랙을 묶는다. 이전 로비곡과 잠입곡 MP3는 새 파일이 손상되거나 누락됐을 때 재생한다.
- [행동 효과음](../scripts/InteractionSounds.gd)은 코드에서 20종, 변형을 포함해 33개 PCM 버퍼를 생성한다. [효과음 모음](../builds/preview/sound/interactions.wav)은 `tests/FoleyCheck.tscn -- --listen`으로 출력한다.
- [바코드](../assets/audio/sfx_barcode.mp3)는 기존 sfx_checkout_scan.mp3의 첫 0.54초를 사용한다. 0.36초부터 0.18초간 감쇠해 두 번째 소리가 발판 신호에 겹치지 않게 했다.

### 이전 잠입곡과 대화 초상화

[잠입곡](../assets/audio/bgm_orbit.mp3)은 연결된 ElevenLabs 플러그인의 eleven_music_v2로 한 곡을 생성했다. 48초 원본에서 첫 16마디를 사용했다. 100 BPM, 4박자, 38.4초의 반복 구간이다. 양단의 짧은 페이드로 경계의 잡음을 줄였다. 이전 버전의 로비곡은 bgm_mart.mp3다.

최종 프롬프트

> Instrumental video game background score. A seamless 48 second loop at 100 BPM in 4/4, 20 bars. Comedic stealth in a colorful neighborhood supermarket: three tiny aliens awkwardly walking in a single trench coat. Playful pizzicato strings and plucked upright bass in a sneaking syncopated groove, soft brushed kit, a curious bass clarinet, tiny warm vibraphone replies like starlight. Quiet and charming, a hint of suspense, a clear three-note motif passed from instrument to instrument, a contrasting middle, roomy mix for conversation. Keep steady dynamics and the bass pattern from first downbeat to final bar, leading back to bar one. No intro or outro, no fade, no speech, no vocals, no sound effects.

초상화는 assets/icons/talk_head.svg, talk_torso.svg, talk_legs.svg로 작성했다. 대사는 scripts/StoryDialogue.gd에 있으며 연속 작전의 도입부와 결말은 단계에 따라 달라진다.

### 그 밖의 리소스

계산대 심사에는 로봇의 [대기](../assets/icons/judge_wait.svg), [승인](../assets/icons/judge_yes.svg), [반려](../assets/icons/judge_no.svg) 표정을 SVG로 그려 넣었다. 심사 중에는 공통으로 노란 불이 차례로 켜진다. 진행음은 `scripts/SoundFX.gd`에서 합성한다.

한글 서체는 [Jua](../assets/fonts/Jua-Regular.ttf)를 사용하고 [OFL](../assets/fonts/OFL.txt)을 배포본에 동봉한다. 배경음악, 기존 효과음, 마트의 일부 소품, 포스터, 바닥, SVG 아이콘 등은 프로젝트의 기존 리소스를 사용한다.
