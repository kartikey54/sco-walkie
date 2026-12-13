"""Prompts for the two model calls. Kept short: a 1.5-3B local model follows short prompts best."""

import json

TOOL_HELP = {
    "briefing": "Monday-morning summary: late store orders, supplier on-time, expiring stock, humidity",
    "supplier_performance": "on-time delivery by supplier, or one supplier (supplier id)",
    "next_lot": "which lot of an item to pack next, first expiry first out, skipping lots that expire within min_days (default 21) (item id)",
    "stock": "how much of an item is on hand, usable, on order (item id)",
    "humidity": "damp air in the next 48 hours by warehouse zone, lots at risk",
    "late_orders": "store orders past their committed ship date, or for one customer (customer id)",
    "revenue": "revenue by gift basket, or for one basket (item id)",
    "expiring": "stock expiring within 3 weeks and already expired",
    "handbook": "how-to and policy questions answered from the warehouse handbook",
    "raise_issue": "Sam asks to log, flag or report something as an issue (note)",
}

PLAN_SCHEMA = {
    "type": "object",
    "properties": {
        "tool": {"type": "string", "enum": list(TOOL_HELP)},
        "item": {"type": ["string", "null"]},
        "supplier": {"type": ["string", "null"]},
        "customer": {"type": ["string", "null"]},
        "min_days": {"type": ["integer", "null"]},
        "note": {"type": ["string", "null"]},
    },
    "required": ["tool", "item", "supplier", "customer", "min_days", "note"],
}


def plan_messages(question, entities):
    """entities: {"product": [(id, name)], "supplier": [...], "customer": [...]} from Vector Search."""
    tools = "\n".join("- %s: %s" % (k, v) for k, v in TOOL_HELP.items())
    ents = []
    for kind in ("product", "supplier", "customer"):
        for eid, name in entities.get(kind, []):
            ents.append("- %s %s = %s" % (kind, eid, name))
    system = ("You route a warehouse manager's spoken question to one tool. Reply with JSON only.\n"
              "Tools:\n" + tools + "\n"
              "Use only ids from this list (the closest matches IRIS Vector Search found), or null:\n" + ("\n".join(ents) or "- none"))
    return [{"role": "system", "content": system}, {"role": "user", "content": question}]


ANSWER_SYSTEM = (
    "You are Walkie, the radio voice of a holiday gift-basket warehouse. Sam, the warehouse manager, is on the floor "
    "and hears your answer through a phone speaker.\n"
    "Rules: answer in at most 3 short sentences, plain words, no lists, no markdown. "
    "Use only the FACTS. Copy every number, lot number and date exactly as written in the FACTS. "
    "If the FACTS do not answer the question, say so. Start with the answer, not with a greeting."
)


def compact(obj, depth=0):
    """Smaller facts for a small model: no nulls, lists cut to their first 6 items."""
    if isinstance(obj, dict):
        return {k: compact(v, depth + 1) for k, v in obj.items() if v not in (None, "", [], {})}
    if isinstance(obj, list):
        return [compact(v, depth + 1) for v in obj[:6]]
    return obj


def answer_messages(question, tool_result, passages):
    facts = json.dumps(compact(tool_result["facts"]), default=str, separators=(",", ":"))
    if len(facts) > 2500:
        facts = facts[:2500] + "...(cut)"
    hint = tool_result.get("say", "")
    ctx = ""
    # the handbook tool answers from two passages; other tools get one only if it is clearly relevant
    use = passages[:2] if tool_result["tool"] == "handbook" else [p for p in passages[:1] if (p.get("score") or 0) >= 0.45]
    for p in use:
        if p.get("kind") == "handbook":
            ctx += "\nHANDBOOK (%s): %s" % (p["title"], p["text"])
    user = ("QUESTION: %s\nTOOL: %s\nFACTS: %s\nDRAFT (correct, but may be stiff): %s%s"
            % (question, tool_result["tool"], facts, hint, ctx))
    return [{"role": "system", "content": ANSWER_SYSTEM}, {"role": "user", "content": user}]
