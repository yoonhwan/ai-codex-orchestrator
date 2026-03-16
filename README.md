# 🤖 AI Codex Orchestrator

> **Gemini, Codex, Claude, OpenCode, Cursor** — 5가지 AI 코딩 도구를 bash CLI에서 비대화형으로 실행하고, 결과를 통합하는 오케스트레이터 스킬입니다.

한 번의 OAuth 인증 후, 각 서비스의 웹 UI 제한에 구애받지 않고 로컬 터미널에서 스크립트로 AI를 무한 호출할 수 있습니다.

---

## 빠른 시작 (비전공자용)

### 1. 설치

```bash
# zip 다운로드 후 원하는 위치에 압축 해제
unzip ai-codex-orchestrator.zip -d ~/.claude/skills/

# 실행 권한 부여
chmod +x ~/.claude/skills/ai-codex-orchestrator/scripts/*.sh
```

**또는** — `INSTALL-PROMPT.md` 안의 텍스트를 OpenCode / Claude Code에 붙여넣으면  
AI가 직접 인터뷰하면서 맞춤 설치해줍니다. 👇

### 2. 도구 설치 상태 확인

```bash
~/.claude/skills/ai-codex-orchestrator/scripts/check-tools.sh
```

---

### ⚠️ 파일 생성 vs 텍스트 응답

기본 `run-agent.sh` 실행은 **텍스트 응답만** 보장합니다:

```bash
# 기본: 텍스트 응답만 (파일 생성 안 됨)
run-agent.sh gemini -- "구구단 코드 짜줘"

# 파일 생성 원할 때: --auto-approve 필수
run-agent.sh gemini --auto-approve -- "현재 디렉터리에 gugudan.py 파일로 저장하고 실행해줘"
```

| 도구 | 기본 모드 | `--auto-approve` 시 |
|------|-----------|-------------------|
| Gemini | 텍스트만 | `--yolo` → 파일 생성 허용 |
| Codex | 텍스트만 | `--full-auto` → 파일 생성 허용 |
| Claude | 텍스트만 | 도구 사용 허용 |
| OpenCode | 텍스트만 | - |
| Cursor | 텍스트만 | `--force` → 파일 수정 허용 |

---

## 핵심 기능 3가지

### 🔹 1. 단일 도구 실행 (`run-agent.sh`)

5가지 도구를 동일한 인터페이스로 실행합니다.

```bash
# Gemini에게 질문
run-agent.sh gemini -- "파이썬으로 구구단 코드 짜줘"

# Claude에게 파일로 질문하고 결과 저장
run-agent.sh claude -f prompt.md -o result.md

# 에러 로그를 Codex에게 분석 요청
cat error.log | run-agent.sh codex -- "이 에러를 해결해줘"
```

지원 도구: `gemini` · `codex` · `claude` · `opencode` · `cursor`

---

### 🔹 2. 여러 도구 동시 질문 후 통합 (`fan-out.sh`)

하나의 질문을 여러 AI에 동시에 보내고, 메인 모델이 결과를 종합합니다. **(집단 지성 모드)**

```bash
# 3개 도구에 동시 질문 → Claude가 결과 통합
fan-out.sh --tools "gemini,codex,claude" --merge claude \
  -- "이 프로젝트의 아키텍처를 분석해줘"

# 통합 없이 개별 결과만 수집
fan-out.sh --tools "gemini,cursor" --no-merge \
  -- "React 성능 최적화 방법"
```

---

### 🔹 3. 역할 기반 팀 파이프라인 (`team-run.sh`)

마크다운으로 팀을 정의하면, 이전 에이전트의 결과가 다음 에이전트의 입력으로 자동 주입됩니다.

```bash
# 코드 리뷰 팀 실행 (기획 → 구현 → 리뷰)
team-run.sh templates/team-code-review.md

# 풀스택 개발 팀 실행
team-run.sh templates/team-fullstack-dev.md
```

팀 설정 파일 예시:

```markdown
# Team: 코드 리뷰

## agent: planner
- tool: claude
- model: claude-sonnet-4-20250514
- prompt: 코드를 분석하고 개선 계획을 세워줘

## agent: reviewer
- tool: gemini
- model: gemini-2.5-pro
- depends: planner
- prompt: planner의 계획을 바탕으로 상세 리뷰해줘
```

---

## 파일 구조

```
ai-codex-orchestrator/
├── SKILL.md                    # 스킬 메인 문서 (트리거 조건 포함)
├── INSTALL-PROMPT.md           # OpenCode 원샷 설치 프롬프트
├── scripts/
│   ├── run-agent.sh            # 단일 도구 실행기
│   ├── fan-out.sh              # 멀티 도구 동시 실행 + 결과 통합
│   ├── team-run.sh             # 역할 기반 팀 파이프라인
│   └── check-tools.sh          # 설치 상태 확인
├── references/
│   ├── setup-guide.md          # 도구별 설치/인증 가이드
│   └── cli-cheatsheet.md       # 비대화형 명령어 치트시트
└── templates/
    ├── team-code-review.md     # 코드 리뷰 팀 설정 예제
    └── team-fullstack-dev.md   # 풀스택 개발 팀 설정 예제
```

---

## 지원 도구별 비대화형 실행 플래그

| 도구 | 비대화형 플래그 | 인증 방식 |
|------|----------------|-----------|
| Gemini CLI | `--prompt` / stdin | Google OAuth |
| Codex CLI | `--prompt` / `-p` | OpenAI OAuth |
| Claude Code | `--print` / `-p` | Anthropic OAuth |
| OpenCode | `run` subcommand | 다중 provider |
| Cursor | `--headless` | Cursor 계정 |

---

## 설치 방법 (OpenCode 원샷)

`INSTALL-PROMPT.md` 파일의 내용을 **OpenCode 또는 Claude Code** 채팅창에 붙여넣으면,  
AI가 아래 6가지를 인터뷰하고 맞춤 설치를 진행합니다:

1. 운영체제 확인
2. zip 파일 위치
3. 설치 경로 지정
4. 현재 설치된 도구 확인
5. 메인 AI 도구 선택
6. PATH 등록 여부

---

## License

MIT
