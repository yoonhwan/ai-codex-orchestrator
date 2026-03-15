# AI Codex Orchestrator - 설치 프롬프트

> **사용 방법**: 아래 `---` 사이의 텍스트 전체를 복사해서 Claude Code(또는 OpenCode) 채팅창에 붙여넣으세요.

---

```
안녕! 나 지금 "AI Codex Orchestrator (ACO)" v1.0을 내 환경에 설치하려고 해.
GitHub에서 이미 clone 했어.

설치 전에 내 환경에 맞게 설정하려면 몇 가지를 물어봐야 해.
아래 질문들을 하나씩 순서대로 나한테 물어봐줘 (한 번에 하나씩).
내 답변을 받으면 다음 질문으로 넘어가고, 마지막에 모든 답변을 바탕으로 설치를 진행해줘.

---

[질문 목록 - 순서대로 하나씩 물어볼 것]

Q1. 운영체제가 뭐야?
    선택지: macOS / Windows(WSL) / Linux(Ubuntu)

Q2. git clone한 ai-codex-orchestrator 폴더가 어디야?
    예시: ~/Project/ai-codex-orchestrator

Q3. 지금 설치된 AI 코딩 도구가 뭐야? (여러 개면 다 말해줘)
    선택지: gemini-cli / codex / claude / opencode / cursor / 아직 없음

Q4. 주로 쓸 메인 AI 도구가 뭐야? (멀티 에이전트의 기본 도구)
    예시: claude, gemini, codex 중 하나

Q5. 멀티 에이전트 기능도 쓸 거야? (tmux 기반 자동 파이프라인)
    선택지: yes / no
    → yes면 tmux, python3, jq가 필요해

---

[모든 답변을 받은 후 해야 할 작업]

1. ai-codex-orchestrator 디렉토리로 이동
   cd <Q2에서 받은 경로>

2. install.sh 실행
   bash install.sh
   → 이 스크립트가 자동으로:
     - ~/.aco/ 런타임 디렉토리 생성
     - 스크립트/스펙/크루설정 복사
     - ~/.zshrc에 PATH/alias 등록
     - 필수 도구 확인

3. 환경 적용
   source ~/.zshrc  (또는 source ~/.bashrc)

4. 설치 확인
   check-tools.sh

5. Q3에서 "아직 없음"이라고 했다면, 메인 도구(Q4 답변) 설치 명령어 알려줘
   - gemini:   npm install -g @google/gemini-cli
   - codex:    npm install -g @openai/codex
   - claude:   npm install -g @anthropic-ai/claude-code
   - opencode: curl -fsSL https://opencode.ai/install | bash

6. Q5가 yes면 멀티 에이전트 필수 도구 확인
   - tmux:   brew install tmux (또는 apt install tmux)
   - python3: 기본 설치 확인
   - jq:     brew install jq (또는 apt install jq)

7. 설치 완료 후 테스트
   # 기본 도구 테스트
   run-agent.sh <Q4 답변> -- "Hello, 잘 설치됐어?"

   # 멀티 에이전트 테스트 (Q5가 yes면)
   aco run examples/simple-chain/ --dry-run

---

자, 이제 Q1부터 시작해줘!
```

---

> **팁**: 설치 후 `aco help`로 전체 멀티 에이전트 CLI 사용법을 확인할 수 있습니다.
