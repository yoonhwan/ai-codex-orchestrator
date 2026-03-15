#!/usr/bin/env bash
# ============================================================================
# AI Codex Orchestrator (ACO) - Installer v1.0
# Usage: bash install.sh [--dry-run] [--update]
# ============================================================================
set -euo pipefail

# --- Colors ---
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

# --- Config ---
ACO_HOME="${ACO_HOME:-$HOME/.aco}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=false
UPDATE=false

# --- Parse flags ---
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    --update)  UPDATE=true ;;
    --help|-h)
      echo "Usage: bash install.sh [--dry-run] [--update]"
      echo ""
      echo "Options:"
      echo "  --dry-run   Show what would be done without making changes"
      echo "  --update    Update existing installation (preserves runtime data)"
      echo "  --help      Show this help message"
      exit 0
      ;;
    *)
      echo -e "${RED}Unknown option: $arg${NC}"
      echo "Use --help for usage information."
      exit 1
      ;;
  esac
done

# --- Header ---
echo -e "${BOLD}${CYAN}"
echo "================================================================"
echo "  AI Codex Orchestrator (ACO) - Installer v1.0"
echo "================================================================"
echo -e "${NC}"

if $DRY_RUN; then
  echo -e "${YELLOW}[DRY-RUN] No changes will be made.${NC}"
  echo ""
fi

# --- Helper ---
run_cmd() {
  if $DRY_RUN; then
    echo -e "  ${BLUE}[dry-run]${NC} $*"
  else
    "$@"
  fi
}

log_step() {
  echo -e "${GREEN}>>>${NC} $1"
}

log_warn() {
  echo -e "${YELLOW}[!]${NC} $1"
}

log_error() {
  echo -e "${RED}[ERROR]${NC} $1"
}

# ============================================================================
# Step 1: Check required tools
# ============================================================================
log_step "Checking required tools..."

MISSING=()

if ! command -v python3 &>/dev/null; then
  MISSING+=("python3")
fi

if ! command -v jq &>/dev/null; then
  MISSING+=("jq")
fi

if ! command -v tmux &>/dev/null; then
  MISSING+=("tmux")
fi

if [[ ${#MISSING[@]} -gt 0 ]]; then
  log_error "Missing required tools: ${MISSING[*]}"
  echo ""
  echo "  Install them first:"
  echo "    macOS:  brew install ${MISSING[*]}"
  echo "    Linux:  sudo apt install ${MISSING[*]}"
  echo ""
  exit 1
fi

echo -e "  python3 ${GREEN}OK${NC}"
echo -e "  jq      ${GREEN}OK${NC}"
echo -e "  tmux    ${GREEN}OK${NC}"
echo ""

# ============================================================================
# Step 2: Check source directory
# ============================================================================
log_step "Checking source directory..."

REQUIRED_DIRS=("scripts" "specs" "shared" "templates")
for d in "${REQUIRED_DIRS[@]}"; do
  if [[ ! -d "$SCRIPT_DIR/$d" ]]; then
    log_error "Missing directory: $SCRIPT_DIR/$d"
    echo "  Make sure you're running install.sh from the ACO repository root."
    exit 1
  fi
done

echo -e "  Source: ${BLUE}$SCRIPT_DIR${NC}"
echo ""

# ============================================================================
# Step 3: Create ACO_HOME directory
# ============================================================================
log_step "Setting up ACO_HOME at $ACO_HOME..."

if [[ -d "$ACO_HOME" ]] && ! $UPDATE; then
  log_warn "$ACO_HOME already exists."
  echo -e "  Use ${BOLD}--update${NC} to update an existing installation."
  echo -e "  Or remove it first: rm -rf $ACO_HOME"
  echo ""
  read -r -p "  Continue anyway? (y/N) " confirm
  if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    echo "Aborted."
    exit 0
  fi
fi

run_cmd mkdir -p "$ACO_HOME"
run_cmd mkdir -p "$ACO_HOME/runs"

# ============================================================================
# Step 4: Copy core files
# ============================================================================
log_step "Copying core files..."

for d in scripts specs shared templates; do
  echo -e "  ${d}/"
  run_cmd cp -R "$SCRIPT_DIR/$d" "$ACO_HOME/"
done

# Copy examples if present
if [[ -d "$SCRIPT_DIR/examples" ]]; then
  echo -e "  examples/"
  run_cmd cp -R "$SCRIPT_DIR/examples" "$ACO_HOME/"
fi

# Copy references if present
if [[ -d "$SCRIPT_DIR/references" ]]; then
  echo -e "  references/"
  run_cmd cp -R "$SCRIPT_DIR/references" "$ACO_HOME/"
fi

echo ""

# ============================================================================
# Step 5: Make scripts executable
# ============================================================================
log_step "Setting script permissions..."

if ! $DRY_RUN; then
  find "$ACO_HOME/scripts" -name "*.sh" -exec chmod +x {} \;
  if [[ -f "$ACO_HOME/scripts/aco" ]]; then
    chmod +x "$ACO_HOME/scripts/aco"
  fi
fi

echo -e "  ${GREEN}Done${NC}"
echo ""

# ============================================================================
# Step 6: Install crew skills (if present)
# ============================================================================
if [[ -d "$SCRIPT_DIR/crew-skills" ]]; then
  log_step "Installing crew skills to ~/.claude/skills/..."

  SKILLS_DIR="$HOME/.claude/skills"
  run_cmd mkdir -p "$SKILLS_DIR"

  for skill_dir in "$SCRIPT_DIR/crew-skills"/*/; do
    skill_name=$(basename "$skill_dir")
    echo -e "  $skill_name/"
    run_cmd cp -R "$skill_dir" "$SKILLS_DIR/$skill_name"
  done
  echo ""
else
  log_warn "No crew-skills/ directory found. Skipping skill installation."
  echo ""
fi

# ============================================================================
# Step 7: Setup PATH and alias
# ============================================================================
log_step "Configuring shell environment..."

# Detect shell config file
SHELL_RC=""
if [[ -f "$HOME/.zshrc" ]]; then
  SHELL_RC="$HOME/.zshrc"
elif [[ -f "$HOME/.bashrc" ]]; then
  SHELL_RC="$HOME/.bashrc"
fi

ACO_PATH_LINE="export PATH=\"$ACO_HOME/scripts:\$PATH\""
ACO_HOME_LINE="export ACO_HOME=\"$ACO_HOME\""

if [[ -n "$SHELL_RC" ]]; then
  NEEDS_UPDATE=false

  if ! grep -q 'ACO_HOME' "$SHELL_RC" 2>/dev/null; then
    NEEDS_UPDATE=true
  fi

  if $NEEDS_UPDATE; then
    if $DRY_RUN; then
      echo -e "  ${BLUE}[dry-run]${NC} Would add to $SHELL_RC:"
      echo "    $ACO_HOME_LINE"
      echo "    $ACO_PATH_LINE"
    else
      {
        echo ""
        echo "# AI Codex Orchestrator (ACO)"
        echo "$ACO_HOME_LINE"
        echo "$ACO_PATH_LINE"
      } >> "$SHELL_RC"
      echo -e "  Added ACO_HOME and PATH to ${BLUE}$SHELL_RC${NC}"
    fi
  else
    echo -e "  ACO_HOME already in ${BLUE}$SHELL_RC${NC} (skipped)"
  fi
else
  log_warn "No .zshrc or .bashrc found. Add manually:"
  echo "    $ACO_HOME_LINE"
  echo "    $ACO_PATH_LINE"
fi

echo ""

# ============================================================================
# Step 8: Run tool check
# ============================================================================
log_step "Checking AI coding tools..."

if [[ -f "$ACO_HOME/scripts/check-tools.sh" ]] && ! $DRY_RUN; then
  bash "$ACO_HOME/scripts/check-tools.sh" 2>/dev/null || true
else
  echo -e "  ${BLUE}[dry-run]${NC} Would run check-tools.sh"
fi

echo ""

# ============================================================================
# Summary
# ============================================================================
echo -e "${BOLD}${CYAN}"
echo "================================================================"
echo "  Installation Complete!"
echo "================================================================"
echo -e "${NC}"

echo -e "  ${BOLD}ACO_HOME:${NC}    $ACO_HOME"
echo -e "  ${BOLD}Scripts:${NC}     $ACO_HOME/scripts/"
echo -e "  ${BOLD}Templates:${NC}   $ACO_HOME/templates/"
echo -e "  ${BOLD}Specs:${NC}       $ACO_HOME/specs/"
echo -e "  ${BOLD}Shared:${NC}      $ACO_HOME/shared/"
echo -e "  ${BOLD}Runs:${NC}        $ACO_HOME/runs/"

if [[ -d "$SCRIPT_DIR/crew-skills" ]]; then
  echo -e "  ${BOLD}Skills:${NC}      $HOME/.claude/skills/aco-*"
fi

echo ""
echo -e "${BOLD}Quick Start:${NC}"
echo "  1. Reload shell:  source $SHELL_RC"
echo "  2. Check tools:   check-tools.sh"
echo "  3. See examples:  ls $ACO_HOME/examples/"
echo ""

echo -e "${BOLD}${YELLOW}Security Note:${NC}"
echo "  ACO uses Claude Code with --dangerously-skip-permissions for"
echo "  autonomous crew execution. This allows agents to read/write files"
echo "  and run commands WITHOUT confirmation prompts."
echo ""
echo "  Recommendations:"
echo "  - Run in a sandboxed environment or dedicated workspace"
echo "  - Review bead-plan.json before execution"
echo "  - Monitor runs via the tmux dashboard"
echo ""
echo -e "${GREEN}Done.${NC} Happy orchestrating!"
