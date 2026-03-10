# Team: 코드 리뷰 팀

## agent: analyzer
- tool: gemini
- model: gemini-2.5-pro
- prompt: 프로젝트의 전체 구조와 아키텍처를 분석해줘. 주요 파일, 의존성, 디자인 패턴을 파악해서 정리해줘.

## agent: security-reviewer
- tool: claude
- model: claude-sonnet-4-20250514
- depends: analyzer
- prompt: analyzer의 분석 결과를 바탕으로 보안 취약점을 검토해줘. OWASP Top 10 기준으로 점검하고 구체적인 수정 방안을 제시해줘.
- options: --auto-approve

## agent: performance-reviewer
- tool: codex
- depends: analyzer
- prompt: analyzer의 분석 결과를 바탕으로 성능 이슈를 검토해줘. 병목 지점, 메모리 누수 가능성, 최적화 포인트를 찾아줘.

## agent: final-report
- tool: claude
- model: claude-sonnet-4-20250514
- depends: security-reviewer, performance-reviewer
- prompt: 보안 리뷰와 성능 리뷰 결과를 통합하여 최종 코드 리뷰 보고서를 작성해줘. 우선순위별로 정리하고 액션 아이템을 제시해줘.
