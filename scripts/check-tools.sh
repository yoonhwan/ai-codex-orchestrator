#!/usr/bin/env bash
# ============================================================================
# check-tools.sh - AI 코딩 도구 설치 상태 확인 및 설치 가이드
# ============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

echo -e "${BOLD}${CYAN}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  AI Codex Orchestrator - 도구 상태 확인"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${NC}"

check() {
  local name="$1" cmd="$2" install="$3" auth_check="${4:-}"
  printf "  %-12s " "$name"

  if command -v "$cmd" &>/dev/null; then
    local ver
    ver=$("$cmd" --version 2>/dev/null | head -1 || echo "installed")
    echo -e "${GREEN}✓ 설치됨${NC} ($ver)"

    # 인증 상태 확인
    if [[ -n "$auth_check" ]]; then
      if eval "$auth_check" &>/dev/null; then
        echo -e "             ${GREEN}  ✓ 인증됨${NC}"
      else
        echo -e "             ${YELLOW}  ⚠ 인증 필요${NC}"
      fi
    fi
    return 0
  else
    echo -e "${RED}✗ 미설치${NC}"
    echo -e "             ${BLUE}설치: ${install}${NC}"
    return 1
  fi
}

echo -e "${BOLD}필수 도구:${NC}"
echo ""

INSTALLED=0 TOTAL=0

# jq (필수 의존성)
TOTAL=$((TOTAL + 1))
check "jq" "jq" "sudo apt install jq / brew install jq" && INSTALLED=$((INSTALLED + 1))

# tmux (선택)
TOTAL=$((TOTAL + 1))
check "tmux" "tmux" "sudo apt install tmux / brew install tmux" && INSTALLED=$((INSTALLED + 1))

echo ""
echo -e "${BOLD}AI 코딩 도구:${NC}"
echo ""

# Gemini CLI
TOTAL=$((TOTAL + 1))
check "Gemini CLI" "gemini" \
  "npm install -g @anthropic-ai/gemini-cli" \
  "test -f ~/.gemini/settings.json" && INSTALLED=$((INSTALLED + 1))

# Codex CLI
TOTAL=$((TOTAL + 1))
check "Codex CLI" "codex" \
  "npm install -g @openai/codex" \
  "test -f ~/.codex/auth.json" && INSTALLED=$((INSTALLED + 1))

# Claude Code
TOTAL=$((TOTAL + 1))
check "Claude Code" "claude" \
  "npm install -g @anthropic-ai/claude-code" \
  "claude -p 'test' --output-format json 2>/dev/null | jq -e '.session_id' >/dev/null" && INSTALLED=$((INSTALLED + 1))

# OpenCode
TOTAL=$((TOTAL + 1))
check "OpenCode" "opencode" \
  "curl -fsSL https://opencode.ai/install | bash" \
  "opencode auth list 2>/dev/null | grep -q 'logged'" && INSTALLED=$((INSTALLED + 1))

# Cursor CLI
TOTAL=$((TOTAL + 1))
check "Cursor CLI" "agent" \
  "curl https://cursor.com/install -fsS | bash" \
  "test -n \"\${CURSOR_API_KEY:-}\"" && INSTALLED=$((INSTALLED + 1))

echo ""
echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "  결과: ${GREEN}${INSTALLED}${NC}/${TOTAL} 도구 설치됨"
echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

if [[ $INSTALLED -lt $TOTAL ]]; then
  echo ""
  echo -e "${YELLOW}⚠ 일부 도구가 설치되지 않았습니다.${NC}"
  echo -e "  설치된 도구만으로도 사용 가능합니다."
  echo -e "  상세 설치 가이드: references/setup-guide.md"
fi
