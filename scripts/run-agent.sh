#!/usr/bin/env bash
# ============================================================================
# run-agent.sh - AI 코딩 도구 통합 비대화형 실행기
# ============================================================================
# 사용법: run-agent.sh <tool> [options] -- <prompt>
#   또는: echo "프롬프트" | run-agent.sh <tool> [options]
#   또는: run-agent.sh <tool> [options] -f <prompt_file>
#
# 지원 도구: gemini | codex | claude | opencode | cursor
# ============================================================================
set -euo pipefail

# ── 색상 정의 ──
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

# ── 기본 설정 ──
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="${AGENT_WORK_DIR:-$(pwd)}"
SESSION_DIR="${AGENT_SESSION_DIR:-${WORK_DIR}/.agent-sessions}"
TIMEOUT="${AGENT_TIMEOUT:-300}"
OUTPUT_FORMAT="${AGENT_OUTPUT_FORMAT:-text}"
LOG_LEVEL="${AGENT_LOG_LEVEL:-info}"

# ── 함수: 로깅 ──
log() {
  local level="$1"; shift
  local ts; ts="$(date '+%Y-%m-%d %H:%M:%S')"
  case "$level" in
    error) echo -e "${RED}[${ts}] ERROR: $*${NC}" >&2 ;;
    warn)  echo -e "${YELLOW}[${ts}] WARN:  $*${NC}" >&2 ;;
    info)  [[ "$LOG_LEVEL" != "quiet" ]] && echo -e "${BLUE}[${ts}] INFO:  $*${NC}" >&2 || true ;;
    debug) [[ "$LOG_LEVEL" == "debug" ]] && echo -e "${CYAN}[${ts}] DEBUG: $*${NC}" >&2 || true ;;
  esac
}

# ── 함수: 사용법 ──
usage() {
  cat <<'EOF'
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  AI Codex Orchestrator - run-agent.sh
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

사용법:
  run-agent.sh <tool> [options] -- "프롬프트"
  echo "프롬프트" | run-agent.sh <tool> [options]
  run-agent.sh <tool> -f <prompt_file> [options]

도구:
  gemini     Google Gemini CLI
  codex      OpenAI Codex CLI
  claude     Claude Code (Anthropic)
  opencode   OpenCode (SST)
  cursor     Cursor Agent CLI

옵션:
  -m, --model <model>       사용할 모델 지정
  -f, --file <path>         프롬프트 파일 경로
  -o, --output <path>       결과 저장 경로
  -t, --timeout <seconds>   타임아웃 (기본: 300초)
  --json                    JSON 형식 출력
  --auto-approve            자동 승인 모드
  --session-id <id>         세션 ID (이어하기용)
  --continue                이전 세션 이어하기
  --system-prompt <text>    시스템 프롬프트 추가
  --allowed-tools <tools>   허용 도구 (claude용)
  --tmux                    tmux 세션에서 실행
  --tmux-name <name>        tmux 세션 이름
  -q, --quiet               조용한 모드
  -h, --help                이 도움말 표시

환경변수:
  AGENT_WORK_DIR            작업 디렉토리 (기본: pwd)
  AGENT_SESSION_DIR         세션 저장 디렉토리
  AGENT_TIMEOUT             타임아웃 초 (기본: 300)
  AGENT_OUTPUT_FORMAT       출력 형식 (text|json)
  AGENT_LOG_LEVEL           로그 레벨 (quiet|info|debug)

예시:
  # Gemini로 코드 리뷰
  run-agent.sh gemini -- "src/main.py 파일의 보안 취약점을 검토해줘"

  # Claude로 파이프 입력
  cat error.log | run-agent.sh claude -- "이 에러 로그를 분석해줘"

  # Codex로 JSON 출력
  run-agent.sh codex --json -o result.json -- "프로젝트 구조를 요약해줘"

  # tmux에서 OpenCode 실행
  run-agent.sh opencode --tmux --tmux-name "review" -- "코드 리뷰해줘"
EOF
  exit 0
}

# ── 함수: 타임아웃 래퍼 (macOS 기본 timeout 없을 때 대응) ──
safe_timeout() {
  local secs="$1"; shift
  if command -v timeout &>/dev/null; then
    timeout "$secs" "$@"
  elif command -v gtimeout &>/dev/null; then
    gtimeout "$secs" "$@"
  else
    # fallback: background + sleep + kill
    "$@" &
    local pid=$!
    (
      sleep "$secs"
      kill "$pid" 2>/dev/null
    ) &
    local timer_pid=$!
    if wait "$pid" 2>/dev/null; then
      kill "$timer_pid" 2>/dev/null
      wait "$timer_pid" 2>/dev/null || true
      return 0
    else
      local ret=$?
      kill "$timer_pid" 2>/dev/null
      wait "$timer_pid" 2>/dev/null || true
      return $ret
    fi
  fi
}

# ── 함수: 도구 존재 확인 ──
check_tool() {
  local tool="$1"
  local cmd
  case "$tool" in
    gemini)   cmd="gemini" ;;
    codex)    cmd="codex" ;;
    claude)   cmd="claude" ;;
    opencode) cmd="opencode" ;;
    cursor)   cmd="agent" ;;
    *) log error "알 수 없는 도구: $tool"; exit 1 ;;
  esac

  if ! command -v "$cmd" &>/dev/null; then
    log error "'$cmd' 명령어를 찾을 수 없습니다."
    log error "설치 방법은 references/setup-guide.md 를 참고하세요."
    exit 1
  fi
  echo "$cmd"
}

# ── 함수: 세션 디렉토리 초기화 ──
init_session() {
  local tool="$1"
  local session_id="${2:-$(date +%Y%m%d_%H%M%S)_${tool}_$$}"
  local session_path="${SESSION_DIR}/${session_id}"
  mkdir -p "$session_path"
  echo "$session_id" > "${session_path}/session.id"
  echo "$tool" > "${session_path}/tool.name"
  echo "$session_path"
}

# ── 함수: Gemini CLI 실행 ──
run_gemini() {
  local prompt="$1"; shift
  local cmd_args=()

  cmd_args+=("gemini" "-p" "$prompt")
  [[ -n "${OPT_MODEL:-}" ]] && cmd_args+=("-m" "$OPT_MODEL")
  [[ "${OPT_JSON:-false}" == "true" ]] && cmd_args+=("--output-format" "json")
  [[ "${OPT_AUTO_APPROVE:-false}" == "true" ]] && cmd_args+=("--yolo")

  log info "Gemini CLI 실행: ${cmd_args[*]}"
  if [[ -n "${STDIN_DATA:-}" ]]; then
    echo "$STDIN_DATA" | safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
  else
    safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
  fi
}

# ── 함수: Codex CLI 실행 ──
run_codex() {
  local prompt="$1"; shift
  local cmd_args=()

  cmd_args+=("codex" "exec" "$prompt")
  [[ "${OPT_JSON:-false}" == "true" ]] && cmd_args+=("--json")
  [[ "${OPT_AUTO_APPROVE:-false}" == "true" ]] && cmd_args+=("--full-auto")
  [[ -n "${OPT_OUTPUT:-}" ]] && cmd_args+=("-o" "$OPT_OUTPUT")

  log info "Codex CLI 실행: ${cmd_args[*]}"
  safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
}

# ── 함수: Claude Code 실행 ──
run_claude() {
  local prompt="$1"; shift
  local cmd_args=()

  cmd_args+=("claude" "-p" "$prompt")
  [[ -n "${OPT_MODEL:-}" ]] && cmd_args+=("--model" "$OPT_MODEL")
  [[ "${OPT_JSON:-false}" == "true" ]] && cmd_args+=("--output-format" "json")
  [[ -n "${OPT_ALLOWED_TOOLS:-}" ]] && cmd_args+=("--allowedTools" "$OPT_ALLOWED_TOOLS")
  [[ -n "${OPT_SYSTEM_PROMPT:-}" ]] && cmd_args+=("--append-system-prompt" "$OPT_SYSTEM_PROMPT")
  [[ "${OPT_CONTINUE:-false}" == "true" ]] && cmd_args+=("--continue")
  [[ -n "${OPT_SESSION_ID:-}" ]] && cmd_args+=("--resume" "$OPT_SESSION_ID")

  log info "Claude Code 실행: ${cmd_args[*]}"
  if [[ -n "${STDIN_DATA:-}" ]]; then
    echo "$STDIN_DATA" | safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
  else
    safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
  fi
}

# ── 함수: OpenCode 실행 ──
run_opencode() {
  local prompt="$1"; shift
  local cmd_args=()

  cmd_args+=("opencode" "run" "$prompt")
  [[ -n "${OPT_MODEL:-}" ]] && cmd_args+=("-m" "$OPT_MODEL")
  [[ "${OPT_JSON:-false}" == "true" ]] && cmd_args+=("--format" "json")
  [[ "${OPT_CONTINUE:-false}" == "true" ]] && cmd_args+=("-c")
  [[ -n "${OPT_SESSION_ID:-}" ]] && cmd_args+=("-s" "$OPT_SESSION_ID")

  log info "OpenCode 실행: ${cmd_args[*]}"
  safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
}

# ── 함수: Cursor CLI 실행 ──
run_cursor() {
  local prompt="$1"; shift
  local cmd_args=()

  cmd_args+=("agent" "-p" "$prompt")
  [[ "${OPT_AUTO_APPROVE:-false}" == "true" ]] && cmd_args+=("--force")
  [[ "${OPT_JSON:-false}" == "true" ]] && cmd_args+=("--output-format" "json")

  log info "Cursor CLI 실행: ${cmd_args[*]}"
  safe_timeout "$TIMEOUT" "${cmd_args[@]}" 2>"${SESSION_PATH}/stderr.log"
}

# ── 함수: tmux 세션에서 실행 ──
run_in_tmux() {
  local tmux_name="${OPT_TMUX_NAME:-agent-${TOOL}-$(date +%s)}"
  local result_file="${SESSION_PATH}/tmux-result.txt"
  local status_file="${SESSION_PATH}/tmux-status"

  log info "tmux 세션 '${tmux_name}' 에서 실행..."

  # 실행 스크립트 생성
  cat > "${SESSION_PATH}/tmux-run.sh" <<TMUX_SCRIPT
#!/usr/bin/env bash
cd "${WORK_DIR}"
${FULL_CMD} > "${result_file}" 2>"${SESSION_PATH}/stderr.log"
echo \$? > "${status_file}"
TMUX_SCRIPT
  chmod +x "${SESSION_PATH}/tmux-run.sh"

  # tmux 세션 생성 및 실행
  tmux new-session -d -s "$tmux_name" "bash ${SESSION_PATH}/tmux-run.sh"
  echo "$tmux_name" > "${SESSION_PATH}/tmux-session.name"

  log info "tmux 세션 시작됨. 모니터링: tmux attach -t ${tmux_name}"
  log info "결과 대기 중... (타임아웃: ${TIMEOUT}초)"

  # 결과 대기
  local elapsed=0
  while [[ ! -f "$status_file" ]] && (( elapsed < TIMEOUT )); do
    sleep 2
    elapsed=$((elapsed + 2))
  done

  if [[ -f "$status_file" ]]; then
    local exit_code; exit_code=$(cat "$status_file")
    if [[ "$exit_code" == "0" ]] && [[ -f "$result_file" ]]; then
      cat "$result_file"
      return 0
    else
      log error "tmux 실행 실패 (exit: ${exit_code})"
      [[ -f "${SESSION_PATH}/stderr.log" ]] && cat "${SESSION_PATH}/stderr.log" >&2
      return "$exit_code"
    fi
  else
    log error "tmux 실행 타임아웃 (${TIMEOUT}초)"
    log warn "세션이 아직 실행 중일 수 있습니다: tmux attach -t ${tmux_name}"
    return 124
  fi
}

# ── 함수: 결과 후처리 ──
postprocess_result() {
  local result="$1"
  local tool="$2"

  # JSON 출력에서 응답 텍스트만 추출
  if [[ "${OPT_JSON:-false}" == "true" ]] && [[ "${OPT_EXTRACT_TEXT:-false}" == "true" ]]; then
    case "$tool" in
      gemini)   echo "$result" | jq -r '.response // .' 2>/dev/null || echo "$result" ;;
      codex)    echo "$result" | jq -rs 'map(select(.type == "message")) | last | .content // .' 2>/dev/null || echo "$result" ;;
      claude)   echo "$result" | jq -r '.result // .' 2>/dev/null || echo "$result" ;;
      opencode) echo "$result" ;;
      cursor)   echo "$result" | jq -r '.result // .' 2>/dev/null || echo "$result" ;;
    esac
  else
    echo "$result"
  fi
}

# ── 메인 ──
main() {
  [[ $# -eq 0 ]] && usage

  # 도구 이름 파싱
  TOOL="$1"; shift
  [[ "$TOOL" == "-h" || "$TOOL" == "--help" ]] && usage

  # 옵션 파싱
  OPT_MODEL="" OPT_FILE="" OPT_OUTPUT="" OPT_JSON="false"
  OPT_AUTO_APPROVE="false" OPT_SESSION_ID="" OPT_CONTINUE="false"
  OPT_SYSTEM_PROMPT="" OPT_ALLOWED_TOOLS="" OPT_TMUX="false"
  OPT_TMUX_NAME="" OPT_EXTRACT_TEXT="false"
  PROMPT_ARGS=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -m|--model)         OPT_MODEL="$2"; shift 2 ;;
      -f|--file)          OPT_FILE="$2"; shift 2 ;;
      -o|--output)        OPT_OUTPUT="$2"; shift 2 ;;
      -t|--timeout)       TIMEOUT="$2"; shift 2 ;;
      --json)             OPT_JSON="true"; shift ;;
      --auto-approve)     OPT_AUTO_APPROVE="true"; shift ;;
      --session-id)       OPT_SESSION_ID="$2"; shift 2 ;;
      --continue)         OPT_CONTINUE="true"; shift ;;
      --system-prompt)    OPT_SYSTEM_PROMPT="$2"; shift 2 ;;
      --allowed-tools)    OPT_ALLOWED_TOOLS="$2"; shift 2 ;;
      --tmux)             OPT_TMUX="true"; shift ;;
      --tmux-name)        OPT_TMUX_NAME="$2"; shift 2 ;;
      --extract-text)     OPT_EXTRACT_TEXT="true"; shift ;;
      -q|--quiet)         LOG_LEVEL="quiet"; shift ;;
      -h|--help)          usage ;;
      --)                 shift; PROMPT_ARGS+=("$@"); break ;;
      *)                  PROMPT_ARGS+=("$1"); shift ;;
    esac
  done

  # 프롬프트 결정
  local PROMPT=""
  if [[ -n "${OPT_FILE:-}" ]]; then
    [[ ! -f "$OPT_FILE" ]] && { log error "프롬프트 파일을 찾을 수 없습니다: $OPT_FILE"; exit 1; }
    PROMPT="$(cat "$OPT_FILE")"
  elif [[ ${#PROMPT_ARGS[@]} -gt 0 ]]; then
    PROMPT="${PROMPT_ARGS[*]}"
  fi

  # stdin 확인
  STDIN_DATA=""
  if [[ ! -t 0 ]]; then
    STDIN_DATA="$(cat)"
    if [[ -z "$PROMPT" ]]; then
      PROMPT="$STDIN_DATA"
      STDIN_DATA=""
    fi
  fi

  [[ -z "$PROMPT" ]] && { log error "프롬프트가 지정되지 않았습니다."; usage; }

  # 도구 확인
  local CMD; CMD=$(check_tool "$TOOL")

  # 세션 초기화
  SESSION_PATH=$(init_session "$TOOL")
  echo "$PROMPT" > "${SESSION_PATH}/query.md"
  log info "세션: ${SESSION_PATH}"
  log info "도구: ${TOOL} (${CMD})"

  # 실행
  local RESULT="" EXIT_CODE=0

  if [[ "${OPT_TMUX}" == "true" ]]; then
    # tmux 실행을 위한 전체 명령어 구성
    case "$TOOL" in
      gemini)   FULL_CMD="run_gemini $(printf '%q' "$PROMPT")" ;;
      codex)    FULL_CMD="run_codex $(printf '%q' "$PROMPT")" ;;
      claude)   FULL_CMD="run_claude $(printf '%q' "$PROMPT")" ;;
      opencode) FULL_CMD="run_opencode $(printf '%q' "$PROMPT")" ;;
      cursor)   FULL_CMD="run_cursor $(printf '%q' "$PROMPT")" ;;
    esac
    # tmux에서는 직접 명령어를 구성
    local tmux_cmd
    case "$TOOL" in
      gemini)
        tmux_cmd="gemini -p $(printf '%q' "$PROMPT")"
        [[ -n "${OPT_MODEL:-}" ]] && tmux_cmd+=" -m ${OPT_MODEL}"
        [[ "${OPT_JSON}" == "true" ]] && tmux_cmd+=" --output-format json"
        [[ "${OPT_AUTO_APPROVE}" == "true" ]] && tmux_cmd+=" --yolo"
        ;;
      codex)
        tmux_cmd="codex exec $(printf '%q' "$PROMPT")"
        [[ "${OPT_JSON}" == "true" ]] && tmux_cmd+=" --json"
        [[ "${OPT_AUTO_APPROVE}" == "true" ]] && tmux_cmd+=" --full-auto"
        ;;
      claude)
        tmux_cmd="claude -p $(printf '%q' "$PROMPT")"
        [[ -n "${OPT_MODEL:-}" ]] && tmux_cmd+=" --model ${OPT_MODEL}"
        [[ "${OPT_JSON}" == "true" ]] && tmux_cmd+=" --output-format json"
        [[ -n "${OPT_ALLOWED_TOOLS:-}" ]] && tmux_cmd+=" --allowedTools ${OPT_ALLOWED_TOOLS}"
        ;;
      opencode)
        tmux_cmd="opencode run $(printf '%q' "$PROMPT")"
        [[ -n "${OPT_MODEL:-}" ]] && tmux_cmd+=" -m ${OPT_MODEL}"
        [[ "${OPT_JSON}" == "true" ]] && tmux_cmd+=" --format json"
        ;;
      cursor)
        tmux_cmd="agent -p $(printf '%q' "$PROMPT")"
        [[ "${OPT_AUTO_APPROVE}" == "true" ]] && tmux_cmd+=" --force"
        [[ "${OPT_JSON}" == "true" ]] && tmux_cmd+=" --output-format json"
        ;;
    esac
    FULL_CMD="$tmux_cmd"
    RESULT=$(run_in_tmux) || EXIT_CODE=$?
  else
    case "$TOOL" in
      gemini)   RESULT=$(run_gemini "$PROMPT") || EXIT_CODE=$? ;;
      codex)    RESULT=$(run_codex "$PROMPT") || EXIT_CODE=$? ;;
      claude)   RESULT=$(run_claude "$PROMPT") || EXIT_CODE=$? ;;
      opencode) RESULT=$(run_opencode "$PROMPT") || EXIT_CODE=$? ;;
      cursor)   RESULT=$(run_cursor "$PROMPT") || EXIT_CODE=$? ;;
    esac
  fi

  # 결과 저장
  echo "$RESULT" > "${SESSION_PATH}/response.raw"
  echo "$EXIT_CODE" > "${SESSION_PATH}/exit_code"

  # 후처리
  local FINAL_RESULT
  FINAL_RESULT=$(postprocess_result "$RESULT" "$TOOL")
  echo "$FINAL_RESULT" > "${SESSION_PATH}/response.md"

  # 출력
  if [[ -n "${OPT_OUTPUT:-}" ]]; then
    echo "$FINAL_RESULT" > "$OPT_OUTPUT"
    log info "결과 저장됨: ${OPT_OUTPUT}"
  fi

  echo "$FINAL_RESULT"

  # 히스토리 기록
  {
    echo "---"
    echo "timestamp: $(date -Iseconds)"
    echo "tool: $TOOL"
    echo "model: ${OPT_MODEL:-default}"
    echo "exit_code: $EXIT_CODE"
    echo "session: $(basename "$SESSION_PATH")"
    echo "---"
    echo ""
    echo "## Query"
    echo "$PROMPT"
    echo ""
    echo "## Response"
    echo "$FINAL_RESULT"
    echo ""
  } >> "${SESSION_DIR}/history.md"

  log info "완료 (exit: ${EXIT_CODE})"
  return $EXIT_CODE
}

main "$@"
