# CLI 비대화형 치트시트

## 목차

1. [Gemini CLI](#gemini-cli)
2. [Codex CLI](#codex-cli)
3. [Claude Code](#claude-code)
4. [OpenCode](#opencode)
5. [Cursor CLI](#cursor-cli)
6. [공통 파이프 패턴](#공통-파이프-패턴)

## Gemini CLI

```bash
# 기본 실행
gemini -p "프롬프트"

# 모델 지정
gemini -p "프롬프트" -m gemini-2.5-flash

# JSON 출력
gemini -p "프롬프트" --output-format json

# stdin 파이프
cat file.py | gemini -p "이 코드를 리뷰해줘"

# 자동 승인 (파일 수정 허용)
gemini -p "리팩토링해줘" --yolo

# JSON에서 응답만 추출
gemini -p "질문" --output-format json | jq -r '.response'
```

## Codex CLI

```bash
# 기본 실행
codex exec "프롬프트"

# JSON Lines 출력
codex exec --json "프롬프트"

# 결과를 파일로 저장
codex exec "프롬프트" -o result.txt

# 완전 자동 모드
codex exec --full-auto "프롬프트"

# 스키마 기반 구조화 출력
codex exec "프롬프트" --output-schema schema.json -o output.json

# 세션 이어하기
codex exec resume --last "후속 질문"

# 임시 실행 (세션 저장 안함)
codex exec --ephemeral "프롬프트"
```

## Claude Code

```bash
# 기본 실행
claude -p "프롬프트"

# 모델 지정
claude -p "프롬프트" --model claude-sonnet-4-20250514

# JSON 출력
claude -p "프롬프트" --output-format json

# 도구 허용
claude -p "테스트 실행하고 수정해줘" --allowedTools "Bash,Read,Edit"

# 시스템 프롬프트 추가
claude -p "리뷰해줘" --append-system-prompt "보안 전문가 관점으로"

# stdin 파이프
cat error.log | claude -p "이 에러를 분석해줘"

# 이전 세션 이어하기
claude -p "계속해줘" --continue

# 특정 세션 이어하기
claude -p "후속 질문" --resume "$SESSION_ID"

# JSON에서 결과만 추출
claude -p "질문" --output-format json | jq -r '.result'

# JSON 스키마 기반 출력
claude -p "함수 목록 추출" --output-format json \
  --json-schema '{"type":"object","properties":{"functions":{"type":"array","items":{"type":"string"}}}}'

# 커밋 자동 생성
claude -p "staged 변경사항으로 커밋 만들어줘" \
  --allowedTools "Bash(git diff *),Bash(git commit *)"
```

## OpenCode

```bash
# 기본 실행
opencode run "프롬프트"

# 모델 지정
opencode run -m anthropic/claude-sonnet-4-20250514 "프롬프트"

# JSON 출력
opencode run --format json "프롬프트"

# 파일 첨부
opencode run -f src/main.py "이 파일을 리뷰해줘"

# 에이전트 지정
opencode run --agent code-reviewer "프롬프트"

# 세션 이어하기
opencode run -c "이전 대화 계속"

# 서버 모드 (MCP 콜드부트 방지)
opencode serve &
opencode run --attach http://localhost:4096 "프롬프트"
```

## Cursor CLI

```bash
# 기본 실행
agent -p "프롬프트"

# 파일 수정 허용
agent -p --force "리팩토링해줘"

# JSON 출력
agent -p --output-format json "프롬프트"

# 스트리밍 JSON
agent -p --output-format stream-json "프롬프트"

# 이미지 분석
agent -p "이 스크린샷을 분석해줘: ./screenshot.png"
```

## 공통 파이프 패턴

```bash
# git diff를 여러 도구로 리뷰
DIFF=$(git diff --cached)
echo "$DIFF" | gemini -p "코드 리뷰해줘" > review-gemini.md
echo "$DIFF" | claude -p "코드 리뷰해줘" > review-claude.md

# 에러 로그 분석
tail -50 app.log | claude -p "에러 원인을 분석해줘"

# 파일 배치 처리
for f in src/*.py; do
  claude -p "$(cat "$f")\n\n이 코드의 버그를 찾아줘" > "${f}.review"
done

# 결과 체이닝 (A의 결과를 B에 전달)
PLAN=$(claude -p "프로젝트 계획을 세워줘")
echo "$PLAN" | codex exec "이 계획대로 구현해줘"

# JSON 결과에서 특정 필드 추출 후 후속 처리
claude -p "함수 목록을 JSON으로" --output-format json | \
  jq -r '.result' | \
  codex exec "이 함수들의 테스트를 작성해줘"
```
