# ACO 통신 프로토콜 스펙

> 작성: 2026-02-23
> 핵심 인사이트: query/response는 결국 같은 구조. 방향과 라우팅이 다를 뿐이다.

---

## 핵심 개념

**SendMessage = 경량 신호**
실제 데이터는 JSONL 파일에 있다. SendMessage는 "어디 보면 뭐 있다"만 전달.

**messages.jsonl = 단일 진실 소스**
query와 response를 분리하지 않는다. 모두 같은 구조의 메시지다.
`direction(from/to)` + `type` + `reply_to`로 요청-응답-전달을 구분.

**history.jsonl = 불변 감사 로그**
모든 이벤트의 영구 기록. append only. 절대 수정 없음.

---

## 메시지 타입 5종

| 타입 | 방향 | 의미 |
|------|------|------|
| `REQUEST` | 오케스트레이터 → 크루 | 작업 요청 |
| `STATUS_UPDATE` | 수신 크루 → (자기 자신) | 수신 즉시 IN_PROGRESS 기록 (ack) |
| `RESPONSE` | 크루 → 요청자 | 작업 결과 (reply_to로 연결) |
| `FORWARD` | 크루 → 다음 크루 | 체인 전달 |
| `NOTIFY` | 크루 → 오케스트레이터 | 완료/에스컬레이션 알림 |

---

## 통합 메시지 스키마 (messages.jsonl)

```json
{
  "index": 0,
  "timestamp": "2026-02-23T10:00:00Z",
  "bead_id": "sc-001",
  "type": "REQUEST",
  "from": "team_lead",
  "to": "architect",
  "reply_to": null,
  "round": 1,
  "max_rounds": 3,
  "payload": {
    "task": "서비스 아키텍처 설계",
    "context": {
      "project": "...",
      "requirements": ["..."],
      "files": ["..."],
      "prev_index": null
    },
    "deliverables": ["아키텍처 다이어그램", "API 명세"],
    "result": null
  },
  "routing": {
    "on_complete": "devils_advocate",
    "on_changes_requested": "architect",
    "on_escalate": "team_lead",
    "on_approve": "backend_coder",
    "on_reject": null
  },
  "status": "PENDING",
  "status_updated_at": "2026-02-23T10:00:00Z"
}
```

**STATUS_UPDATE 스키마** (수신 즉시 크루가 append):

```json
{
  "index": 3,
  "timestamp": "2026-02-23T10:00:02Z",
  "bead_id": "sc-001",
  "type": "STATUS_UPDATE",
  "from": "devils_advocate",
  "to": null,
  "ref_index": 2,
  "status": "IN_PROGRESS",
  "status_updated_at": "2026-02-23T10:00:02Z"
}
```

**`status_updated_at`**: 모든 메시지에 포함. 상태 변경 시각. 재트리거 판단 기준.

**status 흐름**:
```
[보내는 크루] FORWARD 작성 → status=COMPLETED, status_updated_at=T_sent
[받는 크루]  SendMessage 수신 즉시 → STATUS_UPDATE append, status=IN_PROGRESS, status_updated_at=T_ack
[받는 크루]  작업 완료 → FORWARD/NOTIFY append, status=COMPLETED, status_updated_at=T_done
```

**재트리거 판단**: `now - T_sent > TIMEOUT` 이고 T_ack 없음 → SendMessage 전달 실패 → 재전송

**status 값**: `PENDING` → `IN_PROGRESS` → `COMPLETED` | `CHANGES_REQUESTED` | `APPROVED` | `REJECTED` | `ESCALATED`

---

## SendMessage 신호 구조 (경량)

```json
{
  "bead_id": "sc-001",
  "msg_path": ".aco/runs/sc-001/messages.jsonl",
  "msg_index": 3,
  "type": "FORWARD",
  "from": "architect",
  "to": "devils_advocate"
}
```

크루는 수신 즉시 `msg_path`의 `msg_index` 항목을 읽고 작업 파악.
SendMessage 자체에는 작업 내용 없음 — 오직 "어디 읽어라"만.

---

## 크루 처리 로직 (자율 라우팅)

> 전체 스펙: `specs/AUTONOMOUS-ROUTING-SPEC.md`
> 표준 프롬프트: `specs/CREW-STANDARD-PROMPT.md`

```
[SendMessage 수신] bead_id, msg_path, msg_index, from, to
  ↓
[1] messages.jsonl[msg_index] 읽기
[2] SKILL.md 페르소나로 작업 수행
[3] 라우팅 알고리즘 실행:
      CHANGES_REQUESTED + round >= max_rounds → NOTIFY  to on_escalate
      CHANGES_REQUESTED + round < max_rounds  → FORWARD to on_changes_requested, round++
      APPROVED                                → FORWARD to on_approve (없으면 NOTIFY)
      COMPLETED                               → FORWARD to on_complete (없으면 NOTIFY)
      ESCALATED                               → NOTIFY  to on_escalate
[4] messages.jsonl에 outgoing 메시지 append (routing 테이블 그대로 전파)
[5] history.jsonl에 이벤트 append
[6] SendMessage → next_to (team_lead 중계 없음)
```

**핵심**: routing 테이블은 team_lead가 처음 한 번 설정. 이후 모든 FORWARD가 동일 테이블 전파.

---

## N회 루프 구현 패턴

라우팅 테이블 + round/max_rounds로 루프를 **선언적**으로 정의.
크루는 routing 테이블만 따른다. 루프 로직을 직접 구현하지 않는다.

### Devil's Advocate → Architect 루프

```json
{
  "type": "REQUEST",
  "from": "team_lead",
  "to": "architect",
  "round": 1,
  "max_rounds": 3,
  "routing": {
    "on_complete": "devils_advocate",
    "on_changes_requested": "architect",
    "on_escalate": "team_lead",
    "on_approve": "backend_coder"
  }
}
```

**루프 제어**:
- `CHANGES_REQUESTED` + `round < max_rounds` → architect로 FORWARD, round++
- `CHANGES_REQUESTED` + `round >= max_rounds` → team_lead로 NOTIFY (에스컬레이션)
- `APPROVED` → backend_coder로 FORWARD

### Coder → Reviewer → Coder 루프

```json
{
  "type": "REQUEST",
  "from": "team_lead",
  "to": "frontend_coder",
  "round": 1,
  "max_rounds": 3,
  "routing": {
    "on_complete": "frontend_reviewer",
    "on_changes_requested": "frontend_coder",
    "on_escalate": "team_lead",
    "on_approve": "unit_tester"
  }
}
```

**루프 제어**:
- `CHANGES_REQUESTED` + `round < 3` → frontend_coder 재작업, round++
- `CHANGES_REQUESTED` + `round >= 3` → team_lead 에스컬레이션
- `APPROVED` → unit_tester로 FORWARD

---

## 커스텀 루프 패턴

routing 테이블 필드만 바꾸면 어떤 루프든 선언적으로 정의 가능.

### 단방향 체인 (루프 없음)
```json
"routing": {
  "on_complete": "next_crew",
  "on_changes_requested": null,
  "on_escalate": "team_lead"
}
```

### 3자 순환 루프 (A → B → C → A)
```json
// A 메시지 routing
"routing": { "on_complete": "B" }

// B 메시지 routing
"routing": { "on_complete": "C" }

// C 메시지 routing
"routing": { "on_complete": "A", "on_approve": "next_phase_crew" }
```

### 병렬 분기 fan-out (미래 확장)
```json
"routing": {
  "on_complete": ["frontend_coder", "backend_coder"],
  "on_all_complete": "qa_gate"
}
```

---

## history.jsonl 스키마 (불변 로그)

```json
{
  "timestamp": "2026-02-23T10:00:00Z",
  "bead_id": "sc-001",
  "event": "crew_complete",
  "from_crew": "architect",
  "to_crew": "devils_advocate",
  "msg_index": 0,
  "reply_index": 1,
  "phase": "design",
  "round": 1,
  "status": "COMPLETED",
  "payload": {
    "message": "설계 완료 요약",
    "files": [],
    "metrics": { "model": "opus", "duration_sec": 45 }
  }
}
```

event 종류: `session_init` | `crew_start` | `crew_complete` | `loop_escalate` | `approved` | `session_end`

---

## 페이즈 네비게이션

**phase-plan.json** — 전체 페이즈 시퀀스의 정의. 크루의 내비게이션 맵.

```
.aco/runs/shared/phase-plan.json
  phases[0]: design    → crews: [architect, devils_advocate]
  phases[1]: impl      → tracks: [frontend, backend, db] (병렬)
  phases[2]: review    → crews: [*_reviewer]
  phases[3]: qa        → crews: [unit_tester, e2e_tester]
  phases[4]: docs      → crews: [doc_writer, devops]
```

각 메시지에 `phase_index` + `step_index` 포함:

```json
{
  "phase_index": 0,
  "phase": "design",
  "step_index": 0
}
```

크루가 이 두 값을 읽으면:
- **"나는 phase 0(design)의 step 0번째 작업 중"** — 자기 위치 인지
- phase-plan.json의 `phases[phase_index]`를 보면 루프 조건과 다음 페이즈 파악
- `routing.next_phase_index`로 페이즈 전환 트리거

**크루 루프 vs 페이즈 루프**:
- **크루 루프**: 동일 phase_index 내에서 round++ (architect ↔ devils_advocate)
- **페이즈 루프**: phase_index++ + step_index=0 리셋 (design → impl → review...)

---

## 파일명 단순화 결정

| 기존 | 신규 | 이유 |
|------|------|------|
| `query.jsonl` + `response.jsonl` | `messages.jsonl` | 구조 동일, index+reply_to로 충분 |
| 2개 파일 | 1개 파일 | 루프 시 query/response 경계 모호해짐 |

---

## 디렉토리 구조

```
.aco/runs/
├── {bead-id}/
│   ├── messages.jsonl    <- 모든 메시지 (REQUEST/RESPONSE/FORWARD/NOTIFY)
│   └── history.jsonl     <- 불변 이벤트 로그 (감사 추적)
└── shared/
    ├── crew-roster.json  <- 크루 등록 (모델, rig, 페르소나)
    └── review-rules.md   <- status 코드 + 루프 제한 규칙
```

`messages.jsonl` = 살아있는 통신 채널 (크루가 읽고 쓰고 라우팅)
`history.jsonl` = 감사 로그 (append only)

---

## 실제 흐름 예시

```
team_lead
  → [REQUEST index:0] architect (query.jsonl)
  → SendMessage{"to":"architect", "index":0}

architect (작업 수행 ~4분)
  → [COMPLETED] response.jsonl index:0 기록
  → [FORWARD index:1] query.jsonl에 devils_advocate용 항목 추가
  → SendMessage{"to":"team_lead"} "완료, da에 index 1 보내줘"

team_lead
  → SendMessage{"to":"devils_advocate", "index":1}

devils_advocate (작업 수행)
  → [CHANGES_REQUESTED] response.jsonl index:1 기록
  → 5렌즈 비판 완료 (확장성/보안/비용/복잡성/대안)
  → SendMessage{"to":"team_lead"} "비판 완료"
```

크루가 직접 다음 크루에 SendMessage → 완전 자율 체인 동작.
STATUS_UPDATE + retrigger-check.sh로 전달 실패 자동 감지.
