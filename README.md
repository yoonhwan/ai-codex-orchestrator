# AI Codex Orchestrator (ACO) v1.0

> **AI 코딩 도구 통합 + 멀티 에이전트 오케스트레이션** — 5가지 AI 코딩 도구를 CLI에서 비대화형으로 실행하고, 자율 라우팅 기반 멀티 에이전트 파이프라인으로 소프트웨어를 자동 생산합니다.

---

## v1.0 신기능

v1.0은 기존 3가지 도구 실행 기능에 **멀티 에이전트 오케스트레이션 엔진**을 추가합니다.

| 기능 | 설명 | 스크립트 |
|------|------|----------|
| 단일 도구 실행 | 5가지 AI 도구를 동일 인터페이스로 실행 | `run-agent.sh` |
| 팬아웃/팬인 | 여러 AI에 동시 질문 → 결과 통합 | `fan-out.sh` |
| 팀 파이프라인 | 마크다운 기반 역할 분담 파이프라인 | `team-run.sh` |
| **멀티 에이전트** | JSON 기반 자율 라우팅 파이프라인 (신규) | `aco` CLI |

---

## 빠른 시작

### 1. 설치

```bash
git clone https://github.com/your-org/ai-codex-orchestrator.git
cd ai-codex-orchestrator
bash install.sh
source ~/.zshrc   # 또는 source ~/.bashrc
```

### 2. 설치 확인

```bash
check-tools.sh    # 도구별 설치 상태 확인
aco version       # ACO 버전 확인
```

### 3. 기본 사용

```bash
# 단일 도구 실행
run-agent.sh gemini -- "파이썬으로 구구단 코드 만들어줘"

# 여러 도구 동시 질문
fan-out.sh --tools "gemini,codex,claude" --merge claude -- "코드 리뷰해줘"

# 멀티 에이전트 파이프라인 (신규!)
aco run examples/simple-chain/ --dry-run   # 계획 확인
aco run examples/simple-chain/              # 실행
```

---

## 핵심 기능

### 1. 단일 도구 실행 (`run-agent.sh`)

5가지 AI 코딩 도구를 동일한 인터페이스로 비대화형 실행합니다.

```bash
run-agent.sh gemini -- "파이썬으로 구구단 코드 만들어줘"
run-agent.sh claude -f prompt.md -o result.md
cat error.log | run-agent.sh codex -- "이 에러를 해결해줘"
```

지원 도구: `gemini` · `codex` · `claude` · `opencode` · `cursor`

**결과 확인:**
- **콘솔 출력**: 결과가 터미널에 바로 출력됩니다
- **파일 저장**: `-o result.md` 옵션으로 파일에 저장
- **세션 기록**: `.agent-sessions/` 폴더에 자동 보관 (query.md, response.md)

### 2. 팬아웃/팬인 (`fan-out.sh`)

하나의 질문을 여러 AI에 동시에 보내고, 메인 모델이 결과를 종합합니다.

```bash
fan-out.sh --tools "gemini,codex,claude" --merge claude \
  -- "이 프로젝트의 아키텍처를 분석해줘"
```

### 3. 팀 파이프라인 (`team-run.sh`)

마크다운으로 팀을 정의하면 이전 에이전트의 결과가 다음 에이전트의 입력으로 자동 주입됩니다.

```bash
team-run.sh templates/team-code-review.md
```

### 4. 멀티 에이전트 오케스트레이션 (`aco` CLI) — 신규

`bead-plan.json` 하나로 완전자동 멀티 에이전트 파이프라인을 실행합니다.

```bash
# bead-plan.json이 있는 디렉토리 실행
aco run examples/review-loop/

# 상태 확인
aco status <bead-id>

# 메시지 로그 확인
aco logs <bead-id> --tail 20

# 세션 종료
aco stop <bead-id>
```

#### bead-plan.json 구조

```json
{
  "title": "Todo App with Review",
  "spec": "Express.js 기반 Todo CRUD 앱. 아키텍처 리뷰 필수.",
  "tech_stack": ["Node.js", "Express"],
  "phases": [
    {
      "phase_index": 0,
      "phase": "design",
      "entry_crew": "architect",
      "routing": {
        "on_complete": "devils_advocate",
        "on_changes_requested": "architect",
        "on_approve": "backend_coder",
        "on_escalate": "team_lead"
      },
      "max_rounds": 3
    }
  ]
}
```

#### 자율 라우팅 시스템

크루(에이전트)는 routing 테이블만 보고 다음 행선지를 스스로 결정합니다.

```
architect → devils_advocate (COMPLETED → on_complete)
         ← architect       (CHANGES_REQUESTED → on_changes_requested, round++)
         → backend_coder   (APPROVED → on_approve)
         → team_lead       (ESCALATED or max_rounds 초과 → on_escalate)
```

#### 크루 종류

| 크루 | 역할 | 모델 |
|------|------|------|
| architect | 시스템 설계, API 명세 | opus |
| devils_advocate | 반대 의견, 약점 검증 | codex |
| frontend_coder | UI 컴포넌트, 페이지 | sonnet |
| backend_coder | API, 비즈니스 로직 | sonnet |
| frontend_reviewer | FE 코드 리뷰 | opus |
| backend_reviewer | BE 코드 리뷰 | opus |
| doc_writer | 문서 작성 | sonnet |

전체 크루 목록은 `shared/crew-roster.json` 참조.

---

## 설치 방법

### 방법 1: install.sh (권장)

```bash
git clone https://github.com/your-org/ai-codex-orchestrator.git
cd ai-codex-orchestrator
bash install.sh
```

`install.sh`가 자동으로:
- `~/.aco/` 런타임 디렉토리 생성
- 스크립트, 스펙, 크루 설정 복사
- `~/.zshrc`에 PATH 및 alias 등록
- 필수 도구(tmux, python3, jq) 확인

### 방법 2: INSTALL-PROMPT.md (비전공자용)

`INSTALL-PROMPT.md` 내용을 Claude Code / OpenCode에 붙여넣으면 AI가 인터뷰하며 맞춤 설치합니다.

### 필수 의존성

| 도구 | 용도 | 설치 |
|------|------|------|
| tmux | 멀티 에이전트 세션 관리 | `brew install tmux` |
| python3 | 메시지 릴레이, 모니터링 | 기본 설치 |
| jq | JSON 파싱 | `brew install jq` |

### AI 코딩 도구 (최소 1개)

| 도구 | OAuth (무료) | API 키 | 설치 명령 |
|------|:---:|:---:|---|
| Gemini CLI | ✓ | ✓ | `npm i -g @google/gemini-cli` |
| Codex CLI | ✓ | ✓ | `npm i -g @openai/codex` |
| Claude Code | ✓ | ✓ | `npm i -g @anthropic-ai/claude-code` |
| OpenCode | - | ✓ | `curl -fsSL https://opencode.ai/install \| bash` |

---

## 파일 구조

```
ai-codex-orchestrator/
├── README.md                          # 이 파일
├── SKILL.md                           # 스킬 메인 문서
├── INSTALL-PROMPT.md                  # 비전공자용 설치 프롬프트
├── install.sh                         # 원클릭 설치 스크립트
│
├── scripts/
│   ├── run-agent.sh                   # 단일 도구 실행기
│   ├── fan-out.sh                     # 멀티 도구 동시 실행 + 통합
│   ├── team-run.sh                    # 역할 기반 팀 파이프라인
│   ├── check-tools.sh                 # 설치 상태 확인
│   ├── aco                            # 멀티 에이전트 CLI (신규)
│   ├── session-init.sh                # 세션 초기화
│   ├── spawn-crew.sh                  # 크루 tmux 윈도우 스폰
│   ├── msg-relay.sh                   # 메시지 자동 릴레이
│   ├── dashboard.sh                   # tmux 대시보드
│   ├── teardown.sh                    # 완주 후 정리
│   ├── monitor-messages.py            # 메시지 모니터
│   ├── monitor-phase.py               # Phase 상태 모니터
│   └── monitor-files.py               # 결과물 파일 모니터
│
├── specs/
│   ├── PROTOCOL-SPEC.md               # 통신 프로토콜 스펙
│   └── CREW-STANDARD-PROMPT.md        # 크루 표준 프롬프트 템플릿
│
├── shared/
│   └── crew-roster.json               # 크루 등록부 (모델, 역할)
│
├── crew-skills/                       # 크루별 SKILL.md
│   ├── aco-architect/SKILL.md
│   ├── aco-team-lead/SKILL.md
│   ├── aco-devils-advocate/SKILL.md
│   ├── aco-frontend-coder/SKILL.md
│   └── aco-backend-coder/SKILL.md
│
├── examples/
│   ├── simple-chain/bead-plan.json    # 단순 체인 예제
│   ├── review-loop/bead-plan.json     # 리뷰 루프 예제
│   └── fullstack-app/bead-plan.json   # 풀스택 병렬 예제
│
├── templates/
│   ├── team-code-review.md            # 코드 리뷰 팀 예제
│   ├── team-fullstack-dev.md          # 풀스택 개발 팀 예제
│   └── bead-plan.template.json        # bead-plan 전체 템플릿
│
└── references/
    ├── setup-guide.md                 # 도구별 설치/인증 가이드
    └── cli-cheatsheet.md              # CLI 명령어 치트시트
```

---

## aco CLI 레퍼런스

```bash
aco version                      # 설치 버전 표시
aco install                      # 소스 → 런타임 설치
aco init [project-path]          # 프로젝트에 ACO 환경 설정
aco run <dir> [--dry-run]        # bead-plan.json 실행
aco status <bead-id>             # Phase/크루 상태 조회
aco logs <bead-id> [--tail N]    # 메시지 로그 출력
aco stop <bead-id>               # tmux 세션 종료
aco cleanup [project-path]       # ACO 환경 제거
aco help                         # 도움말
```

### 실행 흐름

```
1. bead-plan.json 작성
2. aco run examples/my-task/
3. tmux 대시보드 자동 기동 (4-pane 모니터링)
4. 크루 자동 스폰 (tmux 윈도우)
5. msg-relay가 2초 폴링으로 메시지 전달
6. 크루들이 자율 라우팅으로 작업 진행
7. Phase 전환 자동 감지
8. 완주 시 teardown + 결과물 정리
```

### tmux 대시보드 연결

```bash
# iTerm2 CC 모드
tmux -CC attach -t aco-XXXXXX

# 일반 터미널
tmux attach -t aco-XXXXXX
```

대시보드 구조:
```
┌──────────────────────┬────────────────┐
│ 전체 메시지 흐름       │ Phase 상태     │
├──────────────────────┼────────────────┤
│ 결과물 파일 감시       │ msg-relay 실행 │
└──────────────────────┴────────────────┘
```

---

## 예제

### simple-chain: 단순 체인

```bash
aco run examples/simple-chain/ --dry-run
```

`architect → backend_coder → doc_writer` — 루프 없는 직선 체인.

### review-loop: 리뷰 루프

```bash
aco run examples/review-loop/ --dry-run
```

`architect ↔ devils_advocate` (최대 3라운드) → `backend_coder → doc_writer`

### fullstack-app: 병렬 풀스택

```bash
aco run examples/fullstack-app/ --dry-run
```

설계 → 프론트엔드 + 백엔드 병렬 구현 → 문서화

---

## 보안 주의사항

멀티 에이전트 모드는 크루를 tmux에서 자동 실행합니다. 일부 도구에 아래 플래그를 사용합니다:

| 도구 | 플래그 | 의미 |
|------|--------|------|
| Claude Code | `--dangerously-skip-permissions` | 권한 확인 건너뛰기 |
| Codex CLI | `--dangerously-bypass-approvals-and-sandbox` | 승인/샌드박스 우회 |
| Gemini CLI | `--approval-mode yolo` | 자동 승인 |

> ⚠️ 이 플래그들은 **신뢰할 수 있는 환경에서만** 사용하세요. 악의적인 프롬프트가 시스템 명령을 실행할 수 있습니다.

---

## 아키텍처 개요

### 멀티 에이전트 시스템

```
┌─────────────────────────────────────────┐
│  bead-plan.json (워크플로우 정의)         │
└────────────────┬────────────────────────┘
                 │ aco run
                 ▼
┌─────────────────────────────────────────┐
│  aco CLI                                │
│  1. session-init.sh → messages.jsonl    │
│  2. dashboard.sh → tmux 대시보드         │
│  3. spawn-crew.sh → 크루 스폰            │
│  4. msg-relay.sh → 메시지 폴링           │
└────────────────┬────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────┐
│  크루 파이프라인 (자율 라우팅)            │
│  architect → devils_advocate → coder    │
│  → reviewer → tester → doc_writer       │
└────────────────┬────────────────────────┘
                 │
                 ▼
┌─────────────────────────────────────────┐
│  결과물                                  │
│  - output_dir/ 소스코드                  │
│  - bead_output.md 결과 보고서            │
│  - messages.jsonl 전체 통신 로그         │
└─────────────────────────────────────────┘
```

### 핵심 설계 원칙

| 원칙 | 설명 |
|------|------|
| **Append-Only** | messages.jsonl 절대 덮어쓰기 금지 |
| **자율 라우팅** | 크루가 routing 테이블로 스스로 진로 결정 |
| **선언적 워크플로우** | 코드 아님, JSON으로 Phase/routing 정의 |
| **Phase 자동 전환** | msg-relay가 APPROVED 감지 시 자동 전환 |

---

## 환경변수

```bash
ACO_HOME                     # 런타임 홈 (기본: ~/.aco)
AGENT_WORK_DIR               # 작업 디렉토리 (기본: pwd)
AGENT_SESSION_DIR             # 세션 저장 경로
AGENT_TIMEOUT                 # 타임아웃 초 (기본: 300)
```

---

## 기여하기

1. Fork & Clone
2. 브랜치 생성: `git checkout -b feature/my-feature`
3. 변경사항 커밋
4. PR 생성

---

## License

MIT
