---
name: ai-codex-orchestrator
description: AI 코딩 도구 통합 + 멀티 에이전트 오케스트레이션. 5가지 AI 도구(Gemini, Codex, Claude, OpenCode, Cursor)를 CLI에서 비대화형 실행하고, bead-plan.json 기반 자율 라우팅 멀티 에이전트 파이프라인으로 소프트웨어를 자동 생산합니다.
---

# AI Codex Orchestrator (ACO) v1.0

## Overview

이 스킬은 5가지 AI 코딩 도구를 bash CLI에서 비대화형으로 실행하고, 멀티 에이전트 파이프라인으로 연결하는 오케스트레이터입니다.

### When to Use This Skill (트리거 조건)

- **다중 AI 모델 비교 및 통합 (Fan-out)**: 여러 AI 도구의 의견을 동시에 듣고 종합
- **역할 기반 멀티 에이전트 파이프라인**: 기획→구현→리뷰→테스트 자동화
- **비대화형 백그라운드 작업**: CI/CD에서 AI 도구 스크립트 자동화
- **멀티 에이전트 오케스트레이션**: bead-plan.json으로 자율 라우팅 파이프라인 실행

## Core Capabilities

### 1. 단일 에이전트 실행 (`run-agent.sh`)

```bash
run-agent.sh gemini -- "파이썬으로 구구단 코드 만들어줘"
run-agent.sh claude -f prompt.md -o result.md
cat error.log | run-agent.sh codex -- "이 에러를 해결해줘"
```

지원 도구: `gemini`, `codex`, `claude`, `opencode`, `cursor`

### 2. 여러 도구 동시 질문 후 통합 (`fan-out.sh`)

```bash
fan-out.sh --tools "gemini,codex,claude" --merge claude \
  -- "이 프로젝트의 아키텍처를 분석해줘"
```

### 3. 역할 기반 팀 실행 (`team-run.sh`)

```bash
team-run.sh templates/team-code-review.md
```

### 4. 멀티 에이전트 오케스트레이션 (`aco` CLI)

bead-plan.json 하나로 완전자동 멀티 에이전트 파이프라인을 실행합니다.

```bash
aco run examples/review-loop/           # 실행
aco run examples/simple-chain/ --dry-run # 계획만 확인
aco status <bead-id>                    # 상태 조회
aco logs <bead-id> --tail 20            # 로그 확인
aco stop <bead-id>                      # 세션 종료
```

#### 자율 라우팅

크루는 routing 테이블만 보고 다음 행선지를 결정합니다:
- `COMPLETED` → `on_complete` (다음 크루)
- `CHANGES_REQUESTED` → `on_changes_requested` (이전 크루 재작업)
- `APPROVED` → `on_approve` (다음 Phase)
- `ESCALATED` → `on_escalate` (team_lead 개입)

#### 크루 종류

architect, devils_advocate, frontend_coder, backend_coder, frontend_reviewer, backend_reviewer, doc_writer 등. 전체 목록: `shared/crew-roster.json`

## Setup & Maintenance

```bash
bash install.sh         # 원클릭 설치
check-tools.sh          # 설치 상태 확인
aco help                # 멀티 에이전트 CLI 도움말
```

- 설치 가이드: `references/setup-guide.md`
- CLI 치트시트: `references/cli-cheatsheet.md`
- 프로토콜 스펙: `specs/PROTOCOL-SPEC.md`
- 크루 프롬프트: `specs/CREW-STANDARD-PROMPT.md`
