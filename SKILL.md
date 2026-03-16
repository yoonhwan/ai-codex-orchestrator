---
name: ai-codex-orchestrator
description: 여러 AI 코딩 도구(Gemini, Codex, Claude, OpenCode, Cursor)를 CLI 환경에서 비대화형으로 실행하고 통합 관리하는 오케스트레이터 스킬입니다. 여러 AI 도구에 동시 질의(Fan-out)하거나, 도구 간 역할 분담 파이프라인을 구성할 때 사용합니다.
---

# AI Codex Orchestrator

## Overview

이 스킬은 다양한 AI 코딩 도구(Gemini CLI, Codex CLI, Claude Code, OpenCode, Cursor)를 bash CLI 환경에서 비대화형(non-interactive)으로 실행하고, 그 결과를 파이프라인으로 연결하거나 통합할 수 있게 해주는 오케스트레이터입니다.

### When to Use This Skill (트리거 조건)

다음과 같은 상황에서 이 스킬을 호출하여 사용해야 합니다:
- **다중 AI 모델 비교 및 통합 (Fan-out)**: 하나의 문제에 대해 여러 AI 도구(Gemini, Codex, Claude 등)의 의견을 동시에 듣고 종합적인 결론을 도출해야 할 때
- **역할 기반 멀티 에이전트 파이프라인 구성**: 기획(Claude) -> 구현(Codex) -> 리뷰(Gemini) 등 각 도구의 장점을 살려 순차적인 개발/리뷰 파이프라인을 구축할 때
- **비대화형(Headless) 백그라운드 작업**: 터미널이나 CI/CD 환경에서 사용자의 개입 없이 AI 코딩 도구를 스크립트로 자동화하여 실행해야 할 때
- **로컬 토큰 활용 무한 실행**: 한 번의 브라우저 OAuth 인증으로 얻은 로컬 토큰을 활용하여, 각 서비스의 웹 UI 제한이나 정책에 구애받지 않고 CLI 환경에서 자유롭게 AI를 호출하고자 할 때

비전공자(예: 분당방 골프모임 형들)도 복잡한 설정 없이 각 서비스의 강력한 AI 모델을 활용할 수 있으며, 한 번의 OAuth 인증 후 로컬에서 스크립트로 무한 활용이 가능하게 하여 강력한 자동화 환경을 제공합니다.

## Core Capabilities

### 1. 단일 에이전트 실행 (`run-agent.sh`)

가장 기본적인 실행 방법입니다. 5가지 도구를 동일한 인터페이스로 실행하고 결과를 추출합니다.

```bash
# 기본 실행
/home/ubuntu/skills/ai-codex-orchestrator/scripts/run-agent.sh gemini -- "파이썬으로 구구단 코드 짜줘"

# 파일 입력 및 결과 저장
/home/ubuntu/skills/ai-codex-orchestrator/scripts/run-agent.sh claude -f prompt.md -o result.md

# 파이프라인 연동 (에러 로그 분석)
cat error.log | /home/ubuntu/skills/ai-codex-orchestrator/scripts/run-agent.sh codex -- "이 에러를 해결해줘"
```

지원 도구: `gemini`, `codex`, `claude`, `opencode`, `cursor`

### 2. 여러 도구 동시 질문 후 통합 (`fan-out.sh`)

하나의 질문을 여러 도구에 동시에 보내고, 그 결과를 모아 메인 모델에서 종합적인 결론을 내립니다. (집단 지성 모드)

```bash
# 3개 도구에 동시 리뷰 요청 후 Claude로 결과 통합
/home/ubuntu/skills/ai-codex-orchestrator/scripts/fan-out.sh \
  --tools "gemini,codex,claude" \
  --merge claude \
  -- "이 프로젝트의 아키텍처를 분석해줘"

# 통합 없이 개별 결과만 수집
/home/ubuntu/skills/ai-codex-orchestrator/scripts/fan-out.sh \
  --tools "gemini,cursor" \
  --no-merge \
  -- "React 성능 최적화 방법"
```

### 3. 역할 기반 팀 실행 (`team-run.sh`)

마크다운으로 정의된 팀 설정 파일을 읽어, 각 에이전트가 역할을 분담하여 파이프라인으로 동작합니다. 이전 에이전트의 결과가 다음 에이전트의 프롬프트로 자동 주입됩니다.

```bash
# 코드 리뷰 팀 실행
/home/ubuntu/skills/ai-codex-orchestrator/scripts/team-run.sh \
  /home/ubuntu/skills/ai-codex-orchestrator/templates/team-code-review.md

# 풀스택 개발 팀 실행
/home/ubuntu/skills/ai-codex-orchestrator/scripts/team-run.sh \
  /home/ubuntu/skills/ai-codex-orchestrator/templates/team-fullstack-dev.md
```

팀 설정 파일 작성 방법은 `templates/` 디렉토리의 예제를 참고하세요.

## Setup & Maintenance

사용 전 필요한 도구들이 설치되어 있는지 확인하세요.

```bash
/home/ubuntu/skills/ai-codex-orchestrator/scripts/check-tools.sh
```

- **설치 및 인증 가이드**: 자세한 도구별 설치 방법은 `references/setup-guide.md`를 참고하세요.
- **명령어 치트시트**: 각 도구의 기본 CLI 사용법은 `references/cli-cheatsheet.md`를 참고하세요.

## Advanced Usage

### 백그라운드 / tmux 실행

시간이 오래 걸리는 작업은 `--tmux` 옵션을 사용해 백그라운드 세션에서 안전하게 실행할 수 있습니다.

```bash
/home/ubuntu/skills/ai-codex-orchestrator/scripts/run-agent.sh opencode --tmux -- "전체 코드베이스 리팩토링"

# 진행 상황 확인
tmux attach -t agent-opencode-...
```

### 세션 및 기록 관리

모든 실행 기록, 프롬프트, 응답 결과는 현재 작업 디렉토리 하위의 `.agent-sessions/` 폴더에 자동 저장됩니다. 에러가 발생하거나 과거 기록이 필요할 때 이 폴더를 확인하세요.
