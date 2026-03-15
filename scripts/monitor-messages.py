#!/usr/bin/env python3
"""messages.jsonl 실시간 모니터 - watch -n2 python3 monitor-messages.py <session_dir> [filter]"""
import json, os, sys

session = sys.argv[1] if len(sys.argv) > 1 else ""
filt    = sys.argv[2] if len(sys.argv) > 2 else "all"   # all | architect | backend | frontend

if not session:
    # 최신 세션 자동 선택
    runs = os.path.expanduser("~/.aco/runs")
    dirs = sorted([d for d in os.listdir(runs) if os.path.isdir(os.path.join(runs, d))], reverse=True)
    if not dirs:
        print("실행 중인 세션 없음"); sys.exit(0)
    session = os.path.join(runs, dirs[0])

msgs_file = os.path.join(session, "messages.jsonl")
if not os.path.exists(msgs_file):
    print("메시지 없음"); sys.exit(0)

with open(msgs_file) as f:
    msgs = sorted([json.loads(l) for l in f if l.strip()], key=lambda m: m["timestamp"])

FILTERS = {
    "architect":  lambda m: "architect"       in (m.get("from","") or "") or "architect"       in (m.get("to","") or ""),
    "backend":    lambda m: "backend"         in (m.get("from","") or "") or "backend"         in (m.get("to","") or ""),
    "frontend":   lambda m: "frontend"        in (m.get("from","") or "") or "frontend"        in (m.get("to","") or "")
                              or "designer"   in (m.get("from","") or "") or "designer"        in (m.get("to","") or ""),
    "all":        lambda m: True,
}

fn = FILTERS.get(filt, FILTERS["all"])
show = [m for m in msgs if fn(m)]

label = filt if filt != "all" else "전체"
print(f"=== messages.jsonl [{label}] ({len(show)}/{len(msgs)}개) ===")
for m in show[-25:]:
    mid    = (m.get("id") or "?")[:8]
    ts     = (m.get("timestamp") or "?")[:19]
    fr     = (m.get("from") or "-")[:16]
    to     = (m.get("to")   or "-")[:16]
    mtype  = (m.get("type") or "?")[:12]
    status = (m.get("status") or "?")[:12]
    pay    = m.get("payload") or {}
    result = str(pay.get("result") or pay.get("description") or "")[:55]
    print(f"{ts} {mid}.. [{fr:<16}] [{mtype:<12}] {status:<12} -> {to:<16} | {result}")
