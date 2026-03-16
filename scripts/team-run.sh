#!/opt/homebrew/bin/bash
# ============================================================================
# team-run.sh - 역할 기반 멀티 에이전트 팀 실행기
# ============================================================================
# 사용법: team-run.sh <config.yaml|config.json> [options]
#
# 각 에이전트에 역할/도구/모델을 지정하고 팀으로 실행합니다.
# 파일 기반 통신 프로토콜로 에이전트 간 결과를 전달합니다.
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_AGENT="${SCRIPT_DIR}/run-agent.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

WORK_DIR="${AGENT_WORK_DIR:-$(pwd)}"
TEAM_DIR=""

log() {
  local level="$1"; shift
  local ts; ts="$(date '+%H:%M:%S')"
  case "$level" in
    error) echo -e "${RED}[${ts}] ✗ $*${NC}" >&2 ;;
    ok)    echo -e "${GREEN}[${ts}] ✓ $*${NC}" >&2 ;;
    info)  echo -e "${BLUE}[${ts}] → $*${NC}" >&2 ;;
    head)  echo -e "${BOLD}${CYAN}$*${NC}" >&2 ;;
  esac
}

usage() {
  cat <<'EOF'
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  AI Codex Orchestrator - team-run.sh
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

사용법:
  team-run.sh <team-config.md>

팀 설정 파일 형식 (Markdown):

  # Team: 프로젝트 리뷰
  
  ## agent: planner
  - tool: claude
  - model: claude-sonnet-4-20250514
  - prompt: 프로젝트 구조를 분석하고 개선 계획을 세워줘
  
  ## agent: implementer
  - tool: codex
  - model: o3
  - depends: planner
  - prompt: planner의 계획을 바탕으로 구현해줘
  
  ## agent: reviewer
  - tool: gemini
  - model: gemini-2.5-pro
  - depends: implementer
  - prompt: 구현된 코드를 리뷰해줘

옵션:
  --dry-run                 실행하지 않고 계획만 출력
  --parallel-independent    의존성 없는 에이전트 병렬 실행
  -o, --output <path>       최종 결과 저장 경로
  -h, --help                도움말
EOF
  exit 0
}

# ── 함수: Markdown 팀 설정 파싱 ──
parse_team_config() {
  local config_file="$1"
  local agent_count=0
  local current_agent=""

  # 배열 초기화
  declare -gA AGENT_TOOL AGENT_MODEL AGENT_PROMPT AGENT_DEPENDS AGENT_OPTIONS
  declare -ga AGENT_ORDER=()

  while IFS= read -r line; do
    # 팀 이름
    if [[ "$line" =~ ^#\ Team:\ (.+) ]]; then
      TEAM_NAME="${BASH_REMATCH[1]}"
      continue
    fi

    # 에이전트 정의
    if [[ "$line" =~ ^##\ agent:\ (.+) ]]; then
      current_agent="${BASH_REMATCH[1]}"
      AGENT_ORDER+=("$current_agent")
      AGENT_TOOL[$current_agent]=""
      AGENT_MODEL[$current_agent]=""
      AGENT_PROMPT[$current_agent]=""
      AGENT_DEPENDS[$current_agent]=""
      AGENT_OPTIONS[$current_agent]=""
      agent_count=$((agent_count + 1))
      continue
    fi

    # 에이전트 속성
    if [[ -n "$current_agent" ]]; then
      if [[ "$line" =~ ^-\ tool:\ (.+) ]]; then
        AGENT_TOOL[$current_agent]="${BASH_REMATCH[1]}"
      elif [[ "$line" =~ ^-\ model:\ (.+) ]]; then
        AGENT_MODEL[$current_agent]="${BASH_REMATCH[1]}"
      elif [[ "$line" =~ ^-\ prompt:\ (.+) ]]; then
        AGENT_PROMPT[$current_agent]="${BASH_REMATCH[1]}"
      elif [[ "$line" =~ ^-\ depends:\ (.+) ]]; then
        AGENT_DEPENDS[$current_agent]="${BASH_REMATCH[1]}"
      elif [[ "$line" =~ ^-\ options:\ (.+) ]]; then
        AGENT_OPTIONS[$current_agent]="${BASH_REMATCH[1]}"
      fi
    fi
  done < "$config_file"

  log info "팀 '${TEAM_NAME:-unnamed}': ${agent_count}개 에이전트 파싱됨"
}

# ── 함수: 의존성 순서 결정 ──
resolve_order() {
  local -a resolved=()
  local -A visited=()
  local -A in_progress=()

  visit() {
    local agent="$1"
    [[ -n "${visited[$agent]:-}" ]] && return 0
    [[ -n "${in_progress[$agent]:-}" ]] && {
      log error "순환 의존성 감지: $agent"
      exit 1
    }

    in_progress[$agent]=1
    local deps="${AGENT_DEPENDS[$agent]:-}"
    if [[ -n "$deps" ]]; then
      IFS=',' read -ra dep_list <<< "$deps"
      for dep in "${dep_list[@]}"; do
        dep="$(echo "$dep" | xargs)"
        visit "$dep"
      done
    fi
    unset "in_progress[$agent]"
    visited[$agent]=1
    resolved+=("$agent")
  }

  for agent in "${AGENT_ORDER[@]}"; do
    visit "$agent"
  done

  AGENT_ORDER=("${resolved[@]}")
}

# ── 함수: 에이전트 실행 ──
run_agent_task() {
  local agent="$1"
  local tool="${AGENT_TOOL[$agent]}"
  local model="${AGENT_MODEL[$agent]:-}"
  local prompt="${AGENT_PROMPT[$agent]}"
  local depends="${AGENT_DEPENDS[$agent]:-}"
  local options="${AGENT_OPTIONS[$agent]:-}"

  local agent_dir="${TEAM_DIR}/agents/${agent}"
  mkdir -p "$agent_dir"

  # 의존성 결과를 프롬프트에 주입
  local full_prompt="$prompt"
  if [[ -n "$depends" ]]; then
    IFS=',' read -ra dep_list <<< "$depends"
    local context=""
    for dep in "${dep_list[@]}"; do
      dep="$(echo "$dep" | xargs)"
      local dep_result="${TEAM_DIR}/agents/${dep}/response.md"
      if [[ -f "$dep_result" ]]; then
        context+="
---
### ${dep}의 결과:
$(cat "$dep_result")
"
      fi
    done
    full_prompt="${prompt}

아래는 이전 단계 에이전트들의 결과입니다. 이를 참고하여 작업해주세요:
${context}"
  fi

  echo "$full_prompt" > "${agent_dir}/query.md"

  log info "[${agent}] 실행: tool=${tool} model=${model:-default}"

  # run-agent.sh 호출
  local cmd_args=("$tool")
  [[ -n "$model" ]] && cmd_args+=("-m" "$model")

  # options 파싱 (--auto-approve, --json 등)
  if [[ -n "$options" ]]; then
    IFS=' ' read -ra opt_arr <<< "$options"
    cmd_args+=("${opt_arr[@]}")
  fi

  cmd_args+=("--" "$full_prompt")

  AGENT_SESSION_DIR="${agent_dir}/sessions" \
  AGENT_TIMEOUT="${AGENT_TIMEOUT:-300}" \
  "$RUN_AGENT" "${cmd_args[@]}" > "${agent_dir}/response.md" 2>"${agent_dir}/stderr.log" || {
    log error "[${agent}] 실행 실패"
    echo "FAILED" > "${agent_dir}/status"
    return 1
  }

  echo "OK" > "${agent_dir}/status"
  local size; size=$(wc -c < "${agent_dir}/response.md")
  log ok "[${agent}] 완료 (${size} bytes)"
}

# ── 메인 ──
main() {
  [[ $# -eq 0 ]] && usage

  local CONFIG_FILE="" DRY_RUN="false" OPT_OUTPUT="" PARALLEL_INDEP="false"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run)                DRY_RUN="true"; shift ;;
      --parallel-independent)   PARALLEL_INDEP="true"; shift ;;
      -o|--output)              OPT_OUTPUT="$2"; shift 2 ;;
      -h|--help)                usage ;;
      *)                        CONFIG_FILE="$1"; shift ;;
    esac
  done

  [[ -z "$CONFIG_FILE" ]] && { log error "팀 설정 파일이 필요합니다."; usage; }
  [[ ! -f "$CONFIG_FILE" ]] && { log error "파일 없음: $CONFIG_FILE"; exit 1; }

  # 팀 세션 디렉토리
  TEAM_DIR="${WORK_DIR}/.agent-sessions/team-$(date +%Y%m%d_%H%M%S)"
  mkdir -p "${TEAM_DIR}/agents"
  cp "$CONFIG_FILE" "${TEAM_DIR}/config.md"

  # 설정 파싱
  parse_team_config "$CONFIG_FILE"
  resolve_order

  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log head "  팀 실행: ${TEAM_NAME:-unnamed}"
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log info "실행 순서: ${AGENT_ORDER[*]}"

  if [[ "$DRY_RUN" == "true" ]]; then
    echo ""
    echo "=== 실행 계획 (dry-run) ==="
    for agent in "${AGENT_ORDER[@]}"; do
      echo "  ${agent}:"
      echo "    tool:    ${AGENT_TOOL[$agent]}"
      echo "    model:   ${AGENT_MODEL[$agent]:-default}"
      echo "    depends: ${AGENT_DEPENDS[$agent]:-none}"
      echo "    prompt:  ${AGENT_PROMPT[$agent]:0:80}..."
    done
    exit 0
  fi

  # 순차 실행 (의존성 순서대로)
  local failed=0
  for agent in "${AGENT_ORDER[@]}"; do
    run_agent_task "$agent" || {
      failed=$((failed + 1))
      log error "[${agent}] 실패 - 의존 에이전트도 영향받을 수 있습니다."
    }
  done

  # 최종 결과 수집
  log head ""
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  log head "  팀 실행 결과"
  log head "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

  local FINAL="${TEAM_DIR}/team-result.md"
  {
    echo "# 팀 실행 결과: ${TEAM_NAME:-unnamed}"
    echo ""
    echo "**실행 시각**: $(date -Iseconds)"
    echo "**에이전트 수**: ${#AGENT_ORDER[@]}"
    echo "**실패**: ${failed}"
    echo ""

    for agent in "${AGENT_ORDER[@]}"; do
      local status_file="${TEAM_DIR}/agents/${agent}/status"
      local status="unknown"
      [[ -f "$status_file" ]] && status=$(cat "$status_file")

      echo "---"
      echo ""
      echo "## ${agent} (${AGENT_TOOL[$agent]}) - ${status}"
      echo ""
      local result_file="${TEAM_DIR}/agents/${agent}/response.md"
      if [[ -f "$result_file" ]] && [[ -s "$result_file" ]]; then
        cat "$result_file"
      else
        echo "*결과 없음*"
      fi
      echo ""
    done
  } > "$FINAL"

  # 마지막 에이전트의 결과를 stdout으로
  local last_agent="${AGENT_ORDER[-1]}"
  local last_result="${TEAM_DIR}/agents/${last_agent}/response.md"
  if [[ -f "$last_result" ]] && [[ -s "$last_result" ]]; then
    cat "$last_result"
  else
    cat "$FINAL"
  fi

  [[ -n "$OPT_OUTPUT" ]] && cp "$FINAL" "$OPT_OUTPUT"

  log ok "팀 실행 완료: ${TEAM_DIR}"
  [[ $failed -gt 0 ]] && exit 1 || exit 0
}

main "$@"
