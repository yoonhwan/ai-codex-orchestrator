#!/usr/bin/env python3
"""결과물 파일 + ISSUE 채널 모니터 - watch -n3 python3 monitor-files.py <session_dir>"""
import glob as globmod
import json, os, sys

session = sys.argv[1] if len(sys.argv) > 1 else ""

if not session:
    runs = os.path.expanduser("~/.aco/runs")
    dirs = sorted([d for d in os.listdir(runs) if os.path.isdir(os.path.join(runs, d))], reverse=True)
    if not dirs:
        print("실행 중인 세션 없음"); sys.exit(0)
    session = os.path.join(runs, dirs[0])

# output_dir를 bead-plan.json에서 읽기
output_dir = None
plan_file = os.path.join(session, "bead-plan.json")
if os.path.exists(plan_file):
    with open(plan_file) as f:
        plan = json.load(f)
    output_dir = plan.get("output_dir")

if not output_dir:
    # 폴백: 세션 디렉토리 내 output/
    output_dir = os.path.join(session, "output")

output_dir = os.path.expanduser(output_dir)

print(f"=== 결과물 파일 ({output_dir}) ===")
if os.path.isdir(output_dir):
    # glob으로 모든 파일 탐색 (재귀)
    files = sorted(globmod.glob(os.path.join(output_dir, "**", "*"), recursive=True))
    files = [f for f in files if os.path.isfile(f)]
    if files:
        for fpath in files:
            rel = os.path.relpath(fpath, output_dir)
            sz = os.path.getsize(fpath)
            print(f"  {rel:<30} ({sz:,} bytes)")
    else:
        print("  (파일 없음)")
else:
    print(f"  (디렉토리 없음: {output_dir})")

print()
print("=== ISSUE 채널 ===")
msgs_file = os.path.join(session, "messages.jsonl")
if os.path.exists(msgs_file):
    with open(msgs_file) as f:
        msgs = [json.loads(l) for l in f if l.strip()]
    issues = [m for m in msgs if m.get("type") == "ISSUE"]
    for i in issues[-5:]:
        pay  = i.get("payload") or {}
        sev  = str(pay.get("severity", "?"))[:8]
        desc = str(pay.get("description", "?"))[:50]
        print(f"  [{sev:<8}] {desc}")
    if not issues:
        print("  없음")
