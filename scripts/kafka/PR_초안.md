# PR 초안 — nirvana-infra

- 브랜치: `chore/kafka-topic-script`
- 파일: `kafka/create-topics.sh`, `kafka/README.md` (← /mnt/project-files/infra/kafka-topics/ 의 두 파일 복사)
- 라벨: infra · assignee: 수연

## 제목

chore(kafka): 토픽 정본 목록·생성 스크립트 추가 (자동 생성 끄기 준비)

## 본문

### 왜
Kafka 브로커의 토픽 자동 생성(`auto.create.topics.enable`)을 끄기로 했습니다. 끄면 **이 스크립트에 없는 토픽은 발행·DLT 전송이 실패**합니다.
앞으로 토픽은 이 파일 하나를 기준(정본)으로 만들고 관리합니다.

### 규칙 (팀 합의)
- 원본: `nirvana.<도메인>.<대상>` / DLT: `nirvana.dlt.<소비서비스>-<원천>`(= `nirvana.dlt.<소비 그룹>`)
- 파티션 3, 복제 3, 보존 원본 7일(브로커 기본) · DLT 14일
- 여러 번 돌려도 안전 (`--if-not-exists`), `--dry-run` 으로 미리 확인 가능

### 역할 분담
| 누가 | 하는 일 |
| --- | --- |
| 토픽을 **발행하는** 서비스 담당 | 새 토픽이면 `topic ...` 한 줄 추가 PR → 머지 뒤 **직접** DB 서버에서 실행 |
| DLT 를 쓰는 **소비** 서비스 담당 | 자기 DLT `dlt ...` 한 줄 추가 PR → 머지 뒤 직접 실행 |
| 수연 (인프라) | 초기 세팅(서버에 레포 clone, 첫 실행, 자동 생성 끄기), PR 리뷰, 브로커 설정·재시작·토픽 삭제 |

실행 방법은 `kafka/README.md` (접속 → `git pull` → `--dry-run` → 실행 → `--list`). **머지된 스크립트만** 실행합니다.

코드 배포보다 **토픽 PR 머지·실행이 먼저**입니다. 순서가 바뀌면 배포 직후 발행이 실패합니다.

### 확인 부탁 (주석 처리된 줄)
지금 develop 코드의 실제 토픽 이름을 확인하고, 맞으면 주석을 풀어 주세요. 다르면 코드와 이 파일 중 어느 쪽을 맞출지 댓글로 알려 주세요.

- [ ] @민지 — 예약: `nirvana.booking.booking-lifecycle` (12/6 기준 `booking-status` / `booking.events` 로 갈라져 있었음. notification 은 통합본 이름을 구독 중), 예약 쪽 DLT 3개 사용 여부
- [ ] @민지 — 미디어 구독 env `MEDIA_LIFECYCLE_TOPIC` 값 = `nirvana.media.media-lifecycle` 인지, 커뮤니티 이벤트 토픽
- [ ] @채연 — auth `profile-creation-requested`(옛 `nirvana.auth.user`), member `profile-created`·`user-profile-updated`(옛 `profile-updated`)
- [ ] @채연 — 결제 6개 (`payment-succeeded` + notification 이 구독하는 5개, 옛 `payment.events`)
- [ ] 각자 DLT 를 쓰는지 (주석의 `dlt` 줄)

### 초기 세팅 (머지 후, 수연 1회)
1. DB 서버에 `git clone` → `~/nirvana-infra` (읽기 전용 deploy key 권장)
2. `bash ~/nirvana-infra/kafka/create-topics.sh --dry-run` → 실행 → `--list`
3. 팀원 SSH 접속 정보 공유 (Notion, 채팅 X)
4. 주석이 모두 풀린 뒤 브로커 설정 `KAFKA_AUTO_CREATE_TOPICS_ENABLE=false` (브로커 한 대씩 재시작)

> 팀원 멘션은 실제 GitHub 아이디로 바꿔서 올리기.
