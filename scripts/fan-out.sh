#!/usr/bin/env bash
# ============================================================================
# fan-out.sh - 여러 AI 도구에 동시 실행 후 결과 수집 (팬아웃/팬인)
# ============================================================================
# 사용법: fan-out.sh [options] -- "프롬프트"
#   또는: fan-out.sh -f <prompt_file> [options]
#
# 여러 AI 코딩 도구에 동일 프롬프트를 동시에 보내고,
# 결과를 수집하여 메인 모델에서 통합 처리합니다.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_AGENT="${SCRIPT_DIR}/run-agent.sh"

# ── 색상 ──
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

# ── 기본 설정 ──
WORK_DIR="${AGENT_WORK_DIR:-$(pwd)}"
FANOUT_DIR="${WORK_DIR}/.agent-sessions/fanout-$(date +%Y%m%d_%H%M%S)"
TOOLS=()
TIMEOUT="${AGENT_TIMEOUT:-300}"
MERGE_MODEL="${MERGE_MODEL:-}"
MERGE_TOOL="${MERGE_TOOL:-claude}"
PARALLEL="true"

usage() {
  cat <<'EOF'
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  AI Codex Orchestrator - fan-out.sh
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

사용법:
  fan-out.sh --tools "gemini,claude,codex" -- "프롬프트"
  fan-out.sh --tools "gemini,claude" -f prompt.md --merge claude

옵션:
  --tools <list>            쉼표로 구분된 도구 목록 (필수)
  -f, --file <path>         프롬프트 파일 경로
  -t, --timeout <seconds>   타임아웃 (기본: 300초)
  --merge <tool>            결과 통합에 사용할 도구 (기본: claude)
  --merge-model <model>     통합 모델 지정
  --merge-prompt <text>     통합 시 추가 지시
  --sequential              순차 실행 (기본: 병렬)
  --no-merge                통합 없이 개별 결과만 출력
  -o, --output <path>       최종 결과 저장 경로
  -q, --quiet               조용한 모드
  -h, --help                도움말

예시:
  # Gemini와 Claude에 동시 코드 리뷰 요청
  fan-out.sh --tools "gemini,claude" -- "src/auth.py 보안 리뷰"

  # 3개 도구 결과를 Claude로 통합
  fan-out.sh --tools "gemini,codex,opencode" \
    --merge claude --merge-model "claude-sonnet-4-20250514" \
    -- "이 프로젝트의 아키텍처를 분석해줘"

  # 파일 기반 프롬프트 + 결과 저장
  fan-out.sh --tools "gemini,claude,cursor" \
    -f review-prompt.md -o final-review.md
EOF
  exit 0
}

log() {
  local level="$1"; shift
  local ts; ts="$(date '+%H:%M:%S')"
  case "$level" in
    error) echo -e "${RED}[${ts}] ✗ $*${NC}" >&2 ;;
    ok)    echo -e "${GREEN}[${ts}] ✓ $*${NC}" >&2 ;;
    info)  echo -e "${BLUE}[${ts}] → $*${NC}" >&2 ;;
    warn)  echo -e "${YELLOW}[${ts}] ⚠ $*${NC}" >&2 ;;
    head)  echo -e "${BOLD}${CYAN}$*${NC}" >&2 ;;
  esac
}

# ── 메인 ──
main() {
  [[ $# -eq 0 ]] && usage

  # 옵션 파싱
  local OPT_FILE="" OPT_OUTPUT="" OPT_NO_MERGE="false"
  local OPT_MERGE_PROMPT="" OPT_QUIET="false"
  local PROMPT_ARGS=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --tools)          IFS=',' read -ra TOOLS <<< "$2"; shift 2 ;;
      -f|--file)        OPT_FILE="$2"; shift 2 ;;
      -t|--timeout)     TIMEOUT="$2"; shift 2 ;;
      --merge)          MERGE_TOOL="$2"; shift 2 ;;
      --merge-model)    MERGE_MODEL="$2"; shift 2 ;;
      --merge-prompt)   OPT_MERGE_PROMPT="$2"; shift 2 ;;
      --sequential)     PARALLEL="false"; shift ;;
      --no-merge)       OPT_NO_MERGE="true"; shift ;;
      -o|--output)      OPT_OUTPUT="$2"; shift 2 ;;
      -q|--quiet)       OPT_QUIET="true"; shift ;;
      -h|--help)        usage ;;
      --)               shift; PROMPT_ARGS+=("$@"); break ;;
      *)                PROMPT_ARGS+=("$1"); shift ;;
    esac
  done

  # 프롬프트 결정
  local PROMPT=""
  if [[ -n "$OPT_FILE" ]]; then
    [[ ! -f "$OPT_FILE" ]] && { log error "파일 없음: $OPT_FILE"; exit 1; }
    PROMPT="$(cat "$OPT_FILE")"
  elif [[ ${#PROMPT_ARGS[@]} -gt 0 ]]; then
    PROMPT="${PROMPT_ARGS[*]}"
  fi

  [[ -z "$PROMPT" ]] && { log error "프롬프트가 필요합니다."; usage; }
  [[ ${#TOOLS[@]} -eq 0 ]] && { log error "--tools 옵션이 필요합니다."; usage; }

  # 세션 디렉토리 생성
  mkdir -p "$FANOUT_DIR"
  echo "$PROMPT" > "${FANOUT_DIR}/query.md"

  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log head "  Fan-Out 실행: ${TOOLS[*]}"
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log info "프롬프트: ${PROMPT:0:80}..."
  log info "세션: ${FANOUT_DIR}"

  # ── 팬아웃: 각 도구 실행 ──
  local PIDS=()
  local RESULT_FILES=()

  for tool in "${TOOLS[@]}"; do
    local result_file="${FANOUT_DIR}/${tool}-result.md"
    local error_file="${FANOUT_DIR}/${tool}-error.log"
    RESULT_FILES+=("$result_file")

    if [[ "$PARALLEL" == "true" ]]; then
      log info "[${tool}] 병렬 실행 시작..."
      (
        local_exit=0
        AGENT_SESSION_DIR="${FANOUT_DIR}/sessions" \
        AGENT_TIMEOUT="$TIMEOUT" \
        AGENT_LOG_LEVEL="quiet" \
        "$RUN_AGENT" "$tool" -- "$PROMPT" > "$result_file" 2>"$error_file" || local_exit=$?
        echo "$local_exit" > "${FANOUT_DIR}/${tool}-exit"
      ) &
      PIDS+=($!)
    else
      log info "[${tool}] 순차 실행..."
      local seq_exit=0
      AGENT_SESSION_DIR="${FANOUT_DIR}/sessions" \
      AGENT_TIMEOUT="$TIMEOUT" \
      AGENT_LOG_LEVEL="quiet" \
      "$RUN_AGENT" "$tool" -- "$PROMPT" > "$result_file" 2>"$error_file" || seq_exit=$?
      echo "$seq_exit" > "${FANOUT_DIR}/${tool}-exit"
    fi
  done

  # 병렬 실행 대기
  if [[ "$PARALLEL" == "true" ]]; then
    log info "모든 도구 완료 대기 중..."
    for i in "${!PIDS[@]}"; do
      wait "${PIDS[$i]}" 2>/dev/null || true
      local tool="${TOOLS[$i]}"
      local exit_file="${FANOUT_DIR}/${tool}-exit"
      local exit_code="0"
      [[ -f "$exit_file" ]] && exit_code=$(cat "$exit_file")
      if [[ "$exit_code" == "0" ]]; then
        log ok "[${tool}] 완료"
      else
        log error "[${tool}] 실패 (exit: ${exit_code})"
      fi
    done
  fi

  # ── 결과 수집 ──
  log head ""
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log head "  결과 수집"
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

  # 통합 결과 파일 생성
  local COLLECTED="${FANOUT_DIR}/collected-results.md"
  {
    echo "# Fan-Out 결과 수집"
    echo ""
    echo "**프롬프트**: ${PROMPT:0:200}"
    echo "**실행 시각**: $(date -Iseconds)"
    echo "**도구**: ${TOOLS[*]}"
    echo ""

    for tool in "${TOOLS[@]}"; do
      local result_file="${FANOUT_DIR}/${tool}-result.md"
      local exit_file="${FANOUT_DIR}/${tool}-exit"
      local exit_code="unknown"
      [[ -f "$exit_file" ]] && exit_code=$(cat "$exit_file")

      echo "---"
      echo ""
      echo "## ${tool} (exit: ${exit_code})"
      echo ""
      if [[ -f "$result_file" ]] && [[ -s "$result_file" ]]; then
        cat "$result_file"
        local size; size=$(wc -c < "$result_file")
        log ok "[${tool}] 결과 수집됨 (${size} bytes)"
      else
        echo "*결과 없음 또는 실행 실패*"
        local error_file="${FANOUT_DIR}/${tool}-error.log"
        if [[ -f "$error_file" ]] && [[ -s "$error_file" ]]; then
          echo ""
          echo "**에러 로그:**"
          echo '```'
          tail -20 "$error_file"
          echo '```'
        fi
        log warn "[${tool}] 결과 없음"
      fi
      echo ""
    done
  } > "$COLLECTED"

  # ── 통합 없이 출력 ──
  if [[ "$OPT_NO_MERGE" == "true" ]]; then
    cat "$COLLECTED"
    [[ -n "$OPT_OUTPUT" ]] && cp "$COLLECTED" "$OPT_OUTPUT"
    log ok "개별 결과 출력 완료 (통합 없음)"
    exit 0
  fi

  # ── 팬인: 메인 모델로 통합 ──
  log head ""
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log head "  Fan-In: ${MERGE_TOOL}로 결과 통합"
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

  local MERGE_PROMPT_TEXT
  MERGE_PROMPT_TEXT="다음은 여러 AI 코딩 도구에 동일한 질문을 한 결과입니다.

각 도구의 응답을 분석하여:
1. 공통적으로 지적하는 핵심 사항을 정리
2. 각 도구만의 고유한 인사이트를 추출
3. 상충되는 의견이 있다면 비교 분석
4. 최종적으로 가장 실용적인 통합 결론을 제시

${OPT_MERGE_PROMPT:+추가 지시: ${OPT_MERGE_PROMPT}}

---

$(cat "$COLLECTED")"

  local MERGE_RESULT="${FANOUT_DIR}/merged-result.md"
  local merge_args=()
  [[ -n "$MERGE_MODEL" ]] && merge_args+=("-m" "$MERGE_MODEL")

  AGENT_SESSION_DIR="${FANOUT_DIR}/sessions" \
  AGENT_TIMEOUT="$TIMEOUT" \
  "$RUN_AGENT" "$MERGE_TOOL" ${merge_args[@]+"${merge_args[@]}"} -- "$MERGE_PROMPT_TEXT" > "$MERGE_RESULT" 2>"${FANOUT_DIR}/merge-error.log" || {
    log error "통합 실패. 수집된 개별 결과를 출력합니다."
    cat "$COLLECTED"
    [[ -n "$OPT_OUTPUT" ]] && cp "$COLLECTED" "$OPT_OUTPUT"
    exit 1
  }

  # 최종 출력
  cat "$MERGE_RESULT"
  [[ -n "$OPT_OUTPUT" ]] && cp "$MERGE_RESULT" "$OPT_OUTPUT"

  log ok "통합 완료: ${MERGE_RESULT}"
  log info "개별 결과: ${COLLECTED}"
}

main "$@"
