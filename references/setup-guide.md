# 설치 및 설정 가이드

## 목차

1. [필수 의존성](#필수-의존성)
2. [Gemini CLI](#gemini-cli)
3. [Codex CLI](#codex-cli)
4. [Claude Code](#claude-code)
5. [OpenCode](#opencode)
6. [Cursor CLI](#cursor-cli)
7. [인증 방법 요약](#인증-방법-요약)

## 필수 의존성

jq와 tmux가 필요합니다.

```bash
# Ubuntu/Debian
sudo apt install -y jq tmux

# macOS
brew install jq tmux
```

## Gemini CLI

```bash
npm install -g @google/gemini-cli
```

인증은 처음 실행 시 브라우저 OAuth로 진행됩니다. API 키를 사용하려면 환경변수를 설정합니다.

```bash
export GEMINI_API_KEY="your-key"
```

비대화형 테스트:

```bash
gemini -p "Hello" --output-format json | jq '.response'
```

## Codex CLI

```bash
npm install -g @openai/codex
```

ChatGPT 계정 또는 API 키로 인증합니다.

```bash
# API 키 방식
export CODEX_API_KEY="your-key"

# 또는 ChatGPT 로그인
codex login
```

비대화형 테스트:

```bash
codex exec "echo hello world"
```

## Claude Code

```bash
npm install -g @anthropic-ai/claude-code
```

처음 실행 시 브라우저 OAuth로 인증됩니다. API 키를 사용하려면 환경변수를 설정합니다.

```bash
export ANTHROPIC_API_KEY="your-key"
```

비대화형 테스트:

```bash
claude -p "Hello" --output-format json | jq -r '.result'
```

## OpenCode

```bash
curl -fsSL https://opencode.ai/install | bash
```

모델 제공자별 API 키를 설정합니다.

```bash
# OpenAI
export OPENAI_API_KEY="your-key"

# Anthropic
export ANTHROPIC_API_KEY="your-key"

# 또는 대화형 설정
opencode auth login
```

비대화형 테스트:

```bash
opencode run "Hello"
```

## Cursor CLI

```bash
# macOS, Linux, WSL
curl https://cursor.com/install -fsS | bash

# Windows PowerShell
irm 'https://cursor.com/install?win32=true' | iex
```

Cursor 구독 계정의 API 키가 필요합니다.

```bash
export CURSOR_API_KEY="your-key"
```

비대화형 테스트:

```bash
agent -p "Hello"
```

## 인증 방법 요약

| 도구 | OAuth (무료) | API 키 | 환경변수 |
|------|:---:|:---:|---|
| Gemini CLI | O | O | `GEMINI_API_KEY` |
| Codex CLI | O (ChatGPT) | O | `CODEX_API_KEY` |
| Claude Code | O | O | `ANTHROPIC_API_KEY` |
| OpenCode | - | O | 제공자별 키 |
| Cursor CLI | - | O (구독) | `CURSOR_API_KEY` |

OAuth 인증 도구는 브라우저에서 한 번 로그인하면 토큰이 로컬에 저장되어 이후 비대화형 실행에서도 자동으로 사용됩니다. 이것이 바로 "OAuth 정책을 후회하게 만드는" 핵심입니다. 한 번 인증하면 CLI에서 무한으로 비대화형 호출이 가능합니다.
