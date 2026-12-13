"""Evaluate Walkie on the 60 hand-written questions in data/walkie/eval/questions.csv.

Every question goes through the real API (and so through the production, one trace each).
For each planner mode it reports: right tool, right entity, grounded answers, answers the model
worded (vs the tool's sentence) and timing.

  python3 scripts/eval.py                          # modes offline, auto, model on localhost:52790
  python3 scripts/eval.py --modes offline --base http://localhost:52790
Writes eval-results/<mode>.csv with one row per question.
"""
import argparse
import csv
import json
import os
import statistics
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))


def ask(base, q, planner):
    req = urllib.request.Request(base + "/walkie/api/ask", method="POST", data=json.dumps({"question": q, "planner": planner}).encode(),
                                 headers={"Content-Type": "application/json", "X-Walkie": "1"})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.loads(r.read().decode())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="http://localhost:52790")
    ap.add_argument("--modes", default="offline,auto,model")
    ap.add_argument("--questions", default=os.path.join(HERE, "..", "data", "walkie", "eval", "questions.csv"))
    a = ap.parse_args()
    qs = list(csv.DictReader(open(a.questions, encoding="utf-8")))
    os.makedirs("eval-results", exist_ok=True)
    summary = []
    for mode in a.modes.split(","):
        rows, ms = [], []
        tool_ok = arg_ok = arg_n = grounded = model_ans = model_plan = 0
        for q in qs:
            t = time.time()
            r = ask(a.base, q["question"], mode)
            ms.append(r.get("totalMs") or int((time.time() - t) * 1000))
            got_tool = r.get("tool")
            args = r.get("args") or {}
            got_arg = args.get("item") or args.get("supplier") or args.get("customer") or ""
            ok_t = got_tool == q["tool"]
            tool_ok += ok_t
            if q["arg"]:
                arg_n += 1
                arg_ok += (got_arg == q["arg"])
            grounded += bool(r.get("grounded"))
            model_ans += r.get("answerSource") == "model"
            model_plan += r.get("planSource") == "model"
            rows.append([q["question"], q["tool"], got_tool, q["arg"], got_arg, ok_t, r.get("planSource"), r.get("answerSource"),
                         r.get("grounded"), r.get("unsupported"), r.get("totalMs"), r.get("answer")])
        with open(os.path.join("eval-results", mode + ".csv"), "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["question", "expected_tool", "tool", "expected_arg", "arg", "tool_ok", "plan", "answer_by", "grounded", "unsupported", "ms", "answer"])
            w.writerows(rows)
        n = len(qs)
        s = {"mode": mode, "questions": n, "rightTool": "%d/%d" % (tool_ok, n), "rightEntity": "%d/%d" % (arg_ok, arg_n),
             "grounded": "%d/%d" % (grounded, n), "modelWorded": "%d/%d" % (model_ans, n), "modelPlanned": "%d/%d" % (model_plan, n),
             "medianSeconds": round(statistics.median(ms) / 1000, 1), "p90Seconds": round(sorted(ms)[int(0.9 * (n - 1))] / 1000, 1)}
        summary.append(s)
        print(json.dumps(s))
    with open(os.path.join("eval-results", "summary.json"), "w") as f:
        json.dump(summary, f, indent=1)


if __name__ == "__main__":
    main()
