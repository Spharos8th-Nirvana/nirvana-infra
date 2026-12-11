#!/usr/bin/env bash
# NIRVANA Kafka 토픽 정본 목록 + 생성 스크립트
#
# 왜: 브로커 자동 생성(auto.create.topics.enable)을 끈다. 그러면 여기 없는 토픽은 발행·DLT 전송이 실패한다.
#     → 새 토픽이 생기면 "이 파일에 한 줄 추가 PR → 리뷰 → 서버에서 실행" 순서로만 만든다.
#
# 규칙 (팀 합의)
#   원본 토픽: nirvana.<도메인>.<대상>           예) nirvana.temple.temple-status-changed
#   DLT     : nirvana.dlt.<소비서비스>-<원천>     예) nirvana.dlt.notification-booking  (= nirvana.dlt.<소비 그룹>)
#   파티션 3, 복제 3 (브로커 3대), 보존: 원본 7일(브로커 기본), DLT 14일
#   DLT 파티션 수는 원본 이상이어야 한다 (원본과 같은 파티션 번호로 보내므로)
#
# 사용법 (AWS DB 서버에서, kafka-1 컨테이너가 떠 있어야 함)
#   bash create-topics.sh --dry-run    # 실행할 명령만 출력 (아무것도 안 바뀜)
#   bash create-topics.sh              # 없는 토픽만 만든다. 여러 번 돌려도 안전 (--if-not-exists)
#   bash create-topics.sh --list       # 지금 브로커에 있는 토픽 목록만 출력
#
# 다른 환경 (예: G31 개발 서버, 로컬 브로커 1대)
#   KAFKA_CONTAINER=kafka-1 BOOTSTRAP=kafka-1:19092 REPLICATION=3 bash create-topics.sh
#   로컬 브로커 1대면 REPLICATION=1
#
# 토픽 추가하는 법
#   1) 아래 목록에서 내 도메인 구역에 topic 또는 dlt 한 줄 추가 (이름 규칙 지키기)
#   2) PR 제목 예: chore(kafka): nirvana.booking.booking-lifecycle 토픽 추가
#   3) 머지 뒤 서버 실행은 인프라 담당(수연)이 한다

set -euo pipefail

KAFKA_CONTAINER="${KAFKA_CONTAINER:-kafka-1}"
BOOTSTRAP="${BOOTSTRAP:-kafka-1:19092}"
PARTITIONS="${PARTITIONS:-3}"
REPLICATION="${REPLICATION:-3}"
DLT_RETENTION_MS="${DLT_RETENTION_MS:-1209600000}"   # 14일
KAFKA_BIN="/opt/kafka/bin"

MODE="create"
case "${1:-}" in
        --dry-run) MODE="dry-run" ;;
        --list) MODE="list" ;;
        "") ;;
        *) echo "모르는 옵션: $1 (--dry-run | --list)" >&2; exit 1 ;;
esac

run() {
        if [ "$MODE" = "dry-run" ]; then
                echo "[dry-run] $*"
        else
                "$@"
        fi
}

kafka() {
        run docker exec "$KAFKA_CONTAINER" "$KAFKA_BIN/$1" --bootstrap-server "$BOOTSTRAP" "${@:2}"
}

# 원본 토픽: 보존은 브로커 기본(7일)
topic() {
        echo "== $1"
        kafka kafka-topics.sh --create --if-not-exists --topic "$1" \
                --partitions "$PARTITIONS" --replication-factor "$REPLICATION"
}

# DLT: 보존 14일. 이미 있던 토픽이면 --if-not-exists 로 건너뛰므로 보존 값을 한 번 더 맞춘다
dlt() {
        echo "== $1 (DLT)"
        kafka kafka-topics.sh --create --if-not-exists --topic "$1" \
                --partitions "$PARTITIONS" --replication-factor "$REPLICATION" \
                --config "retention.ms=$DLT_RETENTION_MS"
        kafka kafka-configs.sh --alter --entity-type topics --entity-name "$1" \
                --add-config "retention.ms=$DLT_RETENTION_MS"
}

if [ "$MODE" = "list" ]; then
        kafka kafka-topics.sh --list
        exit 0
fi

# ---------------------------------------------------------------
# Auth (채연) — auth develop application.yml 기준
#   DLT 는 KafkaConsumerErrorConfiguration 이 nirvana.dlt.<그룹> 으로 보낸다
# ---------------------------------------------------------------
topic nirvana.auth.profile-creation-requested           # 1   → member
topic nirvana.auth.marketing-consent-changed            # 3   → notification
dlt nirvana.dlt.auth-profile-completion                 # ← nirvana.member.profile-created
dlt nirvana.dlt.auth-owner-review                       # ← nirvana.temple.business-review-decided

# ---------------------------------------------------------------
# Member (채연) — member develop application.yml 기준
#   DLT 는 KafkaConsumerErrorConfiguration 이 nirvana.dlt.<그룹> 으로 보낸다
#   전환 중 함께 구독하는 옛 토픽(nirvana.auth.user)은 목록에 넣지 않는다. lag 0 확인 뒤 구독을 지운다
# ---------------------------------------------------------------
topic nirvana.member.profile-created                    # 2   → auth
topic nirvana.member.user-profile-updated               # 4   → community
dlt nirvana.dlt.member-profile-creation                 # ← nirvana.auth.profile-creation-requested
dlt nirvana.dlt.member-temple-membership                # ← nirvana.temple.temple-upserted

# ---------------------------------------------------------------
# Temple (수연) — program-temple develop OutboxTopics 기준
# ---------------------------------------------------------------
topic nirvana.temple.business-review-decided            # 5·6 → auth
topic nirvana.temple.temple-upserted                    # 7   → member·booking·community
topic nirvana.temple.temple-status-changed              # 19  → notification
topic nirvana.temple.cancellation-policy-activated      # 27  → booking (이벤트 이름 [임의], 확정 대기)
topic nirvana.temple.stamp-template-activated           #     → passport (스탬프)

# ---------------------------------------------------------------
# Program (수연) — program-temple develop OutboxTopics 기준
# ---------------------------------------------------------------
topic nirvana.program.program-upserted                  # 20  → booking
topic nirvana.program.program-status-changed            #     통합본 밖 추가 발행
topic nirvana.program.program-admin-suspended           # 21  → notification (발행 코드는 아직 없음)
topic nirvana.program.schedule-lifecycle                # 22~24 → booking
topic nirvana.program.schedule-upserted                 #     화면용 (통합본 밖)

# ---------------------------------------------------------------
# Booking (민지)
# ---------------------------------------------------------------
topic nirvana.booking.booking-lifecycle               # 13·15~18 → payment·notification·passport·community
dlt nirvana.dlt.booking-payment-confirmation
dlt nirvana.dlt.booking-program-reference
dlt nirvana.dlt.booking-schedule-inventory
dlt nirvana.dlt.booking-temple-gate

# ---------------------------------------------------------------
# Payment (채연) — booking-payment develop 기준 (PaymentSucceeded.TOPIC, PaymentNotification, VirtualAccountIssued)
#   DLT 는 KafkaErrorHandlerConfig 가 nirvana.dlt.<그룹> 으로 보낸다
#   옛 토픽 payment.events 는 목록에 넣지 않는다 (전환용. 옛 형식 outbox 행이 남았을 때만 발행, booking 이 함께 구독)
# ---------------------------------------------------------------
topic nirvana.payment.payment-succeeded                 # 14  → booking
topic nirvana.payment.virtual-account-issued            # 8   → notification
topic nirvana.payment.virtual-account-deposit-due-soon  # 9   → notification
topic nirvana.payment.refund-account-requested          # 10  → notification
topic nirvana.payment.refund-succeeded                  # 11  → notification
topic nirvana.payment.refund-failed                     # 12  → notification
dlt nirvana.dlt.payment-booking-lifecycle               # ← nirvana.booking.booking-lifecycle
# ---------------------------------------------------------------
# Media·Community (민지)
# ---------------------------------------------------------------
# program-temple 은 이미 이 이름으로 발행한다. 민지 media 구독 이름이 같은지 확인
# [담당 확인 필요: 민지] media 구독 env MEDIA_LIFECYCLE_TOPIC 값, 커뮤니티 이벤트(28) 토픽
topic nirvana.media.media-lifecycle                     # 25·26 → media
dlt nirvana.dlt.nirvana-media
dlt nirvana.dlt.community-author-nickname
dlt nirvana.dlt.community-review-eligibility

# ---------------------------------------------------------------
# Passport DLT (수연) — program-temple develop PassportDeadLetterTopicsConfig 기준
# ---------------------------------------------------------------
dlt nirvana.dlt.passport-booking-completion             # ← nirvana.booking.booking-lifecycle
dlt nirvana.dlt.passport-stamp-template                 # ← nirvana.temple.stamp-template-activated

# ---------------------------------------------------------------
# Notification DLT (수연) — 소비 그룹 이름 = notification-<원천>
# ---------------------------------------------------------------
dlt nirvana.dlt.notification-marketing-consent
dlt nirvana.dlt.notification-booking
dlt nirvana.dlt.notification-temple
dlt nirvana.dlt.notification-program
dlt nirvana.dlt.notification-payment

echo
echo "완료. 확인: bash $0 --list"