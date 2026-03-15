#!/bin/bash
# AI Codex Orchestrator tmux CC 대시보드
# 사용법:
#   bash ~/.aco/scripts/dashboard.sh                  # 최신 세션 자동 선택
#   bash ~/.aco/scripts/dashboard.sh aco-stt-mp-xxx   # 특정 세션
#   bash ~/.aco/scripts/dashboard.sh aco-xxx --no-crews  # 모니터만

ACO_HOME="${ACO_HOME:-$HOME/.aco}"
SCRIPTS="${ACO_HOME}/scripts"

# ── 인자 파싱 ──
BEAD_ID=""
NO_CREWS=false
SPAWN_NEW=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-crews)   NO_CREWS=true; shift ;;
    --spawn-new)  SPAWN_NEW=true; shift ;;
    --*)          shift ;;
    *)            [ -z "$BEAD_ID" ] && BEAD_ID="$1"; shift ;;
  esac
done

# 최신 세션 자동 선택
if [ -z "$BEAD_ID" ]; then
  BEAD_ID=$(ls -t "${ACO_HOME}/runs/" 2>/dev/null | head -1)
fi

if [ -z "$BEAD_ID" ]; then
  echo "❌ 활성 세션 없음"; exit 1
fi

SESSION_DIR="${ACO_HOME}/runs/${BEAD_ID}"
SESSION_NAME="aco-${BEAD_ID: -6}"

echo "ACO CC 대시보드 시작: ${BEAD_ID}"
echo "  tmux 세션: ${SESSION_NAME}"
[ "${NO_CREWS}" = true ] && echo "  모드: --no-crews (모니터만)"

# 기존 세션 종료
tmux kill-session -t "${SESSION_NAME}" 2>/dev/null || true

# ── 세션 생성 (daemon mode) ──
# 연결: iTerm2에서 tmux -CC attach -t SESSION_NAME
tmux new-session -d -s "${SESSION_NAME}" -x 220 -y 50

# ═══════════════════════════════════════
# Window 0: dashboard (4-pane)
# ═══════════════════════════════════════
tmux rename-window -t "${SESSION_NAME}:0" "dashboard"

# 4-pane 레이아웃: pane ID 캡처 방식 (시각적 인덱스 재정렬 버그 회피)
#   split-window -v 이후 우측 pane의 시각적 인덱스가 0→1→2로 밀려
#   send-keys -t 0.1/0.2/0.3 이 엉뚱한 pane을 타격하는 문제 해결.

# Pane 0 (좌상): 전체 메시지 흐름
# 세션 생성 직후 pane 0이 활성화된 상태로 명령 전송
tmux send-keys -t "${SESSION_NAME}:0.0" \
  "watch -n2 python3 '${SCRIPTS}/monitor-messages.py' '${SESSION_DIR}' all" Enter

# Pane 1 (우상): 수평 분할 — ID 캡처
RIGHT_PANE=$(tmux split-window -h -t "${SESSION_NAME}:0.0" -P -F "#{pane_id}")
tmux send-keys -t "${RIGHT_PANE}" \
  "watch -n2 python3 '${SCRIPTS}/monitor-phase.py' '${SESSION_DIR}'" Enter

# Pane 2 (좌하): 좌측(pane 0) 수직 분할 — ID 캡처
BOTTOM_LEFT=$(tmux split-window -v -t "${SESSION_NAME}:0.0" -P -F "#{pane_id}")
tmux send-keys -t "${BOTTOM_LEFT}" \
  "watch -n3 python3 '${SCRIPTS}/monitor-files.py' '${SESSION_DIR}'" Enter

# Pane 3 (우하): 우측(RIGHT_PANE) 수직 분할 — ID 캡처
BOTTOM_RIGHT=$(tmux split-window -v -t "${RIGHT_PANE}" -P -F "#{pane_id}")
tmux send-keys -t "${BOTTOM_RIGHT}" \
  "ACO_HOME='${ACO_HOME}' bash '${SCRIPTS}/msg-relay.sh' '${BEAD_ID}' --session '${SESSION_NAME}'" Enter

# ═══════════════════════════════════════
# Window 1: team-lead (orchestrator — 항상 보존)
# ═══════════════════════════════════════
tmux new-window -t "${SESSION_NAME}" -n "team-lead"
tmux send-keys -t "${SESSION_NAME}:team-lead" \
  "env -u CLAUDECODE claude --dangerously-skip-permissions" Enter

# team-lead init 파일 작성 후 대기 (spawn-crew.sh가 나중에 init 전달)
TEAM_LEAD_INIT="${SESSION_DIR}/init-team_lead.md"
cat > "${TEAM_LEAD_INIT}" << TLINIT
# team_lead 오케스트레이터 초기 컨텍스트

당신은 **team_lead** 오케스트레이터입니다.
SKILL.md: \`~/.claude/skills/aco-team-lead/SKILL.md\`

## 세션 정보
- bead_id: ${BEAD_ID}
- session_name: ${SESSION_NAME}
- messages.jsonl: ${SESSION_DIR}/messages.jsonl
- bead-plan.json: ${SESSION_DIR}/bead-plan.json

## 지시
SKILL.md의 UC1 Loopback 감시 루프를 즉시 시작하십시오.
30초마다 messages.jsonl을 읽고 Phase Gate / stuck / 완주를 감시합니다.
relay(msg-relay.sh)가 delivery를 담당하므로 당신은 messages.jsonl append만 합니다.
TLINIT

# team-lead 기동 대기 후 init 전달
for _i in $(seq 1 30); do
  sleep 1
  _lines=$(tmux capture-pane -t "${SESSION_NAME}:team-lead" -p 2>/dev/null | grep -v "^[[:space:]]*$" | wc -l)
  [ "${_lines}" -gt 3 ] && break
done
sleep 2
tmux send-keys -t "${SESSION_NAME}:team-lead" \
  "Read ${TEAM_LEAD_INIT} and start the orchestration loop immediately."
sleep 0.5
tmux send-keys -t "${SESSION_NAME}:team-lead" "" Enter
echo "  ✅ team-lead 창 생성 완료 (orchestrator)"

# ═══════════════════════════════════════
# Window 3: msg:arch
# ═══════════════════════════════════════
tmux new-window -t "${SESSION_NAME}" -n "msg:arch"
tmux send-keys -t "${SESSION_NAME}:msg:arch" \
  "watch -n2 python3 '${SCRIPTS}/monitor-messages.py' '${SESSION_DIR}' architect" Enter

# ═══════════════════════════════════════
# Window 4: msg:be
# ═══════════════════════════════════════
tmux new-window -t "${SESSION_NAME}" -n "msg:be"
tmux send-keys -t "${SESSION_NAME}:msg:be" \
  "watch -n2 python3 '${SCRIPTS}/monitor-messages.py' '${SESSION_DIR}' backend" Enter

# ═══════════════════════════════════════
# Window 5: msg:fe
# ═══════════════════════════════════════
tmux new-window -t "${SESSION_NAME}" -n "msg:fe"
tmux send-keys -t "${SESSION_NAME}:msg:fe" \
  "watch -n2 python3 '${SCRIPTS}/monitor-messages.py' '${SESSION_DIR}' frontend" Enter

# ═══════════════════════════════════════
# 전체 크루 선오픈 (bead-plan.json 파싱)
# ═══════════════════════════════════════
if [ "${NO_CREWS}" = false ]; then
  BEAD_PLAN="${SESSION_DIR}/bead-plan.json"

  # bead-plan.json 폴링 대기 (race condition 방지)
  _WAIT=0
  while [ ! -f "${BEAD_PLAN}" ] && [ "${_WAIT}" -lt 10 ]; do
    echo "  bead-plan.json 대기 중... (${_WAIT}s)"
    sleep 1
    _WAIT=$((_WAIT + 1))
  done
  if [ ! -f "${BEAD_PLAN}" ]; then
    echo "  ERROR: bead-plan.json 없음 (10초 대기 초과) — 크루 스폰 중단" >&2
    exit 1
  fi

  if [ -f "${BEAD_PLAN}" ]; then
    echo ""
    echo "  bead-plan.json 파싱 → 전체 크루 선오픈..."

    export _DASH_BEAD_PLAN="${BEAD_PLAN}"
    ALL_CREWS=$(python3 << 'PYEOF'
import json, os, sys

bead_plan_path = os.environ.get("_DASH_BEAD_PLAN", "")
with open(bead_plan_path) as f:
    plan = json.load(f)

crews = set()

def extract_routing_crews(routing):
    if not routing:
        return
    for key in ("on_complete", "on_changes_requested"):
        val = routing.get(key)
        if val and val != "team_lead":
            crews.add(val)

for phase in plan.get("phases", []):
    if not phase.get("parallel") and phase.get("entry_crew"):
        crews.add(phase["entry_crew"])
        extract_routing_crews(phase.get("routing"))

    if phase.get("parallel"):
        for track in phase.get("tracks", []):
            if track.get("entry_crew"):
                crews.add(track["entry_crew"])
            extract_routing_crews(track.get("routing"))

crews.discard("team_lead")
print(" ".join(sorted(crews)))
PYEOF
)

    if [ -n "${ALL_CREWS}" ]; then
      echo "  스폰 대상 크루: ${ALL_CREWS}"
      sleep 1
      # shellcheck disable=SC2086
      bash "${SCRIPTS}/spawn-crew.sh" ${ALL_CREWS} \
        --bead-id "${BEAD_ID}" --session "${SESSION_NAME}" || true
    else
      echo "  크루 추출 실패 — Phase 0 기본 스폰 (architect + da)"
      bash "${SCRIPTS}/spawn-crew.sh" architect devils_advocate \
        --bead-id "${BEAD_ID}" --session "${SESSION_NAME}" || true
    fi

  fi
fi


# ═══════════════════════════════════════
# --spawn-new: bead-plan에 새로 추가된 크루만 스폰
# ═══════════════════════════════════════
if [ "${SPAWN_NEW}" = true ]; then
  BEAD_PLAN="${SESSION_DIR}/bead-plan.json"
  if [ -f "${BEAD_PLAN}" ]; then
    echo ""
    echo "  --spawn-new: 새로 추가된 크루 스폰..."

    # 현재 tmux 창 목록
    EXISTING_WINDOWS=$(tmux list-windows -t "${SESSION_NAME}" -F "#{window_name}" 2>/dev/null | tr '\n' ' ')

    export _DASH_BEAD_PLAN="${BEAD_PLAN}"
    export _DASH_EXISTING="${EXISTING_WINDOWS}"
    NEW_CREWS=$(python3 << 'PYEOF'
import json, os

bead_plan_path = os.environ.get("_DASH_BEAD_PLAN", "")
existing = set(os.environ.get("_DASH_EXISTING", "").split())

with open(bead_plan_path) as f:
    plan = json.load(f)

# crew → window name 매핑 (spawn-crew.sh와 동일)
WINDOW_MAP = {
    "architect": "architect", "devils_advocate": "da",
    "frontend_coder": "fe-coder", "backend_coder": "be-coder",
    "db_engineer": "db-eng", "designer": "designer", "dba": "dba",
    "devops": "devops", "doc_writer": "doc-writer", "marketer": "marketer",
    "frontend_reviewer": "fe-review", "backend_reviewer": "be-review",
    "db_reviewer": "db-review", "unit_tester": "unit-test",
    "e2e_tester": "e2e-test", "self_improver": "self-impr",
}

crews = set()
for phase in plan.get("phases", []):
    if not phase.get("parallel") and phase.get("entry_crew"):
        crews.add(phase["entry_crew"])
        routing = phase.get("routing", {})
        for key in ("on_complete", "on_changes_requested"):
            val = routing.get(key)
            if val and val != "team_lead":
                crews.add(val)
    if phase.get("parallel"):
        for track in phase.get("tracks", []):
            if track.get("entry_crew"):
                crews.add(track["entry_crew"])
            routing = track.get("routing", {})
            for key in ("on_complete", "on_changes_requested"):
                val = routing.get(key)
                if val and val != "team_lead":
                    crews.add(val)

crews.discard("team_lead")

# 이미 창이 있는 크루 제외
new_crews = []
for c in sorted(crews):
    win = WINDOW_MAP.get(c, c.replace("_", "-"))
    if win not in existing:
        new_crews.append(c)

print(" ".join(new_crews))
PYEOF
)

    if [ -n "${NEW_CREWS}" ]; then
      echo "  새 크루: ${NEW_CREWS}"
      # shellcheck disable=SC2086
      bash "${SCRIPTS}/spawn-crew.sh" ${NEW_CREWS} \
        --bead-id "${BEAD_ID}" --session "${SESSION_NAME}" || true
    else
      echo "  새로 추가할 크루 없음"
    fi
  fi
  # --spawn-new 모드에서는 대시보드/모니터 창 건너뛰고 바로 종료
  echo ""
  echo "✅ --spawn-new 완료"
  exit 0
fi

# Window 0으로 복귀
tmux select-window -t "${SESSION_NAME}:0"

echo ""
echo "✅ CC 대시보드 준비 완료!"
echo ""
echo "  iTerm2에서 연결:"
echo "  tmux -CC attach -t ${SESSION_NAME}"
echo ""
echo "  Window 목록:"
echo "    0: dashboard  (4-pane 모니터 + msg-relay)"
echo "    1: team-lead  (오케스트레이터 — Phase Gate + stuck 개입 + 완주 감지)"
echo "    2: msg:arch   (architect 메시지)"
echo "    3: msg:be     (backend 메시지)"
echo "    4: msg:fe     (frontend 메시지)"
if [ "${NO_CREWS}" = false ]; then
echo "    5+: 크루 창   (bead-plan 기반 전체 선오픈)"
echo "    → team-lead 루프 + msg-relay.sh 자동 전달"
fi
echo ""
echo "  SendMessage 전송 후 architect 창 확인:"
echo "  tmux select-window -t ${SESSION_NAME}:architect"
