#!/bin/bash
# AI Codex Orchestrator 크루 tmux window 스폰
# 각 크루를 개별 tmux window에서 interactive claude로 실행
#
# 사용법:
#   bash spawn-crew.sh architect devils_advocate \
#     --bead-id aco-xxx [--session aco-073038]
#
# 옵션:
#   --bead-id <id>     bead ID (필수)
#   --session <name>   tmux 세션명 (기본: aco-{bead-id 끝 6자리})

ACO_HOME="${ACO_HOME:-$HOME/.aco}"
ROSTER="${ACO_HOME}/shared/crew-roster.json"
SPEC_PATH="${ACO_HOME}/specs/CREW-STANDARD-PROMPT.md"

# ── 인자 파싱 ──
CREWS=()
BEAD_ID=""
SESSION_NAME=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bead-id)  BEAD_ID="$2";      shift 2 ;;
    --session)  SESSION_NAME="$2"; shift 2 ;;
    --*)        shift ;;
    *)          CREWS+=("$1");     shift ;;
  esac
done

# ── 검증 ──
if [ -z "$BEAD_ID" ]; then
  echo "❌ --bead-id 필수"
  exit 1
fi

if [ "${#CREWS[@]}" -eq 0 ]; then
  echo "❌ 크루 이름 최소 1개 필요"
  exit 1
fi

[ -z "$SESSION_NAME" ] && SESSION_NAME="aco-${BEAD_ID: -6}"
SESSION_DIR="${ACO_HOME}/runs/${BEAD_ID}"

if ! tmux has-session -t "${SESSION_NAME}" 2>/dev/null; then
  echo "❌ tmux 세션 없음: ${SESSION_NAME}"
  echo "   먼저: bash ~/.aco/scripts/dashboard.sh ${BEAD_ID}"
  exit 1
fi

if [ ! -d "${SESSION_DIR}" ]; then
  echo "❌ 세션 디렉토리 없음: ${SESSION_DIR}"
  exit 1
fi

# ── 윈도우 이름 매핑 ──
get_window_name() {
  case "$1" in
    architect)         echo "architect" ;;
    devils_advocate)   echo "da"        ;;
    backend_coder)     echo "be-coder"  ;;
    backend_reviewer)  echo "be-review" ;;
    db_reviewer)       echo "db-review" ;;
    frontend_coder)    echo "fe-coder"  ;;
    frontend_reviewer) echo "fe-review" ;;
    db_engineer)       echo "db-eng"    ;;
    unit_tester)       echo "unit-test" ;;
    e2e_tester)        echo "e2e-test"  ;;
    doc_writer)        echo "doc-writer";;
    designer)          echo "designer"  ;;
    dba)               echo "dba"       ;;
    devops)            echo "devops"    ;;
    marketer)          echo "marketer"  ;;
    self_improver)     echo "self-impr" ;;
    librarian)         echo "librarian" ;;
    *)                 echo "${1//_/-}" ;;
  esac
}

# ── 시작 커맨드 결정 (roster 기반) ──
get_startup_cmd() {
  local crew="$1"
  if [ -f "${ROSTER}" ]; then
    python3 -c "
import json, sys
with open('${ROSTER}') as f:
    roster = json.load(f)
for c in roster['crews']:
    if c['name'] == '${crew}':
        rt = c.get('runtime', 'claude')
        model = c.get('model', 'sonnet')
        if rt == 'cli' and model == 'codex':
            print('codex --dangerously-bypass-approvals-and-sandbox')
        elif rt == 'cli' and model == 'gemini':
            model_id = c.get('model_id', 'gemini-3-flash-preview')
            print(f'gemini --approval-mode yolo -m {model_id} --sandbox false --include-directories \$HOME/.aco,\$HOME/.claude/skills')
        else:
            model_flag = f' --model {model}' if model and model not in ('claude', 'default') else ''
            print(f'env -u CLAUDECODE claude --dangerously-skip-permissions{model_flag}')
        sys.exit(0)
# 매핑 없으면 기본값
print('env -u CLAUDECODE claude --dangerously-skip-permissions')
" 2>/dev/null || echo "env -u CLAUDECODE claude --dangerously-skip-permissions"
  else
    echo "env -u CLAUDECODE claude --dangerously-skip-permissions"
  fi
}

# ── 스킬 이름 조회 (roster → fallback: aco-{crew}) ──
get_skill_name() {
  local crew="$1"
  if [ -f "${ROSTER}" ]; then
    python3 -c "
import json
with open('${ROSTER}') as f:
    roster = json.load(f)
for c in roster['crews']:
    if c['name'] == '${crew}':
        print(c.get('skill', 'aco-${crew}'))
        break
else:
    print('aco-${crew///_/-}')
" 2>/dev/null || echo "aco-${crew//_/-}"
  else
    echo "aco-${crew//_/-}"
  fi
}

# ── 초기 컨텍스트 파일 작성 ──
write_init_file() {
  local crew="$1"
  local skill="$2"
  local init_file="${SESSION_DIR}/init-${crew}.md"

  # CREW-STANDARD-PROMPT.md에서 프로토콜 본문 추출 + 변수 치환
  # "스폰 지시문 템플릿" ~ "사용 예시" 사이만 추출, 코드블록 래퍼(```) 제거
  local protocol_content=""
  if [ -f "${SPEC_PATH}" ]; then
    protocol_content=$(python3 -c "
import re
with open('${SPEC_PATH}') as f:
    content = f.read()
# '스폰 지시문 템플릿' ~ '사용 예시' 사이 추출
m = re.search(r'## 스폰 지시문 템플릿\s*\n(.*?)(?=\n---\n\n## 사용 예시)', content, re.DOTALL)
body = m.group(1) if m else content
# 최외곽 코드블록 래퍼만 제거 (첫 줄 \`\`\` 과 마지막 줄 \`\`\`)
lines = body.strip().split('\n')
if lines and lines[0].strip() == '\`\`\`':
    lines = lines[1:]
if lines and lines[-1].strip() == '\`\`\`':
    lines = lines[:-1]
body = '\n'.join(lines)
# 변수 치환
body = body.replace('{CREW_NAME}', '${crew}')
body = body.replace('{SKILL_NAME}', '${skill}')
body = body.replace('{BEAD_ID}', '${BEAD_ID}')
body = body.replace('{BEAD_SESSION_DIR}', '${SESSION_DIR}')
print(body)
" 2>/dev/null)
  fi

  cat > "${init_file}" << INITEOF
# ${crew} 크루 초기 컨텍스트

당신은 **${crew}** 크루입니다.

## SKILL 로드 [필수 — 반드시 실행]
**지금 즉시** Read 도구로 \`~/.claude/skills/${skill}/SKILL.md\` 파일을 읽으십시오.
이 파일의 페르소나, 도구 제한, 프로토콜을 **반드시** 따라야 합니다.
SKILL.md를 읽지 않고 작업하면 안 됩니다.

## 세션 정보
- bead_id: ${BEAD_ID}
- messages.jsonl: ${SESSION_DIR}/messages.jsonl
- history.jsonl:  ${SESSION_DIR}/history.jsonl
- bead-plan.json: ${SESSION_DIR}/bead-plan.json

## 자율 라우팅 프로토콜 [필수 — 작업 완료 후 반드시 실행]

${protocol_content}

## 런타임 파일 보호 [절대 금지]

런타임 디렉토리(${SESSION_DIR}/)의 아래 파일은 **절대 수정/삭제 금지**:
- bead-plan.json
- phase-state.json
- crew-status.json

messages.jsonl만 **append** 가능. 기존 내용 덮어쓰기 금지.

## 작업 트리거

JSON 메시지를 받으면 그것이 당신의 작업 요청입니다.
JSON의 type, payload, routing 필드를 파싱하여 위 프로토콜 Step 0~6을 **반드시** 순서대로 실행하십시오.

**특히 Step 3(라우팅) + Step 4(messages.jsonl append)를 절대 건너뛰지 마십시오.**
이 단계를 빠뜨리면 파이프라인이 멈춥니다.
INITEOF

  echo "${init_file}"
}

# ── 크루당 window 생성 ──
echo "🚀 크루 tmux window 스폰 (session: ${SESSION_NAME})"
echo ""

for crew in "${CREWS[@]}"; do
  win_name=$(get_window_name "$crew")
  skill=$(get_skill_name "$crew")

  # 이미 존재하는 window는 건너뜀
  if tmux list-windows -t "${SESSION_NAME}" -F "#{window_name}" 2>/dev/null | grep -qx "${win_name}"; then
    echo "  ⏭️  ${crew} (${win_name}) — 이미 존재, 건너뜀"
    continue
  fi

  echo "  ✨ ${crew} → window '${win_name}' (skill: ${skill})"

  # 초기 컨텍스트 파일 작성
  init_file=$(write_init_file "$crew" "$skill")

  # tmux window 생성
  tmux new-window -t "${SESSION_NAME}" -n "${win_name}"

  # 시작 커맨드 (roster 기반: claude/codex/gemini)
  startup_cmd=$(get_startup_cmd "$crew")
  tmux send-keys -t "${SESSION_NAME}:${win_name}" \
    "${startup_cmd}" Enter

  # claude 기동 대기: pane 내용이 안정될 때까지 폴링 (최대 30초)
  echo "     대기 중..."
  for _i in $(seq 1 30); do
    sleep 1
    _lines=$(tmux capture-pane -t "${SESSION_NAME}:${win_name}" -p 2>/dev/null | grep -v "^[[:space:]]*$" | wc -l)
    if [ "${_lines}" -gt 3 ]; then
      break
    fi
  done
  # 입력 프롬프트 안정화 대기
  sleep 2

  # 초기 메시지: 텍스트 먼저, 0.5초 후 Enter 분리 전송 (Claude TUI 타이밍 보장)
  tmux send-keys -t "${SESSION_NAME}:${win_name}" \
    "Read ${init_file} for your role and session context. IMPORTANT: You MUST first read your SKILL.md file (path is in the init file) before doing any work. Then wait for a JSON message — that is your task request. When you receive it, follow the 자율 라우팅 프로토콜 (Steps 0-6) in the init file. CRITICAL: After completing your work, you MUST append a FORWARD message to messages.jsonl (Step 4) — without this the pipeline stops."
  sleep 0.5
  tmux send-keys -t "${SESSION_NAME}:${win_name}" "" Enter

  # crew-status.json에 READY 상태 기록 (msg-relay가 기동 완료된 크루에게만 전달)
  python3 -c "
import json, os, datetime
p = '${SESSION_DIR}/crew-status.json'
d = json.load(open(p)) if os.path.exists(p) and os.path.getsize(p) > 0 else {}
d['${crew}'] = {'status': 'READY', 'since': datetime.datetime.utcnow().strftime('%Y-%m-%dT%H:%M:%S.000Z')}
json.dump(d, open(p, 'w'), ensure_ascii=False, indent=2)
"

  echo "     ✓ 완료"
  sleep 1
done

echo ""
echo "✅ 스폰 완료"
echo ""
echo "  window 목록:"
tmux list-windows -t "${SESSION_NAME}" 2>/dev/null | sed 's/^/  /'
