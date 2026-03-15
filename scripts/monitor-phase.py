#!/usr/bin/env python3
"""phase-state + history 실시간 모니터 - watch -n2 python3 monitor-phase.py <session_dir>"""
import json, os, sys

session = sys.argv[1] if len(sys.argv) > 1 else ""

if not session:
    runs = os.path.expanduser("~/.aco/runs")
    dirs = sorted([d for d in os.listdir(runs) if os.path.isdir(os.path.join(runs, d))], reverse=True)
    if not dirs:
        print("실행 중인 세션 없음"); sys.exit(0)
    session = os.path.join(runs, dirs[0])

state_file = os.path.join(session, "phase-state.json")
hist_file  = os.path.join(session, "history.jsonl")

print("=== Phase State ===")
if os.path.exists(state_file):
    with open(state_file) as f:
        state = json.load(f)
    print(f"  current_phase: {state.get('current_phase_index', '?')}")
    for k, v in state.get("phases", {}).items():
        if isinstance(v, dict):
            status = v.get("status", "?")
            gate   = v.get("gate", {})
            tracks = v.get("tracks", {})
            g = f" gate={gate.get('completed', [])}" if gate else ""
            t = f" tracks={tracks}" if tracks else ""
            print(f"  [phase {k}] {status}{g}{t}")
else:
    print("  (파일 없음)")

print()
print("=== History (최근 10개) ===")
if os.path.exists(hist_file):
    with open(hist_file) as f:
        evts = [json.loads(l) for l in f if l.strip()]
    for e in evts[-10:]:
        ts     = (e.get("timestamp") or "?")[:19]
        evt    = (e.get("event")  or "?")[:20]
        fr     = (e.get("from")   or "-")[:16]
        to     = (e.get("to")     or "-")[:16]
        status = (e.get("status") or "?")[:10]
        print(f"  {ts} [{evt:<20}] {fr:<16} -> {to:<16} [{status}]")
else:
    print("  (파일 없음)")
