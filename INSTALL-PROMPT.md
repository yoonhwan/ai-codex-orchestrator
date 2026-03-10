# AI Codex Orchestrator - 설치 프롬프트

> **사용 방법**: 아래 `---` 사이의 텍스트 전체를 복사해서 OpenCode(또는 Claude Code) 채팅창에 붙여넣으세요.
> zip 파일(`ai-codex-orchestrator.zip`)은 미리 다운로드해두세요.

---

```
안녕! 나 지금 "AI Codex Orchestrator" 스킬을 내 환경에 설치하려고 해.
zip 파일(ai-codex-orchestrator.zip)은 이미 다운로드해뒀어.

설치 전에 내 환경에 맞게 설정하려면 몇 가지를 물어봐야 해.
아래 질문들을 하나씩 순서대로 나한테 물어봐줘 (한 번에 하나씩).
내 답변을 받으면 다음 질문으로 넘어가고, 마지막에 모든 답변을 바탕으로 설치를 진행해줘.

---

[질문 목록 - 순서대로 하나씩 물어볼 것]

Q1. 운영체제가 뭐야?
    선택지: macOS / Windows(WSL) / Linux(Ubuntu)

Q2. zip 파일이 지금 어디 있어? 전체 경로를 알려줘.
    예시: ~/Downloads/ai-codex-orchestrator.zip
          C:\Users\홍길동\Downloads\ai-codex-orchestrator.zip

Q3. 스킬을 어느 폴더에 설치할까?
    - 기본값은 ~/.claude/skills/ 야 (Claude Code 기본 스킬 경로)
    - 다른 곳에 넣고 싶으면 경로를 알려줘
    - 모르겠으면 그냥 "기본값"이라고 해줘

Q4. 지금 설치된 AI 코딩 도구가 뭐야? (여러 개면 다 말해줘)
    선택지: gemini-cli / codex / claude / opencode / cursor / 아직 없음

Q5. 주로 쓸 메인 AI 도구가 뭐야? (결과 통합할 때 기본으로 사용)
    예시: claude, gemini, codex 중 하나

Q6. 스크립트를 어디서나 바로 실행하고 싶어?
    (yes면 PATH에 등록해줄게, no면 전체 경로로만 실행)
    선택지: yes / no

---

[모든 답변을 받은 후 해야 할 작업]

1. zip 파일을 지정한 설치 경로에 압축 해제
   - 예: unzip ~/Downloads/ai-codex-orchestrator.zip -d ~/.claude/skills/

2. 스크립트 실행 권한 부여
   - chmod +x ~/.claude/skills/ai-codex-orchestrator/scripts/*.sh

3. Q6가 yes라면 PATH 등록
   - macOS/Linux: ~/.zshrc 또는 ~/.bashrc에 아래 줄 추가
     export PATH="$PATH:~/.claude/skills/ai-codex-orchestrator/scripts"
   - 적용: source ~/.zshrc (또는 ~/.bashrc)

4. 설치 확인 실행
   - ~/.claude/skills/ai-codex-orchestrator/scripts/check-tools.sh

5. Q4에서 "아직 없음"이라고 했다면, 메인 도구(Q5 답변) 설치 명령어도 알려줘
   - gemini:   npm install -g @google/gemini-cli
   - codex:    npm install -g @openai/codex
   - claude:   npm install -g @anthropic-ai/claude-code
   - opencode: curl -fsSL https://opencode.ai/install | bash
   - cursor:   curl https://cursor.com/install -fsS | bash

6. 설치 완료 후 아래 테스트 명령어로 동작 확인해줘
   - run-agent.sh --help
   - fan-out.sh --help

7. 마지막으로 Q5 메인 도구 기준으로 첫 번째 테스트 실행 예시를 만들어줘.
   예: run-agent.sh claude -- "Hello, 잘 설치됐어?"

---

자, 이제 Q1부터 시작해줘!
```

---

> **팁**: 설치 후 `run-agent.sh --help` 명령어로 전체 사용법을 확인할 수 있습니다.
