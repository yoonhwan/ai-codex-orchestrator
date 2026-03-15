#!/bin/bash
# AI Codex Orchestrator teardown.sh — 완주 후 자동 정리
# 사용법: bash teardown.sh <bead-id> <session-name> [output-dir]
#
# 동작:
#   1. 결과물 파일 목록 수집
#   2. messages.jsonl에 architect 완주 NOTIFY append
#   3. team_lead / architect 창 제외한 모든 크루 창 닫기
#   4. 구 런타임 디렉토리 정리

ACO_HOME="${ACO_HOME:-$HOME/.aco}"

BEAD_ID="$1"
SESSION_NAME="$2"
OUTPUT_DIR="$3"

if [ -z "$BEAD_ID" ] || [ -z "$SESSION_NAME" ]; then
  echo "사용법: bash teardown.sh <bead-id> <session-name> [output-dir]"
  exit 1
fi

SESSION_DIR="${ACO_HOME}/runs/${BEAD_ID}"
MESSAGES="${SESSION_DIR}/messages.jsonl"

# output-dir이 지정되지 않으면 bead-plan.json에서 읽기
if [ -z "$OUTPUT_DIR" ]; then
  if [ -f "${SESSION_DIR}/bead-plan.json" ]; then
    OUTPUT_DIR=$(python3 -c "
import json
with open('${SESSION_DIR}/bead-plan.json') as f:
    print(json.load(f).get('output_dir', ''))
" 2>/dev/null)
  fi
fi

if [ -z "$OUTPUT_DIR" ]; then
  echo "⚠️  output-dir 미지정 — 결과물 수집 건너뜀"
fi

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║   🎉 ACO Teardown                        ║"
echo "╚══════════════════════════════════════════╝"
echo "  bead: ${BEAD_ID}"
echo "  session: ${SESSION_NAME}"
echo ""

# ── 1. 결과물 파일 목록 수집 ──
FILES="[]"
if [ -n "$OUTPUT_DIR" ] && [ -d "$OUTPUT_DIR" ]; then
  echo "=== 결과물 수집 ==="
  FILES_JSON=$(python3 -c "
import os, json, glob
output_dir = os.path.expanduser('${OUTPUT_DIR}')
found = []
for pattern in ['*.py','*.html','*.js','*.css','*.md','*.json']:
    for f in glob.glob(os.path.join(output_dir, '**', pattern), recursive=True):
        if '/.git/' in f: continue
        size = os.path.getsize(f)
        rel = os.path.relpath(f, output_dir)
        found.append({'path': rel, 'size': size})
        print(f'  {rel} ({size:,} bytes)')
print(json.dumps(found), file=__import__('sys').stderr)
" 2>/tmp/teardown_files.json)
  FILES=$(cat /tmp/teardown_files.json 2>/dev/null || echo "[]")
  echo ""
fi

# ── 2. messages.jsonl에 architect 완주 NOTIFY append ──
echo "=== architect 완주 NOTIFY 기록 ==="
python3 << PYEOF
import json, uuid
from datetime import datetime, timezone

bead_id   = "${BEAD_ID}"
msg_path  = "${MESSAGES}"
files     = ${FILES}

ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"

# 마지막 doc_writer NOTIFY의 id를 reply_to로
reply_to = None
try:
    with open(msg_path) as f:
        for line in f:
            try:
                m = json.loads(line.strip())
                if m.get("from") == "doc_writer" and m.get("type") == "NOTIFY":
                    reply_to = m.get("id")
            except: pass
except: pass

notify = {
    "id": str(uuid.uuid4()),
    "timestamp": ts,
    "bead_id": bead_id,
    "type": "NOTIFY",
    "from": "teardown",
    "to": "architect",
    "reply_to": reply_to,
    "phase_index": -1,
    "phase": "teardown",
    "status": "COMPLETED",
    "payload": {
        "task": "완주 요약",
        "result": {
            "summary": f"전체 파이프라인 완주. 결과물 {len(files)}개 생성.",
            "files": files,
            "docs": [f for f in files if "docs/" in f.get("path","") or f.get("path","").endswith(".md")],
            "source_files": [f for f in files if not f.get("path","").endswith(".md")],
            "notes": "architect/team_lead 창 보존. 후속 대화 가능. docs/ 포함 전체 결과물 수록."
        }
    }
}

with open(msg_path, "a") as f:
    f.write(json.dumps(notify, ensure_ascii=False) + "\n")
print(f"  완주 NOTIFY append 완료 (id={notify['id'][:8]}...)")
PYEOF

echo ""

# ── 2.5. 결과물 커밋 + PR 생성 (output_dir이 git repo인 경우) ──
if [ -n "$OUTPUT_DIR" ] && { [ -d "${OUTPUT_DIR}/.git" ] || git -C "${OUTPUT_DIR}" rev-parse --git-dir &>/dev/null; }; then
  echo "=== 결과물 커밋 + PR ==="
  BEAD_TITLE=$(python3 -c "
import json
with open('${SESSION_DIR}/bead-plan.json') as f:
    print(json.load(f).get('title', '${BEAD_ID}'))
" 2>/dev/null || echo "${BEAD_ID}")

  cd "${OUTPUT_DIR}"
  BRANCH_NAME="bead/${BEAD_ID}"
  git checkout -b "${BRANCH_NAME}" 2>/dev/null || git checkout "${BRANCH_NAME}" 2>/dev/null || true
  git add -A
  git diff --cached --quiet || {
    git commit -m "$(cat <<EOF
[기능] ${BEAD_TITLE}

Bead: ${BEAD_ID}
자동 생성된 커밋 (ACO teardown)
EOF
)"
    echo "  ✅ 커밋 완료: ${BRANCH_NAME}"

    # PR 생성 (gh CLI 있을 때만)
    if command -v gh &>/dev/null; then
      gh pr create --title "${BEAD_TITLE}" --body "$(cat <<EOF
## Bead
- ID: \`${BEAD_ID}\`
- 자동 생성된 PR (ACO teardown)

## 결과물
$(python3 -c "
import json
files = ${FILES}
for f in files:
    print(f'- \`{f[\"path\"]}\` ({f[\"size\"]:,} bytes)')
" 2>/dev/null || echo "- 파일 목록 로드 실패")
EOF
)" 2>/dev/null && echo "  ✅ PR 생성 완료" || echo "  ⚠️ PR 생성 실패 (리모트 없음 또는 gh 미인증)"
    else
      echo "  ⚠️ gh CLI 없음 — PR 생성 건너뜀"
    fi
  }
  cd - >/dev/null
  echo ""
fi

# ── 3. 크루 창 닫기 (team_lead, architect, dashboard 보존) ──
echo "=== 크루 창 정리 (architect/team_lead 보존) ==="
KEEP_WINDOWS="dashboard msg:arch msg:be msg:fe architect team-lead team_lead"

if tmux has-session -t "${SESSION_NAME}" 2>/dev/null; then
  tmux list-windows -t "${SESSION_NAME}" -F "#{window_name}" 2>/dev/null | while read win; do
    KEEP=false
    for k in $KEEP_WINDOWS; do
      [ "$win" = "$k" ] && KEEP=true && break
    done
    if [ "$KEEP" = "false" ]; then
      tmux kill-window -t "${SESSION_NAME}:${win}" 2>/dev/null && echo "  ✖ 닫음: $win"
    else
      echo "  ✔ 보존: $win"
    fi
  done
else
  echo "  tmux 세션 없음 (이미 종료됨)"
fi

echo ""

# ── 4. 구 런타임 디렉토리 정리 (7일 이상 된 것만 삭제, 현재 bead 보존) ──
echo "=== 구 런타임 정리 (7일 이상) ==="
RUNS_DIR="${ACO_HOME}/runs"
CUTOFF_DAYS=7
find "${RUNS_DIR}" -mindepth 1 -maxdepth 1 -type d -mtime +${CUTOFF_DAYS} 2>/dev/null | while read old_dir; do
  old=$(basename "$old_dir")
  [ "$old" = "${BEAD_ID}" ] && continue
  rm -rf "$old_dir"
  echo "  🗑 삭제 (${CUTOFF_DAYS}일+): $old"
done
echo "  ✔ 보존: ${BEAD_ID} + 최근 ${CUTOFF_DAYS}일 세션"

echo ""
echo "══════════════════════════════════════════"
echo "  ✅ Teardown 완료"
echo "  architect 창에서 완주 결과 확인 가능"
echo "  tmux -CC attach -t ${SESSION_NAME}"
echo "══════════════════════════════════════════"
echo ""
