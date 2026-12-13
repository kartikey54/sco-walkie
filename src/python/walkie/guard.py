"""Grounding check for spoken answers.

A small local model can misread a number. Before Sam hears an answer, every number,
lot number and date in it must appear in the facts the tool returned (allowing
the usual spoken forms: 80.2 vs 80.20, 1,250 vs 1250, 0.802 vs 80.2%). If anything
does not, the model's answer is replaced by the tool's own sentence and the trace
records why.
"""

import json
import re

NUM = re.compile(r"(?<![A-Za-z0-9-])\$?(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d+))?")
LOT = re.compile(r"\bLOT-[A-Z0-9]+\b", re.I)
DATE = re.compile(r"\b20\d\d-\d\d-\d\d\b")
# 0 and 1 are too common in speech ("one of them", "no lots") to check; every other number is checked
SMALL_OK = {"0", "1"}
# spelled-out numbers are checked like digits ("one" is left alone: "the one in Aisle B")
WORDNUM = {"two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
           "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
           "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60,
           "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100}
WORDS = re.compile(r"\b(" + "|".join(WORDNUM) + r")\b", re.I)


def _numbers(text):
    out = set()
    for m in NUM.finditer(text):
        whole = m.group(1).replace(",", "")
        frac = m.group(2)
        out.add(float(whole + ("." + frac if frac else "")))
    return out


def _walk(obj, acc):
    if isinstance(obj, dict):
        for v in obj.values():
            _walk(v, acc)
    elif isinstance(obj, list):
        for v in obj:
            _walk(v, acc)
    elif isinstance(obj, bool) or obj is None:
        return
    elif isinstance(obj, (int, float)):
        acc.add(float(obj))
    else:
        acc.update(_numbers(str(obj)))


STAMP = re.compile(r"\b20\d\d-(\d\d)-(\d\d)(?:[ T](\d\d):\d\d)?")
CLOCK = re.compile(r"\b(\d{1,2}):(\d\d)\b")


def allowed_numbers(facts, extra_text=""):
    acc = set()
    _walk(facts, acc)
    acc.update(_numbers(extra_text))
    # spoken dates and times: "Dec 14", "14th", "03:00" come from ISO stamps in the facts
    for m in STAMP.finditer(json.dumps(facts, default=str) + " " + extra_text):
        acc.add(float(int(m.group(1))))
        acc.add(float(int(m.group(2))))
        if m.group(3):
            acc.add(float(int(m.group(3))))
    forms = set()
    for x in acc:
        forms.add(round(x, 2))
        forms.add(round(x, 1))
        forms.add(float(round(x)))
        if 0 < abs(x) <= 1:
            forms.add(round(x * 100, 1))
            forms.add(float(round(x * 100)))
        if abs(x) >= 1000:  # "about 12 thousand", "$12.4k"
            forms.add(round(x / 1000, 1))
            forms.add(float(round(x / 1000)))
    return forms


def check(answer, facts, extra_text=""):
    """Returns {"grounded": bool, "unsupported": [...], "checked": n}."""
    blob = json.dumps(facts, default=str) + " " + extra_text
    allowed = allowed_numbers(facts, extra_text)
    bad = []
    checked = 0
    stripped = answer
    for pat in (LOT, DATE):
        for m in pat.finditer(answer):
            checked += 1
            if m.group(0).upper() not in blob.upper():
                bad.append(m.group(0))
        stripped = pat.sub(" ", stripped)
    for m in CLOCK.finditer(stripped):
        checked += 1
        if float(int(m.group(1))) not in allowed:
            bad.append(m.group(0))
    stripped = CLOCK.sub(" ", stripped)
    stripped = re.sub(r"(\d)(st|nd|rd|th)\b", r"\1", stripped)
    stripped = WORDS.sub(lambda m: " %d " % WORDNUM[m.group(1).lower()], stripped)
    for m in NUM.finditer(stripped):
        whole = m.group(1).replace(",", "")
        frac = m.group(2)
        val = float(whole + ("." + frac if frac else ""))
        token = m.group(0)
        if not frac and whole in SMALL_OK:
            continue
        checked += 1
        if round(val, 2) in allowed or round(val, 1) in allowed or (not frac and float(round(val)) in allowed):
            continue
        bad.append(token)
    return {"grounded": not bad, "unsupported": bad, "checked": checked}
