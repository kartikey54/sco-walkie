"""Glue between IRIS Embedded Python and the plain-Python core.

Every function takes the `iris` module as its first argument, so this file imports
nothing from IRIS itself and the rest of the package stays testable outside IRIS.
"""

import csv
import json
import os
import re
import time

from . import embed, guard, llm, prompts, router, tools

KINDS = (("intent", 8), ("product", 5), ("supplier", 3), ("customer", 3), ("handbook", 3))


def db_for(iris):
    def db(sql, *args):
        return [tuple(r) for r in iris.sql.exec(sql, *args)]
    return db


def cfg(iris):
    return json.loads(iris.cls("Walkie.Config").Json())


def embedder(iris):
    return embed.get(iris.cls("Walkie.Config").ModelDir())


# ---------------------------------------------------------------- vector index

def _handbook(path):
    """handbook.md: '## Title {ref}' headings, one passage per section."""
    out, title, ref, buf = [], None, None, []
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^##\s+(.*?)\s*\{(\w[\w-]*)\}\s*$", line)
            if m:
                if title:
                    out.append((ref, title, " ".join(" ".join(buf).split())))
                title, ref, buf = m.group(1), m.group(2), []
            elif title is not None and not line.startswith("#"):
                buf.append(line.strip())
    if title:
        out.append((ref, title, " ".join(" ".join(buf).split())))
    return out


def build_index(iris, data_dir):
    """(Re)build Walkie_Data.Passage: handbook sections, intent examples, spoken aliases and
    every product, supplier and customer name in SC_Data, each with its embedding."""
    e = embedder(iris)
    rows = []  # (kind, ref, title, text)
    for ref, title, text in _handbook(os.path.join(data_dir, "handbook.md")):
        rows.append(("handbook", ref, title, title + ". " + text))
    with open(os.path.join(data_dir, "intents.csv"), newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            rows.append(("intent", r["tool"], r["tool"], r["example"]))
    names = {}
    for kind, table in (("product", "Product"), ("supplier", "Supplier"), ("customer", "Customer")):
        for uid, name in iris.sql.exec("SELECT uid, name FROM SC_Data." + table):
            names[uid] = name
            rows.append((kind, uid, name, name))
            short = re.sub(r"\s*\(.*?\)\s*", " ", name).strip()  # "Candy Canes (12 ct)" -> "Candy Canes"
            if short != name:
                rows.append((kind, uid, name, short))
    with open(os.path.join(data_dir, "aliases.csv"), newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            rows.append((r["kind"], r["ref"], names.get(r["ref"], r["ref"]), r["alias"]))
    t = time.time()
    vecs = e.embed([r[3] for r in rows])
    try:
        iris.sql.exec("DELETE FROM Walkie_Data.Passage")
    except Exception as exc:  # SQLCODE 100 (nothing to delete) comes back as an empty error
        if str(exc).strip():
            raise
    stmt = iris.sql.prepare("INSERT INTO Walkie_Data.Passage (Kind, Ref, Title, Text, Embedding) VALUES (?, ?, ?, ?, TO_VECTOR(?, DOUBLE, 384))")
    for (kind, ref, title, text), v in zip(rows, vecs):
        stmt.execute(kind, ref, title, text, embed.to_vector_literal(v))
    iris.gref("^Walkie")["embedder"] = e.name
    counts = {}
    for r in rows:
        counts[r[0]] = counts.get(r[0], 0) + 1
    return {"embedder": e.name, "rows": len(rows), "byKind": counts, "seconds": round(time.time() - t, 1)}


def retrieve(iris, question):
    """IRIS Vector Search: the closest intents, entities and handbook passages to the question."""
    t = time.time()
    e = embedder(iris)
    stored = iris.gref("^Walkie").get(["embedder"], "")
    if stored and stored != e.name:
        return {"error": "index was built with %s but %s is loaded: rebuild the index" % (stored, e.name), "hits": [], "embedder": e.name}
    v = embed.to_vector_literal(e.embed([question])[0])
    hits = []
    for kind, k in KINDS:
        sql = ("SELECT TOP %d Ref, Title, Text, VECTOR_COSINE(Embedding, TO_VECTOR(?, DOUBLE, 384)) AS score "
               "FROM Walkie_Data.Passage WHERE Kind = ? ORDER BY score DESC") % k
        for ref, title, text, score in iris.sql.exec(sql, v, kind):
            hits.append({"kind": kind, "ref": ref, "title": title, "text": text, "score": round(float(score), 4)})
    return {"hits": hits, "embedder": e.name, "ms": int((time.time() - t) * 1000)}


# ---------------------------------------------------------------- agent steps

def router_plan(question, hits, embedder_name):
    return router.plan(question, hits, embedder_name)


def known_ids(iris):
    k = {}
    for kind, table in (("product", "Product"), ("supplier", "Supplier"), ("customer", "Customer")):
        k[kind] = {r[0] for r in iris.sql.exec("SELECT uid FROM SC_Data." + table)}
    return k


def plan_messages(question, hits):
    ents = {}
    for h in hits:
        if h["kind"] in ("product", "supplier", "customer"):
            lst = ents.setdefault(h["kind"], [])
            if all(h["ref"] != r for r, _ in lst):
                lst.append((h["ref"], h["title"]))
    return prompts.plan_messages(question, ents)


def accept_model_plan(iris, content, rplan):
    raw = llm.parse_json(content)
    if not isinstance(raw, dict):
        return dict(rplan, source="router"), ["model reply was not JSON, used the router's plan"]
    return router.validate_llm_plan(raw, rplan, known_ids(iris))


def run_tool(iris, tool, args, question, hits, now=None):
    return tools.run(db_for(iris), cfg(iris), tool, args, passages=[h for h in hits if h["kind"] == "handbook"], question=question, now=now)


def answer_messages(question, tool_result, hits):
    return prompts.answer_messages(question, tool_result, [h for h in hits if h["kind"] == "handbook"])


def check(answer, facts, extra_text):
    return guard.check(answer, facts, extra_text)
