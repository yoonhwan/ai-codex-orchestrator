# Team: 풀스택 개발 팀

## agent: planner
- tool: claude
- model: claude-sonnet-4-20250514
- prompt: 요구사항을 분석하고 구현 계획을 세워줘. 파일 구조, API 설계, 데이터 모델을 포함한 상세 계획서를 작성해줘.
- options: --auto-approve

## agent: backend
- tool: codex
- depends: planner
- prompt: planner의 계획을 바탕으로 백엔드 API를 구현해줘. 테스트 코드도 함께 작성해줘.

## agent: frontend
- tool: cursor
- depends: planner
- prompt: planner의 계획을 바탕으로 프론트엔드 UI를 구현해줘. 반응형 디자인과 접근성을 고려해줘.

## agent: integrator
- tool: claude
- model: claude-sonnet-4-20250514
- depends: backend, frontend
- prompt: 백엔드와 프론트엔드 구현 결과를 검토하고, 통합 이슈를 해결해줘. API 연동 코드를 작성하고 최종 테스트 계획을 세워줘.
