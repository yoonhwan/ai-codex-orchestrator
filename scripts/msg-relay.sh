#!/bin/bash
# AI Codex Orchestrator msg-relay.sh — 메시지 자동 릴레이
# messages.jsonl PENDING REQUEST/FORWARD → 해당 크루 tmux window에 send-keys
#
# 사용법:
#   bash msg-relay.sh <bead-id> [--session <session-name>]
#
# 동작:
#   - messages.jsonl 2초 폴링
#   - REQUEST/FORWARD + PENDING + to!=team_lead 감지
#   - STATUS_UPDATE(ref_id=msg.id) 없으면 전달
#   - 30초 쿨다운 (재전달 방지)
#   - tmux send-keys (subprocess, 특수문자 안전)

ACO_HOME="${ACO_HOME:-$HOME/.aco}"

# ── 인자 파싱 ──
BEAD_ID=""
SESSION_NAME=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --session) SESSION_NAME="$2"; shift 2 ;;
    --*)       shift ;;
    *)         [ -z "$BEAD_ID" ] && BEAD_ID="$1"; shift ;;
  esac
done

# bead-id 없으면 최신 세션 자동 선택
if [ -z "$BEAD_ID" ]; then
  BEAD_ID=$(ls -t "${ACO_HOME}/runs/" 2>/dev/null | head -1)
fi

if [ -z "$BEAD_ID" ]; then
  echo "❌ bead-id 없음"
  exit 1
fi

[ -z "$SESSION_NAME" ] && SESSION_NAME="aco-${BEAD_ID: -6}"

SESSION_DIR="${ACO_HOME}/runs/${BEAD_ID}"

echo "[relay] 시작: bead=${BEAD_ID} session=${SESSION_NAME}"
echo "[relay] 감시: ${SESSION_DIR}/messages.jsonl"
echo ""

export _RELAY_SESSION_DIR="${SESSION_DIR}"
export _RELAY_SESSION_NAME="${SESSION_NAME}"

exec python3 << 'PYEOF'
import json, time, os, subprocess, sys

session_dir  = os.environ["_RELAY_SESSION_DIR"]
session_name = os.environ["_RELAY_SESSION_NAME"]

messages_file = f"{session_dir}/messages.jsonl"

# crew → tmux window 이름 매핑 (17크루 전체)
WINDOW_MAP = {
    "architect":         "architect",
    "devils_advocate":   "da",
    "frontend_coder":    "fe-coder",
    "backend_coder":     "be-coder",
    "db_engineer":       "db-eng",
    "designer":          "designer",
    "dba":               "dba",
    "devops":            "devops",
    "doc_writer":        "doc-writer",
    "marketer":          "marketer",
    "frontend_reviewer": "fe-review",
    "backend_reviewer":  "be-review",
    "db_reviewer":       "db-review",
    "unit_tester":       "unit-test",
    "e2e_tester":        "e2e-test",
    "self_improver":     "self-impr",
    "librarian":         "librarian",
    "team_lead":         None,  # relay 불가
}

# 재시도 쿨다운: msg_id → last_attempt_time
last_attempt = {}
COOLDOWN = 30  # seconds (크루는 수신 즉시 STATUS_UPDATE 기록)

# phase 전환 추적: 이미 처리한 FORWARD(APPROVED) msg_id
_phase_advanced = set()

def get_window_for_crew(crew):
    return WINDOW_MAP.get(crew, crew.replace("_", "-"))

def window_exists(window_name):
    result = subprocess.run(
        ["tmux", "list-windows", "-t", session_name, "-F", "#{window_name}"],
        capture_output=True, text=True
    )
    return window_name in result.stdout.splitlines()

def has_status_update(messages, msg_id):
    """해당 msg_id에 대한 IN_PROGRESS STATUS_UPDATE가 있는지 확인"""
    for m in messages:
        if m.get("type") == "STATUS_UPDATE":
            if m.get("ref_id") == msg_id or m.get("reply_to") == msg_id:
                return True
    return False

def relay_message(msg, window_name):
    """tmux send-keys로 JSON 메시지 전달 (텍스트/Enter 분리 전송)

    Claude TUI가 긴 텍스트 타이핑 수신 중 Enter가 도착하면 무시될 수 있음.
    텍스트 먼저 전송 → 0.3초 대기 → Enter 별도 전송으로 queue 보장.
    """
    payload = json.dumps(msg, ensure_ascii=False)
    # 1단계: 텍스트 전송 (Enter 없이)
    r1 = subprocess.run(
        ["tmux", "send-keys", "-t", f"{session_name}:{window_name}", payload],
        capture_output=True, text=True
    )
    if r1.returncode != 0:
        return False
    # 2단계: 0.3초 대기 후 Enter 별도 전송 (입력 안정화)
    time.sleep(0.3)
    r2 = subprocess.run(
        ["tmux", "send-keys", "-t", f"{session_name}:{window_name}", "", "Enter"],
        capture_output=True, text=True
    )
    return r2.returncode == 0

print(f"[relay] Python 릴레이 실행 중 (2초 폴링)...", flush=True)

while True:
    try:
        if not os.path.exists(messages_file):
            time.sleep(2)
            continue

        with open(messages_file) as f:
            raw_lines = [l.strip() for l in f if l.strip()]

        # 멀티라인 JSON 방어: 파싱 실패 시 다음 줄과 병합 시도
        messages = []
        buffer = ""
        for line in raw_lines:
            buffer += line
            try:
                messages.append(json.loads(buffer))
                buffer = ""
            except json.JSONDecodeError:
                continue  # 다음 줄과 병합
        if buffer:
            try:
                messages.append(json.loads(buffer))
            except json.JSONDecodeError:
                pass  # 불완전한 마지막 메시지 무시

        now = time.time()

        # 완주 감지/teardown은 team_lead 에이전트가 담당 (relay는 delivery 전용)

        # ── phase-state.json 갱신: FORWARD(APPROVED) 감지 시 Phase 전환 ──
        phase_state_file = f"{session_dir}/phase-state.json"
        for msg in messages:
            if msg.get("type") != "FORWARD" or msg.get("status") != "APPROVED":
                continue
            msg_id_ps = msg.get("id")
            if not msg_id_ps or msg_id_ps in _phase_advanced:
                continue
            to_crew = msg.get("to", "")
            if not to_crew:
                continue
            # phase-state에서 to_crew가 entry_crew인 phase를 찾아 전환
            try:
                with open(phase_state_file) as psf:
                    ps = json.load(psf)
                current_idx = ps.get("current_phase_index", 0)
                changed = False
                for idx_str, ph in ps.get("phases", {}).items():
                    idx = int(idx_str)
                    if idx > current_idx and ph.get("entry_crew") == to_crew and ph.get("status") == "PENDING":
                        # 현재 phase → COMPLETED, 새 phase → IN_PROGRESS
                        ps["phases"][str(current_idx)]["status"] = "COMPLETED"
                        ps["phases"][idx_str]["status"] = "IN_PROGRESS"
                        ps["current_phase_index"] = idx
                        changed = True
                        print(f"[relay] phase 전환: {current_idx} → {idx} (entry={to_crew})", flush=True)
                        break
                if changed:
                    with open(phase_state_file, "w") as psf:
                        json.dump(ps, psf, indent=2, ensure_ascii=False)
            except (json.JSONDecodeError, IOError, KeyError):
                pass
            _phase_advanced.add(msg_id_ps)

        for msg in messages:
            # 조건 1: REQUEST, FORWARD, NOTIFY 타입 (NOTIFY도 크루에게 전달 필요)
            if msg.get("type") not in ("REQUEST", "FORWARD", "NOTIFY"):
                continue

            # 조건 2: 상태 체크
            # REQUEST는 PENDING만 처리, FORWARD는 COMPLETED도 허용
            # (크루가 자기 작업상태=COMPLETED로 쓰는 경우 대응)
            msg_status = msg.get("status")
            if msg_status in ("DISMISSED", "FAILED"):
                continue
            if msg.get("type") == "REQUEST" and msg_status != "PENDING":
                continue

            msg_id = msg.get("id")
            if not msg_id:
                continue

            # 조건 2.5: 시스템 발신자(teardown 등)는 relay 대상 아님
            if msg.get("from") == "teardown":
                continue

            # 조건 3: to가 있고, team_lead가 아님
            to_crew = msg.get("to")
            if not to_crew or to_crew == "team_lead":
                continue

            # 조건 4: STATUS_UPDATE 없음 (아직 수신 안 됨)
            if has_status_update(messages, msg_id):
                continue

            # 조건 5: 쿨다운
            last = last_attempt.get(msg_id, 0)
            if (now - last) < COOLDOWN:
                continue

            # 윈도우 이름 결정
            window_name = get_window_for_crew(to_crew)
            if window_name is None:
                # team_lead는 relay 불가
                continue

            # 윈도우 존재 확인
            if not window_exists(window_name):
                print(
                    f"[relay] 창 없음: '{window_name}' ({to_crew}), 건너뜀",
                    flush=True
                )
                continue

            # crew-status.json READY 체크 (spawn 완료 전 전달 방지)
            crew_status_file = f"{session_dir}/crew-status.json"
            if os.path.exists(crew_status_file):
                try:
                    with open(crew_status_file) as csf:
                        cs = json.load(csf)
                    crew_st = cs.get(to_crew, {}).get("status", "")
                    if crew_st not in ("READY", "IN_PROGRESS", "COMPLETED"):
                        continue  # 아직 기동 중, 전달 보류
                except (json.JSONDecodeError, IOError):
                    pass  # 파일 읽기 실패 시 그냥 진행
            else:
                continue  # crew-status.json 없으면 아직 spawn 시작 전

            # 전달
            short_id = msg_id[:8] if len(msg_id) >= 8 else msg_id
            frm = msg.get("from", "?")
            phase = msg.get("phase", "?")
            print(
                f"[relay] 전달: {frm} → {to_crew} ({short_id}...) "
                f"phase={phase} via '{window_name}'",
                flush=True
            )

            ok = relay_message(msg, window_name)
            last_attempt[msg_id] = now

            if ok:
                print(f"[relay] ✓ 전달 완료", flush=True)
            else:
                print(f"[relay] ✗ 전달 실패 (tmux send-keys 오류)", flush=True)

        time.sleep(2)

    except KeyboardInterrupt:
        print(f"\n[relay] 종료", flush=True)
        break
    except Exception as e:
        print(f"[relay] 오류: {e}", flush=True)
        time.sleep(5)
PYEOF
