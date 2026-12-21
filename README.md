# Idle Hunter (가제)

안드로이드용 세로형 방치 RPG입니다. 카툰 톤 좀비 아포칼립스에서 생존자 1명이 방어 시설 뒤에서 자동으로 사격하며, 플레이어는 한 손으로 성장과 방어 강화만 선택합니다.
엔진은 Godot 4.6, 렌더러는 모바일 호환(GL Compatibility)입니다.

![미리보기](docs/preview.gif)

## 지금 들어 있는 것 (뼈대 v0.1)

- 탑다운 거리: 좀비가 위에서 비틀비틀 내려오고, 생존자는 방벽 뒤 고정 위치에서 버팀
- 자동 사격: 가장 가까운 좀비를 조준해 발사, 명중(헤드샷) 시 2배 피해
- 방어 시설 4종 (방어 탭에서 골드로 건설·강화)
  - 방벽: 처음부터 있음. 서 있는 동안 좀비 공격을 전부 막고, 부서지면 엄폐 효과 없음. 8초 뒤 40%로 재건. 레벨에 따라 모래주머니 → 나무 → 철판 → 콘크리트
  - 자동 포탑: 2-10 해금, 화력의 일정 비율로 자동 사격
  - 지뢰: 4-10 해금, 10초마다 설치(최대 3개), 밟으면 범위 폭발
  - 철조망: 6-10 해금, 지나가는 좀비 감속 + 지속 피해
- 생존자가 쓰러지면 한 스테이지 뒤로 후퇴, 더 강해진 뒤에 자동으로 보스 재도전
- 스테이지마다 10마리 처치 후 보스 좀비 (30초 제한), 탱커형(체력 높음)과 돌격형(공격 강함)이 번갈아 등장
- 보스 실패 시 현재 스테이지에서 계속 파밍, "보스 도전" 버튼으로 재도전
- 경험치·골드·레벨업, 레벨당 스탯 포인트 3 (화력/체력/명중)
- 장비 6부위 골드 강화 (총·탄창·조준경 = 화력, 헬멧·방탄조끼·전투화 = 체력)
- 오프라인 보상: 최대 12시간, 접속 중 효율의 60%, 광고 보고 2배 (광고는 아직 가짜 연결)
- 자동 저장(10초마다, 앱이 백그라운드로 갈 때)
- 움직임 연출: 4방향 달리기, 웅크려 쏘기, 360도 조준, 반동·총구 섬광, 탄환 궤적·불꽃, 좀비 비틀걸음·방벽 두드리기·쓰러짐, 헤드샷 히트스톱·화면 흔들림, 데미지 팝업
- 3D 그래픽: 위에서 내려다보는 고정 카메라. 생존자(위장복 요원)와 좀비는 Mixamo 캐릭터·동작, 방어 시설은 저폴리 3D 모델. 동작은 부드럽게 섞여 바뀌고(걷기 → 공격 → 쓰러짐), 좀비 걷기 속도에 맞춰 발걸음 속도가 바뀝니다.
- 전투 계산은 2D 평면에서 그대로 돌고, 3D 화면이 매 프레임 같은 화면 위치에 몸체를 그립니다. 체력 막대·데미지 숫자·탄환 궤적은 2D로 위에 겹쳐 그립니다.

## 구조

| 파일 | 역할 |
| --- | --- |
| `scripts/balance.gd` | 성장 공식과 모든 수치 (밸런스 조정은 여기서만) |
| `scripts/game_state.gd` | 진행 상황, 스탯 계산, 저장·불러오기, 오프라인 보상 (자동 로드 `GameState`) |
| `scripts/battle.gd` | 자동 사격, 방어 시설, 좀비 생성, 보스전, 후퇴, 타격감 연출 |
| `scripts/hero.gd`, `scripts/zombie.gd` | 생존자·좀비 그리기와 동작 (나중에 아트 에셋으로 교체) |
| `scripts/wall.gd`, `turret.gd`, `mine.gd`, `barbed_wire.gd` | 방어 시설 4종 |
| `scripts/bullet.gd`, `explosion.gd` | 탄환, 폭발 연출 |
| `scripts/view3d/battle_view_3d.gd` | 3D 전투 화면 (카메라·조명·거리, 캐릭터·방어 시설 동기화) |
| `scripts/view3d/character_3d.gd` | Mixamo 캐릭터 래퍼 (키 맞추기, 동작 섞기, 피격 번쩍임) |
| `assets/models/` | `hero.glb`, `zombie.glb` (캐릭터+동작 묶음), `defense/` 방어 시설 모델 |
| `tools/convert_mixamo.gd` | Mixamo FBX → GLB 묶기 (원본 FBX는 저장소에 넣지 않음) |
| `scripts/main.gd` | 세로 화면 UI (상단 상태, 하단 성장·장비·방어 탭) |
| `scripts/ads.gd` | 보상형 광고 연결 지점 (출시 전 AdMob 플러그인으로 교체) |
| `tests/run_tests.gd` | 공식·진행 로직 자동 점검 |

## 실행

```
godot --path .                                   # 에디터 없이 바로 실행
godot --headless --path . -s res://tests/run_tests.gd   # 자동 점검
```

테스트용 APK (Gradle 없이, 디버그 서명):

```
godot --headless --path . --export-debug "Android" build/idle-hunter-debug.apk
```

에디터 설정에 Android SDK(`build-tools/*/apksigner`, `platform-tools/adb`)와 디버그 키스토어 경로가 필요합니다. Google Play 출시용은 target SDK 36이 필요해 Gradle 빌드로 따로 설정합니다.

Mixamo 캐릭터 다시 묶기 (원본 FBX는 공유 폴더 `models/`에 있음):

```
godot --headless --path . -s res://tools/convert_mixamo.gd -- assets/models/hero.glb hero_char_skin.fbx \
  idle=hero_char_skin.fbx shoot=hero_shoot.fbx crouch=hero_crouch.fbx hit=hero_hit.fbx "death!=hero_death.fbx"
```

## 다음 할 일

- Google Play용 Gradle 빌드 (target SDK 36), 서명된 AAB
- AdMob 보상형 광고, Google Play 결제 플러그인 연결
- 저사양 안드로이드 폰에서 3D 성능 확인 (그림자·안티에일리어싱 단계 조절)
- 스킬 2종, 장비 등급, 사운드

### 요원 성장 외형 (hero_look)

- `scripts/view3d/hero_look.gd`: 착용 장비(총 + 방어구 6부위) 평균 등급으로 5단계 외형을 고릅니다. 생존자(F·E) → 정규군(D·C) → 특수부대(B·A, 주황 야간투시경·적외선 점멸등) → 강화 외골격(S·SS, 청록 발광선·등 동력원) → 프로토타입(SSS, 흰 광택·후광 고리·빛 입자).
- 몸체는 셰이더 하나(`assets/shaders/hero_look.gdshader`: 텍스처 재색칠 + 가장자리 빛 + 발광선)와 화면 기준 외곽선(`outline.gdshader`)으로 그려 휴대폰 부담이 작습니다.
- 손에 든 총은 무료 CC0 모델(3dmodelscc0.itch.io "Free CC0 Guns & Explosives Pack")을 `tools/pack_guns.gd`로 합쳐 줄인 `assets/models/guns/*.res`입니다. 소총·권총·기관단총은 B등급부터 상위 모델로 바뀝니다.
- 확인용: `-- herotier=0..4` 로 단계 고정.
