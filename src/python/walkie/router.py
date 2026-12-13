"""Deterministic planner: question + IRIS Vector Search hits -> tool and arguments.

Used on its own when no model is reachable, and as the referee for the model's plan:
the model may only pick a tool from the list and entities that exist in SCO.

hits: [{"kind": "intent"|"product"|"supplier"|"customer"|"zone"|"handbook", "ref": ..., "title": ..., "text": ..., "score": cosine}]
"""

import re

KEYWORDS = {
    "next_lot": ["next lot", "which lot", "what lot", "pack next", "pick next", "pick first", "pack first", "oldest", "fefo", "lot of", "which batch", "use first"],
    "supplier_performance": ["supplier", "on time", "on-time", "reliable", "deliver", "truck", "vendor", "late deliver", "who is late", "who's late"],
    "humidity": ["humid", "damp", "rain", "storm", "weather", "sticky", "moist", "wet", "dew"],
    "late_orders": ["late order", "store order", "orders late", "behind", "overdue", "ship today", "backlog", "late store", "orders are late"],
    "revenue": ["revenue", "sales", "sold", "selling", "money", "best seller", "bestseller", "earn", "top basket", "made", "brought in", "bring in"],
    "expiring": ["expir", "going off", "use by", "past date", "best before", "go bad", "shelf life", "out of date"],
    "stock": ["how many", "stock", "on hand", "do we have", "how much", "left of", "inventory of", "run out", "running low"],
    "briefing": ["morning", "brief", "summary", "overview", "dashboard", "what's up", "whats up", "status", "today", "catch me up", "rundown", "monday", "big problems", "first truck"],
    "handbook": ["how do i", "how should", "what do i do", "what should", "procedure", "policy", "rule", "who do i call", "who should i call", "handbook", "allowed", "steps", "can i ", "how warm", "how hot", "how cold", "temperature", "degrees", "what goes in"],
    "raise_issue": ["log this", "log an", "raise an", "raise a", "report a", "report this", "flag", "create an issue", "open an issue", "make a note", "note that", "write up"],
}

NEEDS_ITEM = ("next_lot", "stock")

# explicit commands and how-to phrasings outweigh topic words ("report a problem with the dehumidifier")
STRONG = {"raise_issue": 0.4, "handbook": 0.35}

# cosine thresholds for entity matches, per embedder
ENTITY_MIN = {"onnx": 0.55, "hash": 0.45}


def _kind(embedder_name):
    return "onnx" if "onnx" in (embedder_name or "") else "hash"


def days_in(question):
    m = re.search(r"(\d+)\s*(day|week)", question.lower())
    if not m:
        return None
    n = int(m.group(1))
    return n * 7 if m.group(2).startswith("week") else n


def best_entity(hits, kind, question, embedder_name=""):
    """The best entity of a kind: an alias said word for word wins, else the closest vector."""
    q = " " + re.sub(r"[^a-z0-9 ]", " ", question.lower()) + " "
    cands = [h for h in hits if h["kind"] == kind]
    for h in sorted(cands, key=lambda h: -len(h["text"])):
        alias = " " + re.sub(r"[^a-z0-9 ]", " ", h["text"].lower()).strip() + " "
        if len(alias.strip()) >= 3 and alias in q:
            return dict(h, match="said")
    floor = ENTITY_MIN[_kind(embedder_name)]
    top = max(cands, key=lambda h: h["score"], default=None)
    if top and top["score"] >= floor:
        return dict(top, match="vector")
    return None


def plan(question, hits, embedder_name=""):
    q = question.lower()
    scores = {}
    why = {}
    for h in hits:
        if h["kind"] == "intent":
            if h["score"] > scores.get(h["ref"], 0):
                scores[h["ref"]] = h["score"]
                why[h["ref"]] = "close to: " + h["text"]
    for tool, words in KEYWORDS.items():
        n = sum(1 for w in words if re.search(r"(?<![a-z])" + re.escape(w), q))
        if n:
            scores[tool] = scores.get(tool, 0) + STRONG.get(tool, min(0.3, 0.2 * n))
            why[tool] = (why.get(tool, "") + "; " if tool in why else "") + "keywords"

    product = best_entity(hits, "product", question, embedder_name)
    supplier = best_entity(hits, "supplier", question, embedder_name)
    customer = best_entity(hits, "customer", question, embedder_name)

    # an entity is a strong hint about the tool family
    if product and product.get("match") == "said":
        for t in ("next_lot", "stock"):
            scores[t] = scores.get(t, 0) + 0.1
    if supplier and supplier.get("match") == "said":
        scores["supplier_performance"] = scores.get("supplier_performance", 0) + 0.25
    if customer and customer.get("match") == "said":
        scores["late_orders"] = scores.get("late_orders", 0) + 0.15

    ranked = sorted(scores.items(), key=lambda kv: -kv[1])
    if not ranked:
        tool, conf = "handbook", 0.0
    else:
        tool = ranked[0][0]
        conf = ranked[0][1] - (ranked[1][1] if len(ranked) > 1 else 0)

    args = {}
    if tool in NEEDS_ITEM or tool == "revenue":
        if product:
            args["item"] = product["ref"]
    if tool == "next_lot":
        d = days_in(question)
        if d:
            args["min_days"] = d
    if tool == "supplier_performance" and supplier:
        args["supplier"] = supplier["ref"]
    if tool == "late_orders" and customer:
        args["customer"] = customer["ref"]
    if tool == "raise_issue":
        args["note"] = question
        if product:
            args["item"] = product["ref"]
        if supplier:
            args["supplier"] = supplier["ref"]
    return {"tool": tool, "args": args, "confidence": round(conf, 3), "scores": {k: round(v, 3) for k, v in ranked[:4]},
            "why": why.get(tool, "default"), "entities": {"product": product, "supplier": supplier, "customer": customer}}


def missing_item(p):
    return p["tool"] in NEEDS_ITEM and not p["args"].get("item")


def validate_llm_plan(raw, router_plan, known):
    """Accept the model's plan only where it is valid; fill the rest from the router.

    raw: dict parsed from the model ({tool, item, supplier, customer, min_days, note})
    known: {"product": set(ids), "supplier": set(ids), "customer": set(ids)}
    Returns (plan, notes)."""
    notes = []
    tool = raw.get("tool")
    if not isinstance(tool, str) or tool not in KEYWORDS:
        notes.append("model picked unknown tool %r, used the router's" % tool)
        return dict(router_plan, source="router"), notes
    args = {}
    for key, kind in (("item", "product"), ("supplier", "supplier"), ("customer", "customer")):
        v = raw.get(key)
        if not isinstance(v, str) or v in ("", "null"):
            continue
        if v in known.get(kind, set()):
            args[key] = v
        else:
            notes.append("model %s %r is not in SCO, ignored" % (key, v))
    if tool in NEEDS_ITEM or tool == "revenue":
        if "item" not in args and router_plan["args"].get("item"):
            args["item"] = router_plan["args"]["item"]
            notes.append("item taken from vector search")
    if tool == "next_lot":
        md = raw.get("min_days")
        if isinstance(md, (int, float)) and not isinstance(md, bool) and 1 <= md <= 365:
            args["min_days"] = int(md)
        elif router_plan["args"].get("min_days"):
            args["min_days"] = router_plan["args"]["min_days"]
    if tool == "raise_issue":
        note = raw.get("note")
        args["note"] = note if isinstance(note, str) and note else router_plan["args"].get("note")
    return {"tool": tool, "args": args, "confidence": None, "why": "model plan", "source": "model",
            "entities": router_plan.get("entities")}, notes
