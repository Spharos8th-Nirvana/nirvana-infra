# scripts/kafka/ — 토픽 추가 방법 (팀원용)

브로커 토픽 자동 생성이 꺼져 있습니다. **`create-topics.sh` 에 없는 토픽은 발행이 실패합니다.**
새 토픽은 아래 순서로 직접 만듭니다. 코드 배포보다 먼저 하세요.

## 할 수 있는 것 / 하면 안 되는 것

| 누구나 | 수연만 (인프라) |
| --- | --- |
| `create-topics.sh` 에 한 줄 추가 PR | 브로커 설정 변경 (`docker-compose.yml`) |
| **머지된** 스크립트를 서버에서 실행 | 브로커 재시작·컨테이너 재생성 |
| `--list` 로 확인 | 토픽 삭제·파티션 수 변경 |

- 이 스크립트가 정본입니다. program-temple 은 앱 시작 때 자기 발행 토픽을 직접 만들기도 하지만(`EVENT_CREATE_TOPICS`) 보조일 뿐, 토픽은 여기에도 꼭 적습니다.
- PR 에 안 올라간(머지 안 된) 스크립트, 서버에서 직접 고친 스크립트는 실행하지 않습니다.
- 같은 서버에 `nirvana-mysql`(서비스 DB)이 있습니다. 아래 명령 외에는 건드리지 않습니다.

## 순서

### 1. 한 줄 추가 PR

내 도메인 구역에 한 줄 추가합니다.
- 발행하는 쪽: `topic nirvana.<도메인>.<대상>`
- DLT 를 쓰는 소비 쪽: `dlt nirvana.dlt.<소비서비스>-<원천>`

PR 제목 예: `chore(kafka): nirvana.booking.booking-lifecycle 토픽 추가` → 리뷰(수연) → 머지

### 2. DB 서버 접속

[내 PC] DB 서버 SSH (접속 정보·키 파일은 팀 Notion, 채팅에 올리지 않기)
```
ssh -i <키 파일> ubuntu@<DB 서버 주소>
```
→ `ubuntu@ip-172-31-38-195:~$` 프롬프트

### 3. 최신 스크립트 받기

[DB 서버] 머지된 내용 받기
```
git -C ~/nirvana-infra pull
```
→ `Fast-forward` 또는 `Already up to date.`
`error: Your local changes ...` 가 나오면 멈추고 수연에게 (서버에서 누가 파일을 고친 것).

### 4. 미리 보기

[DB 서버] 실행할 명령만 출력 (아무것도 안 바뀜)
```
bash ~/nirvana-infra/scripts/kafka/create-topics.sh --dry-run
```
→ `[dry-run] docker exec kafka-1 ...` 줄들. 내가 추가한 토픽 이름이 보이는지 확인.

### 5. 실행

[DB 서버] 없는 토픽만 만든다 (있는 건 건너뜀, 여러 번 돌려도 안전)
```
bash ~/nirvana-infra/scripts/kafka/create-topics.sh
```
→ 내 토픽에 `Created topic <이름>.` 다른 토픽은 출력 없음(이미 있음). 끝에 `완료.`

### 6. 확인

[DB 서버] 목록에 내 토픽이 있는지
```
bash ~/nirvana-infra/scripts/kafka/create-topics.sh --list | grep <내 토픽 이름>
```
→ 이름 한 줄. 안 나오면 5번 출력과 함께 수연에게.

또는 Kafka UI(https://kafka.nirvana8.life) → Topics 에서 확인.

## 막히면

| 증상 | 원인 | 할 일 |
| --- | --- | --- |
| `Error: No such container: kafka-1` | 브로커가 꺼짐 | 직접 띄우지 말고 수연에게 |
| `InvalidReplicationFactorException` | 브로커 3대 중 일부 꺼짐 | 수연에게 |
| `Topic ... already exists` 가 에러로 나옴 | `--if-not-exists` 빠진 수정본 | 머지된 스크립트인지 확인 |
| 앱 로그 `UNKNOWN_TOPIC_OR_PARTITION` | 토픽 이름 오타 또는 아직 안 만듦 | 코드 env 이름과 스크립트 이름 비교 |
