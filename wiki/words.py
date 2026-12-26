import difflib
import json
import re
import statistics
import subprocess
import sys
import time
import unicodedata
from pathlib import Path


def read(folder, output, legacy=None):
    pictures = sorted(folder.glob("*.png"))
    if not pictures:
        raise SystemExit("Choose a folder made by words.swift.")
    if legacy is not None and str(legacy) != "--legacy":
        raise SystemExit("Use --legacy for a build without copy shapes.")
    shape = [] if legacy is not None else ["--shape", "auto"]
    with output.open("x") as dest:
        for i, picture in enumerate(pictures[:1] + pictures):
            args = ["tools/dev", "text", "view", str(picture), *shape, "--json"]
            start = time.monotonic()
            reply = json.loads(subprocess.check_output(args))
            elapsed = (time.monotonic() - start) * 1000
            if i == 0:
                continue
            row = dict(name=picture.stem, expected=picture.with_suffix(".txt").read_text(), ms=elapsed, reply=reply)
            print(json.dumps(row, ensure_ascii=False), file=dest, flush=True)


def similarity(a, b):
    costs = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        nxt = [i]
        for j, y in enumerate(b, 1):
            nxt.append(min(costs[j] + 1, nxt[-1] + 1, costs[j - 1] + (x != y)))
        costs = nxt
    return max(0, 1 - costs[-1] / max(len(a), 1))


def breaks(s):
    return {(m.start() - sum(c.isspace() for c in s[:m.start()]), len(m.group())) for m in re.finditer(r"\n+", s)}


def score(row):
    actual = row["reply"].get("copy", row["reply"])["text"]
    a, b = (unicodedata.normalize("NFC", s) for s in (row["expected"], actual))
    x, y = ("".join(s.split()) for s in (a, b))
    mapping = {}
    for i, j, n in difflib.SequenceMatcher(None, x, y, autojunk=False).get_matching_blocks():
        for k in range(n + 1):
            mapping[j + k] = i + k
    want = breaks(a)
    got = {(mapping.get(pos, -pos - 1), n) for pos, n in breaks(b)}
    split = len(want & got) / len(want | got) if want or got else 1
    order = difflib.SequenceMatcher(None, a.split(), b.split(), autojunk=False).ratio()
    indents = cells = None
    if row["name"].split("-")[0] in ("python", "javascript", "swift", "rust", "ruby", "terminal"):
        def leading(s):
            return [len(line) - len(line.lstrip(" ")) for line in s.splitlines() if line.strip()]
        indents = similarity(leading(a), leading(b))
    if "\t" in a:
        def grid(s):
            return {(i, j): cell for i, line in enumerate(s.split("\n")) for j, cell in enumerate(line.split("\t"))}
        left, right = grid(a), grid(b)
        coords = left.keys() | right.keys()
        cells = sum(left.get(k) == right.get(k) for k in coords) / len(coords)
    return [a == b, similarity(a, b), similarity(x, y), order, split, indents, cells]


def report(before, after):
    old, new = ([json.loads(line) for line in path.read_text().splitlines()] for path in (before, after))
    if [(r["name"], r["expected"]) for r in old] != [(r["name"], r["expected"]) for r in new]:
        raise SystemExit("Use the same pictures in both runs.")
    mismatches = sum(any(a["reply"][k] != b["reply"][k] for k in ("text", "lines")) for a, b in zip(old, new))
    print(f"{mismatches} pictures with different raw text or lines")
    for rows in old, new:
        times = [r["ms"] for r in rows]
        exact = sum(r["reply"].get("copy", r["reply"])["text"] == r["expected"] for r in rows)
        print(f"{exact}/{len(rows)} exact, median {statistics.median(times):.1f} ms, mean {statistics.mean(times):.1f} ms")
    kinds = [r["name"].split("-")[0] for r in old]
    scores = [[score(r) for r in rows] for rows in (old, new)]
    print("| Picture | Exact | Characters | Nonspace | Order | Breaks | Indent | Cells |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for kind in ["All"] + sorted(set(kinds)):
        runs = []
        for run in scores:
            values = zip(*(v for k, v in zip(kinds, run) if kind == "All" or k == kind))
            runs.append([f"{100 * statistics.mean(nums):.1f}" if (nums := [v for v in col if v is not None]) else "–" for col in values])
        print("| " + kind + " | " + " | ".join(f"{a} → {b}" if a != b else a for a, b in zip(*runs)) + " |")


{"read": read, "report": report}[sys.argv[1]](*map(Path, sys.argv[2:]))
