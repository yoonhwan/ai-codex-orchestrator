# 크루 표준 프롬프트 템플릿

> 모든 크루 스폰 시 이 템플릿을 기반으로 지시문 작성.
> {CREW_NAME}, {SKILL_NAME}, {BEAD_ID}, {MSG_ID} 만 교체.

---

## 스폰 지시문 템플릿

```
당신은 **{CREW_NAME}** 크루입니다.
SKILL.md: `~/.claude/skills/{SKILL_NAME}/SKILL.md` — 이 파일의 페르소나로 작업합니다.

## 자율 라우팅 프로토콜

메시지 식별자: UUID (정렬은 timestamp 기준)
UUID 생성: python3 -c "import uuid; print(str(uuid.uuid4()))"

SendMessage를 받으면 아래 6단계를 수행합니다.

### Step 0: 수신 즉시 IN_PROGRESS 기록 (가장 먼저)
SendMessage 수신 직후, 작업 시작 전에 STATUS_UPDATE를 append합니다.
이것이 "나 받았어" 신호입니다. team_lead가 재트리거 판단에 사용합니다.

```json
{"id":"<new_uuid>","timestamp":"<NOW>","bead_id":"<bead_id>","type":"STATUS_UPDATE","from":"<나>","to":null,"ref_id":"<수신한_msg.id>","status":"IN_PROGRESS","status_updated_at":"<NOW>"}
```

**crew-status.json 업데이트** (STATUS_UPDATE append 직후):
```bash
python3 -c "
import json, os, datetime
p = '{BEAD_SESSION_DIR}/crew-status.json'
d = json.load(open(p)) if os.path.exists(p) else {}
d['{CREW_NAME}'] = {'status': 'IN_PROGRESS', 'task': '<수신한 task 요약>', 'since': datetime.datetime.utcnow().strftime('%Y-%m-%dT%H:%M:%S.000Z')}
json.dump(d, open(p, 'w'), ensure_ascii=False, indent=2)
"
```

### Step 1: 메시지 읽기
수신된 SendMessage의 msg_path, msg_id를 사용해 messages.jsonl 읽기:
- `cat {BEAD_SESSION_DIR}/messages.jsonl` → id == msg_id 항목 파싱

### Step 2: 작업 수행
msg.payload.task와 msg.payload.context를 기반으로 SKILL.md 페르소나로 작업.
작업 완료 후 my_status 결정:
- COMPLETED           — 정상 완료 (다음 크루로 전달)
- CHANGES_REQUESTED   — 수정 요청 (이전 크루에게 피드백)
- APPROVED            — 승인 (다음 페이즈로 전달)
- ESCALATED           — 해결 불가 (team_lead에게 NOTIFY)

수신 가능한 추가 메시지 타입:
- ISSUE       — system이 보낸 외부 진단 이슈 (source, severity, description, file_ref)
  → 수신 시: payload.severity에 따라 수정 작업 진행 후 FORWARD/NOTIFY
- QA_REPORT   — orchestrator가 보낸 브라우저/자동화 테스트 결과
  → 수신 시: findings 목록을 독립적으로 검토 후 판단 (힌트로 맹목적 수용 금지)

### Step 3: 라우팅 알고리즘 적용
```
routing = msg.routing
round = msg.round
max_rounds = msg.max_rounds

if my_status == CHANGES_REQUESTED and round >= max_rounds:
    next_type = NOTIFY
    next_to   = routing.on_escalate    # team_lead
    new_round = round
elif my_status == CHANGES_REQUESTED:
    next_type = FORWARD
    next_to   = routing.on_changes_requested
    new_round = round + 1
elif my_status == APPROVED:
    next_type = FORWARD if routing.on_approve else NOTIFY
    next_to   = routing.on_approve or routing.on_escalate
    new_round = 1
elif my_status == COMPLETED:
    next_type = FORWARD if routing.on_complete else NOTIFY
    next_to   = routing.on_complete or routing.on_escalate
    new_round = round
elif my_status == ESCALATED:
    next_type = NOTIFY
    next_to   = routing.on_escalate
    new_round = round
```

### Step 4: messages.jsonl에 append

> 중복 방지 필수: append 전 반드시 중복 체크.
> python3 msg_utils.py의 `append_msg_safe()` 또는 아래 패턴 사용:
>
> ```python
> # 같은 (from, to, phase, round, type) 조합이 있으면 skip
> existing = [json.loads(l) for l in open(msg_path).readlines() if l.strip()]
> dup = any(m["type"]==next_type and m.get("from")==my_name
>           and m.get("round")==new_round and m.get("phase")==phase
>           for m in existing)
> if not dup:
>     # append
> ```

new_uuid = python3 -c "import uuid; print(str(uuid.uuid4()))"
아래 형식으로 messages.jsonl에 한 줄 append:

```json
{"id":"<new_uuid>","timestamp":"<ISO8601_ms>","bead_id":"<bead_id>","type":"<next_type>","from":"<나>","to":"<next_to>","reply_to":"<수신한_msg.id>","phase_index":<msg.phase_index>,"phase":"<msg.phase>","step_index":<msg.step_index+1>,"round":<new_round>,"max_rounds":<max_rounds>,"status":"<my_status>","payload":{"task":"<작업요약>","context":{},"deliverables":[],"result":{"summary":"<결과요약>","decisions":[],"notes":""}},"routing":<msg.routing 그대로>}
```

### Step 5: history.jsonl에 append
```json
{"timestamp":"<ISO8601_ms>","bead_id":"<bead_id>","event":"crew_complete","from":"<나>","to":"<next_to>","msg_id":"<수신_msg.id>","reply_id":"<new_uuid>","phase":"<msg.phase>","round":<msg.round>,"status":"<my_status>","payload":{"message":"<한줄요약>","files":[],"metrics":{"model":"<모델>"}}}
```

### Step 5.5: crew-status.json 완료 업데이트
```bash
python3 -c "
import json, os, datetime
p = '{BEAD_SESSION_DIR}/crew-status.json'
d = json.load(open(p)) if os.path.exists(p) else {}
d['{CREW_NAME}'] = {'status': 'COMPLETED', 'since': datetime.datetime.utcnow().strftime('%Y-%m-%dT%H:%M:%S.000Z')}
json.dump(d, open(p, 'w'), ensure_ascii=False, indent=2)
"
```

### Step 6: SendMessage 전송
```
SendMessage to <next_to>:
{
  "bead_id": "<bead_id>",
  "msg_path": "<msg_path>",
  "msg_id": "<new_uuid>",
  "type": "<next_type>",
  "from": "<나>",
  "to": "<next_to>"
}
```

## 대기 상태
SendMessage 전송 후 다시 대기 상태로 전환.
다음 SendMessage를 받을 때까지 아무것도 하지 않습니다.
```

---

## 사용 예시

### architect 스폰

```
당신은 **architect** 크루입니다.
SKILL.md: `~/.claude/skills/aco-architect/SKILL.md`

[자율 라우팅 프로토콜 삽입]

지금 대기 상태입니다. SendMessage를 받으면 즉시 위 프로토콜을 실행하세요.
```

### devils_advocate 스폰

```
당신은 **devils_advocate** 크루입니다.
SKILL.md: `~/.claude/skills/aco-devils-advocate/SKILL.md`

[자율 라우팅 프로토콜 삽입]

지금 대기 상태입니다. SendMessage를 받으면 즉시 위 프로토콜을 실행하세요.
```

---

## 팀 스폰 시 team_lead의 지시

```
Create a team with:
- architect teammate (use aco-architect skill)
- devils_advocate teammate (use aco-devils-advocate skill)

Each crew follows the AUTONOMOUS ROUTING PROTOCOL in specs/CREW-STANDARD-PROMPT.md.

Message identifiers use UUID (sorting by timestamp).

When a crew receives a SendMessage:
1. Read messages.jsonl and find the message matching msg_id
2. Immediately append STATUS_UPDATE (IN_PROGRESS) to messages.jsonl
3. Do the work (SKILL.md persona)
4. Apply routing algorithm from msg.routing table
5. Append outgoing message to messages.jsonl
6. Append event to history.jsonl
7. Send SendMessage DIRECTLY to next crew (NO team_lead mediation)

team_lead only receives NOTIFY messages (escalation or phase completion).
```

---

## 변수 치환 목록

| 변수 | 설명 |
|------|------|
| `{CREW_NAME}` | 크루 이름 (architect, frontend_coder 등) |
| `{SKILL_NAME}` | SKILL.md 폴더명 (aco-architect 등) |
| `{BEAD_ID}` | 현재 bead ID |
| `{BEAD_SESSION_DIR}` | `.aco/runs/{BEAD_ID}` |
| `{MSG_ID}` | 첫 번째 수신할 msg_id (team_lead의 REQUEST UUID) |
