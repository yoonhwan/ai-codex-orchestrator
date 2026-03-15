#!/bin/bash
# AI Codex Orchestrator 세션 초기화
# 사용법: ./scripts/session-init.sh <bead-id> [bead-title]

BEAD_ID="${1:-test-001}"
BEAD_TITLE="${2:-$BEAD_ID}"
ACO_HOME="${ACO_HOME:-$HOME/.aco}"
SESSION_DIR="${ACO_HOME}/runs/${BEAD_ID}"

mkdir -p "${SESSION_DIR}"

# ── 중복 실행 방지 ──
if [ -f "${SESSION_DIR}/messages.jsonl" ]; then
  echo "⚠️  세션 이미 초기화됨: ${SESSION_DIR}"
  echo "   재초기화 필요 시: rm -rf ${SESSION_DIR} 후 재실행"
  exit 0
fi

TS="$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"
MSG_ID=$(python3 -c "import uuid; print(str(uuid.uuid4()))")

# messages.jsonl 초기화
cat >> "${SESSION_DIR}/messages.jsonl" << EOF
{"id":"${MSG_ID}","timestamp":"${TS}","bead_id":"${BEAD_ID}","type":"NOTIFY","from":"team_lead","to":"team_lead","reply_to":null,"phase_index":-1,"phase":"init","step_index":0,"round":0,"max_rounds":null,"status":"IN_PROGRESS","payload":{"task":"session_init","context":{},"deliverables":[],"result":null},"routing":{}}
EOF

# history.jsonl 초기화
cat >> "${SESSION_DIR}/history.jsonl" << EOF
{"timestamp":"${TS}","bead_id":"${BEAD_ID}","event":"session_init","from":"team_lead","to":null,"msg_id":"${MSG_ID}","reply_id":null,"phase":"init","round":0,"status":"IN_PROGRESS","payload":{"message":"세션 초기화: ${BEAD_TITLE}","files":[],"metrics":{}}}
EOF

# crew-status.json 초기화
echo '{}' > "${SESSION_DIR}/crew-status.json"

# phase-state.json 초기화
cat > "${SESSION_DIR}/phase-state.json" << EOF
{"bead_id":"${BEAD_ID}","current_phase_index":0,"phases":{}}
EOF

echo "세션 초기화 완료: ${SESSION_DIR}"
echo "  messages.jsonl, history.jsonl, phase-state.json 생성됨"
echo ""
echo "다음: bead-plan.json 작성 후 첫 phase 시작"
echo "  cp ${ACO_HOME}/templates/bead-plan.template.json ${SESSION_DIR}/bead-plan.json"
