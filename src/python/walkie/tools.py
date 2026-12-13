"""Warehouse tools. Each takes db (a callable: db(sql, *params) -> list of tuples) and a
config dict, and returns a result dict:

  tool    the tool name
  args    the arguments actually used
  facts   plain JSON with every number the answer may use
  say     a short spoken answer built from the facts (the no-LLM answer, and the
          fallback when the model's answer fails the grounding check)
  cards   small tables/figures for the phone screen
  sources what was read (SCO tables, handbook passages)

The SQL runs unchanged on InterSystems IRIS (SC_Data is SCO's data model).
"""

from datetime import datetime, timedelta

SOFT = ("Cookies", "Chocolate", "Snacks")  # categories that go stale in damp air


def _ts(v):
    if v is None or v == "":
        return None
    s = str(v)[:19]
    if len(s) == 10:
        s += " 00:00:00"
    try:
        return datetime.strptime(s, "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None


def _pct(a, b, nd=1):
    return round(100.0 * a / b, nd) if b else None


def _money(x):
    return "$" + format(int(round(x)), ",")


def _day(d):
    return d.strftime("%a %b %d").replace(" 0", " ")


def _hour(d):
    return d.strftime("%a %H:00")


def result(tool, args, facts, say, cards=None, sources=None):
    return {"tool": tool, "args": args, "facts": facts, "say": say, "cards": cards or [], "sources": sources or []}


def as_of(cfg):
    return datetime.strptime(cfg.get("asOf", "2026-12-11"), "%Y-%m-%d")


def product_lookup(db, item):
    """(id, name) for a product id or a name ('candy canes' finds 'Candy Canes (12 ct)')."""
    if not item:
        return None, None
    rows = db("SELECT uid, name FROM SC_Data.Product WHERE uid = ? OR LOWER(name) = ?", item, item.lower())
    if not rows:
        rows = db("SELECT TOP 1 uid, name FROM SC_Data.Product WHERE LOWER(name) LIKE ? ORDER BY uid", "%" + item.lower() + "%")
    return (rows[0][0], rows[0][1]) if rows else (None, None)


def zone_names(db):
    return {z: n for z, n in db("SELECT ZoneId, Name FROM Walkie_Data.Zone")}


# ---------------------------------------------------------------- task 1: suppliers

def supplier_performance(db, cfg, supplier=None):
    asof = as_of(cfg)
    end = asof + timedelta(days=1)
    grace = timedelta(hours=float(cfg.get("graceHours", 8)))
    names = {u: n for u, n in db("SELECT uid, name FROM SC_Data.Supplier")}
    stats = {}
    for sid, arrived, committed, eta in db(
            "SELECT supplierId, actualTimeOfArrival, committedTimeOfArrival, estimatedTimeOfArrival FROM SC_Data.SupplyShipment"):
        s = stats.setdefault(sid, {"delivered": 0, "onTime": 0, "daysLate": 0.0, "inTransit": 0, "runningLate": 0})
        arrived, committed, eta = _ts(arrived), _ts(committed), _ts(eta)
        if arrived and arrived < end:
            s["delivered"] += 1
            if committed is None or arrived <= committed + grace:
                s["onTime"] += 1
            else:
                s["daysLate"] += (arrived - committed).total_seconds() / 86400
        elif not arrived:
            s["inTransit"] += 1
            if eta and committed and eta > committed + grace:
                s["runningLate"] += 1
    rows = []
    for sid, s in stats.items():
        late = s["delivered"] - s["onTime"]
        rows.append({"supplierId": sid, "supplier": names.get(sid, sid), "delivered": s["delivered"], "onTime": s["onTime"],
                     "late": late, "onTimePct": _pct(s["onTime"], s["delivered"]),
                     "avgDaysLateWhenLate": round(s["daysLate"] / late, 1) if late else 0.0,
                     "inTransit": s["inTransit"], "runningLate": s["runningLate"]})
    rows.sort(key=lambda r: (r["onTimePct"] if r["onTimePct"] is not None else 101))
    tot_d = sum(r["delivered"] for r in rows)
    tot_o = sum(r["onTime"] for r in rows)
    facts = {"asOf": cfg.get("asOf"), "graceHours": float(cfg.get("graceHours", 8)), "overallOnTimePct": _pct(tot_o, tot_d), "suppliers": rows}
    card = {"type": "table", "title": "On-time delivery by supplier", "columns": ["Supplier", "On time", "Late", "Trucks running late"],
            "rows": [[r["supplier"], "%s%%" % r["onTimePct"], r["late"], r["runningLate"]] for r in rows]}
    sources = ["SC_Data.SupplyShipment (actual vs committed arrival)", "SC_Data.Supplier"]
    if supplier:
        pick = [r for r in rows if r["supplierId"] == supplier or r["supplier"].lower() == str(supplier).lower()]
        if not pick:
            pick = [r for r in rows if str(supplier).lower() in r["supplier"].lower()]
        if pick:
            r = pick[0]
            facts["supplier"] = r
            say = "%s delivered %d of %d shipments on time, %s%%." % (r["supplier"], r["onTime"], r["delivered"], r["onTimePct"])
            if r["late"]:
                say += " When late, they were %s days late on average." % r["avgDaysLateWhenLate"]
            if r["runningLate"]:
                say += " %d of their trucks on the road are running late now." % r["runningLate"]
            return result("supplier_performance", {"supplier": r["supplierId"]}, facts, say, [card], sources)
    rated = [r for r in rows if r["delivered"]]
    late_now = sum(r["runningLate"] for r in rows)
    if len(rated) >= 2:
        say = "Least reliable is %s at %s%% on time, then %s at %s%%. Best is %s at %s%%." % (
            rated[0]["supplier"], rated[0]["onTimePct"], rated[1]["supplier"], rated[1]["onTimePct"], rated[-1]["supplier"], rated[-1]["onTimePct"])
    elif rated:
        say = "%s delivered %s%% on time." % (rated[0]["supplier"], rated[0]["onTimePct"])
    else:
        say = "No supplier deliveries have arrived yet."
    if late_now:
        say += " %d trucks on the road are running late." % late_now
    facts["trucksRunningLate"] = late_now
    return result("supplier_performance", {"supplier": None}, facts, say, [card], sources)


# ---------------------------------------------------------------- task 2: next lot

def next_lot(db, cfg, item=None, min_days=None):
    asof = as_of(cfg)
    min_days = int(min_days if min_days not in (None, "") else cfg.get("minShipDays", 21))
    pid, pname = product_lookup(db, item)
    if not pid:
        return result("next_lot", {"item": item, "minDays": min_days}, {"error": "unknown item", "item": item},
                      ("I could not find an item called %s." % item) if item else "Which item? Say it like: next lot of candy canes.", [], ["SC_Data.Product"])
    zones = zone_names(db)
    lz = {i: z for i, z in db("SELECT lz.InventoryId, lz.ZoneId FROM Walkie_Data.LotZone lz, SC_Data.ProductInventory pi WHERE pi.uid = lz.InventoryId AND pi.productId = ?", pid)}
    cutoff = asof + timedelta(days=min_days)
    lots = db("SELECT uid, lotNumber, quantity, quantityReserved, expirationDate FROM SC_Data.ProductInventory "
              "WHERE productId = ? AND siteLocationId = ? ORDER BY CASE WHEN expirationDate IS NULL THEN 1 ELSE 0 END, expirationDate, uid",
              pid, cfg.get("warehouse", "LOC-WARE-001"))
    pick, skipped = None, []
    for uid, lot, qty, reserved, exp in lots:
        free = float(qty or 0) - float(reserved or 0)
        e = _ts(exp)
        row = {"inventoryId": uid, "lotNumber": lot, "available": int(free), "expires": e.strftime("%Y-%m-%d") if e else None,
               "daysLeft": (e - asof).days if e else None, "zone": zones.get(lz.get(uid), lz.get(uid) or "unassigned")}
        if free <= 0:
            row["reason"] = "no stock"
        elif e and e < asof:
            row["reason"] = "expired"
        elif e and e < cutoff:
            row["reason"] = "expires within %d days" % min_days
        if "reason" in row:
            skipped.append(row)
            continue
        pick = row
        break
    facts = {"asOf": cfg.get("asOf"), "item": pid, "itemName": pname, "minShipDays": min_days, "lot": pick,
             "skippedCount": len(skipped), "skipped": skipped[:5]}
    sources = ["SC_Data.ProductInventory (first expiry, first out)", "Walkie_Data.LotZone"]
    if pick is None:
        say = "No lot of %s has %d days of shelf life left. Reorder or substitute." % (pname, min_days)
    else:
        say = "Pack lot %s of %s next: %d available, expires %s, in %s." % (pick["lotNumber"], pname, pick["available"], pick["expires"], pick["zone"])
        if skipped:
            say += " I skipped %d older lot%s (expired, empty or under %d days left)." % (len(skipped), "" if len(skipped) == 1 else "s", min_days)
    card = {"type": "lot", "title": "Next lot: " + (pname or ""), "lot": pick, "skipped": skipped[:5]}
    return result("next_lot", {"item": pid, "minDays": min_days}, facts, say, [card], sources)


def stock(db, cfg, item=None):
    asof = as_of(cfg)
    pid, pname = product_lookup(db, item)
    if not pid:
        return result("stock", {"item": item}, {"error": "unknown item", "item": item},
                      ("I could not find an item called %s." % item) if item else "Which item? Say it like: how many candy canes do we have.")
    cutoff = asof + timedelta(days=int(cfg.get("minShipDays", 21)))
    on_hand = usable = lots = 0
    for qty, exp in db("SELECT quantity, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND siteLocationId = ?", pid, cfg.get("warehouse", "LOC-WARE-001")):
        q = float(qty or 0)
        if q <= 0:
            continue
        lots += 1
        on_hand += q
        e = _ts(exp)
        if e is None or e >= cutoff:
            usable += q
    thr = db("SELECT quantityLowerThreshold FROM SC_Data.InventoryThreshold WHERE productId = ? AND siteLocationId = ?", pid, cfg.get("warehouse", "LOC-WARE-001"))
    low = float(thr[0][0]) if thr and thr[0][0] is not None else None
    inc = db("SELECT SUM(l.quantity), MIN(o.requestedDeliveryDate) FROM SC_Data.PurchaseOrderLine l, SC_Data.PurchaseOrder o "
             "WHERE o.uid = l.purchaseOrderId AND l.productId = ? AND o.shipToLocationId = ? AND o.orderStatus IN ('Open', 'PartialShip')",
             pid, cfg.get("warehouse", "LOC-WARE-001"))
    incoming = float(inc[0][0] or 0) if inc else 0
    first = _ts(inc[0][1]) if inc else None
    facts = {"item": pid, "itemName": pname, "onHand": int(on_hand), "usable": int(usable), "lots": lots,
             "lowerThreshold": int(low) if low is not None else None, "onOrder": int(incoming), "minShipDays": int(cfg.get("minShipDays", 21)),
             "nextDelivery": first.strftime("%Y-%m-%d") if first else None}
    say = "%s: %d on hand in %d lots, %d of them with %d days or more of shelf life." % (pname, on_hand, lots, usable, int(cfg.get("minShipDays", 21)))
    if low is not None:
        say += " That is %s the reorder level of %d." % ("below" if usable < low else "above", low)
    if incoming:
        say += " %d more on open purchase orders, first due %s." % (incoming, facts["nextDelivery"])
    return result("stock", {"item": pid}, facts, say,
                  [{"type": "figures", "title": pname, "items": [["On hand", int(on_hand)], ["Usable 21+ days", int(usable)], ["Reorder level", facts["lowerThreshold"]], ["On order", int(incoming)]]}],
                  ["SC_Data.ProductInventory", "SC_Data.InventoryThreshold", "SC_Data.PurchaseOrderLine"])


# ---------------------------------------------------------------- task 3: humidity

def indoor_rh(outdoor, draft):
    """Indoor humidity per zone: 38% baseline plus the zone's draft share of the outdoor excess."""
    return round(38 + float(draft) * (float(outdoor) - 38), 1)


def humidity(db, cfg, now=None, hours=48):
    now = now or datetime.utcnow().replace(minute=0, second=0, microsecond=0)
    until = now + timedelta(hours=hours)
    weather = db("SELECT HourStart, OutdoorRhPct FROM Walkie_Data.WeatherHour WHERE HourStart >= ? AND HourStart < ? ORDER BY HourStart",
                 now.strftime("%Y-%m-%d %H:%M:%S"), until.strftime("%Y-%m-%d %H:%M:%S"))
    src = db("SELECT TOP 1 Source, FetchedAt FROM Walkie_Data.WeatherHour ORDER BY FetchedAt DESC")
    zones = db("SELECT ZoneId, Name, DraftFactor, RhLimitPct FROM Walkie_Data.Zone ORDER BY ZoneId")
    out = []
    for zid, name, draft, limit in zones:
        over = [(_ts(t), indoor_rh(rh, draft)) for t, rh in weather if indoor_rh(rh, draft) > float(limit)]
        peak = max((indoor_rh(rh, draft) for _, rh in weather), default=None)
        z = {"zoneId": zid, "zone": name, "limitPct": float(limit), "peakPct": peak, "hoursOver": len(over),
             "firstOver": over[0][0].strftime("%Y-%m-%d %H:00") if over else None, "softLots": 0, "softUnits": 0}
        if over:
            for n, u in db("SELECT COUNT(*), SUM(pi.quantity) FROM Walkie_Data.LotZone lz, SC_Data.ProductInventory pi, SC_Data.Product p "
                           "WHERE pi.uid = lz.InventoryId AND p.uid = pi.productId AND lz.ZoneId = ? AND pi.quantity > 0 "
                           "AND p.productCategory IN ('Cookies', 'Chocolate', 'Snacks')", zid):
                z["softLots"], z["softUnits"] = int(n or 0), int(u or 0)
        out.append(z)
    issues = db("SELECT uid, description FROM SC_Data.Issue WHERE source = ? AND issueCategory = 'Humidity' AND status <> 'closed' ORDER BY uid",
                cfg.get("issueSource", "Walkie"))
    peak_out = max((float(rh) for _, rh in weather), default=None)
    facts = {"from": now.strftime("%Y-%m-%d %H:00"), "hours": hours, "weatherRows": len(weather),
             "weatherSource": src[0][0] if src else None, "fetchedAt": str(src[0][1])[:16] if src else None,
             "peakOutdoorPct": peak_out, "zones": out, "openIssues": [{"uid": u, "description": d} for u, d in issues]}
    bad = sorted([z for z in out if z["hoursOver"]], key=lambda z: -z["hoursOver"])
    if not weather:
        say = "I have no humidity forecast for the next %d hours. Check the weather feed." % hours
    elif not bad:
        say = "No zone goes over its humidity limit in the next %d hours. Outdoor peak is %g%%." % (hours, peak_out)
    else:
        z = bad[0]
        when = _hour(_ts(z["firstOver"] + ":00"))
        say = "%s goes over %g%% for %d hours from %s, peaking at %g%%." % (z["zone"], z["limitPct"], z["hoursOver"], when, z["peakPct"])
        if z["softLots"]:
            say += " %d lots of cookies, chocolate or snacks sit there: move them to the centre racks." % z["softLots"]
        if len(bad) > 1:
            say += " %d other zone%s also go%s over." % (len(bad) - 1, "" if len(bad) == 2 else "s", "es" if len(bad) == 2 else "")
    card = {"type": "table", "title": "Humidity, next %d h" % hours, "columns": ["Zone", "Peak", "Limit", "Hours over", "Soft lots"],
            "rows": [[z["zone"], "%s%%" % z["peakPct"] if z["peakPct"] is not None else "-", "%s%%" % z["limitPct"], z["hoursOver"], z["softLots"]] for z in out]}
    return result("humidity", {"hours": hours}, facts, say, [card], ["Walkie_Data.WeatherHour (Open-Meteo)", "Walkie_Data.Zone", "SC_Data.Issue"])


# ---------------------------------------------------------------- task 4: dashboard figures

def late_orders(db, cfg, customer=None):
    asof = as_of(cfg)
    names = {u: n for u, n in db("SELECT uid, name FROM SC_Data.Customer")}
    late, due, by_cust = [], [], {}
    soon = asof + timedelta(days=3)
    for uid, cust, status, committed, value in db(
            "SELECT uid, customerId, orderStatus, committedShipDate, orderValue FROM SC_Data.SalesOrder WHERE orderStatus IN ('Open', 'PartialShip')"):
        c = _ts(committed)
        if c is None:
            continue
        if customer and cust != customer and names.get(cust, "").lower() != str(customer).lower():
            continue
        o = {"orderId": uid, "customer": names.get(cust, cust), "status": status, "committedShip": c.strftime("%Y-%m-%d"), "value": float(value or 0)}
        if c < asof:
            late.append(o)
            by_cust[o["customer"]] = by_cust.get(o["customer"], 0) + 1
        elif c <= soon:
            due.append(o)
    late.sort(key=lambda o: o["committedShip"])
    top = sorted(by_cust.items(), key=lambda kv: -kv[1])[:3]
    facts = {"asOf": cfg.get("asOf"), "lateOrders": len(late), "lateValue": round(sum(o["value"] for o in late), 2),
             "dueNext3Days": len(due), "dueWithinDays": 3, "dueValue": round(sum(o["value"] for o in due), 2),
             "lateByCustomer": [{"customer": k, "orders": v} for k, v in top], "oldest": late[:5]}
    if customer:
        facts["customer"] = customer
    if late:
        say = "%d store orders are past their committed ship date, worth %s." % (len(late), _money(facts["lateValue"]))
        if top:
            say += " Most are for %s (%d)." % (top[0][0], top[0][1])
    else:
        say = "No store orders are past their committed ship date."
    say += " %d more are due to ship in the next 3 days." % len(due)
    card = {"type": "table", "title": "Late store orders", "columns": ["Customer", "Committed ship", "Value"],
            "rows": [[o["customer"], o["committedShip"], _money(o["value"])] for o in late[:8]]}
    return result("late_orders", {"customer": customer}, facts, say, [card], ["SC_Data.SalesOrder (open, committed ship date)"])


def revenue(db, cfg, product=None):
    asof_end = (as_of(cfg) + timedelta(days=1)).strftime("%Y-%m-%d")
    names = {u: n for u, n in db("SELECT uid, name FROM SC_Data.Product")}
    rows = db("SELECT l.productId, SUM(l.value), SUM(l.quantity) FROM SC_Data.SalesOrderLine l, SC_Data.SalesOrder o "
              "WHERE o.uid = l.salesOrderId AND o.orderPlacedDate < ? GROUP BY l.productId", asof_end)
    items = sorted([{"productId": p, "product": names.get(p, p), "revenue": round(float(v or 0), 2), "units": int(q or 0)} for p, v, q in rows],
                   key=lambda r: -r["revenue"])
    total = round(sum(r["revenue"] for r in items), 2)
    for i, r in enumerate(items):
        r["rank"] = i + 1
        r["sharePct"] = _pct(r["revenue"], total)
    facts = {"asOf": cfg.get("asOf"), "totalRevenue": total, "products": items}
    card = {"type": "table", "title": "Revenue by basket (orders placed to %s)" % cfg.get("asOf"), "columns": ["Basket", "Revenue", "Units"],
            "rows": [[r["product"], _money(r["revenue"]), r["units"]] for r in items]}
    if product:
        pid, pname = product_lookup(db, product)
        hit = [r for r in items if r["productId"] == pid]
        if hit:
            r = hit[0]
            facts["product"] = r
            say = "%s brought in %s from %d units, number %d of %d baskets, %s%% of revenue." % (
                r["product"], _money(r["revenue"]), r["units"], r["rank"], len(items), r["sharePct"])
            return result("revenue", {"product": pid}, facts, say, [card], ["SC_Data.SalesOrderLine", "SC_Data.SalesOrder"])
    top = items[:3]
    say = "Revenue so far is %s. Top baskets: %s." % (_money(total), ", ".join("%s %s" % (r["product"], _money(r["revenue"])) for r in top))
    return result("revenue", {"product": None}, facts, say, [card], ["SC_Data.SalesOrderLine", "SC_Data.SalesOrder"])


def expiring(db, cfg):
    asof = as_of(cfg)
    days = int(cfg.get("minShipDays", 21))
    cutoff = asof + timedelta(days=days)
    names = {u: n for u, n in db("SELECT uid, name FROM SC_Data.Product")}
    total = soon_q = expired_q = 0
    soon = []
    for uid, pid, lot, qty, exp in db("SELECT uid, productId, lotNumber, quantity, expirationDate FROM SC_Data.ProductInventory WHERE siteLocationId = ? AND quantity > 0",
                                      cfg.get("warehouse", "LOC-WARE-001")):
        q = float(qty or 0)
        total += q
        e = _ts(exp)
        if e is None:
            continue
        if e < asof:
            expired_q += q
        elif e < cutoff:
            soon_q += q
            soon.append({"lotNumber": lot, "item": names.get(pid, pid), "units": int(q), "expires": e.strftime("%Y-%m-%d"), "daysLeft": (e - asof).days})
    soon.sort(key=lambda r: r["expires"])
    facts = {"asOf": cfg.get("asOf"), "windowDays": days, "unitsOnHand": int(total), "unitsExpiringSoon": int(soon_q),
             "expiringPct": _pct(soon_q, total), "unitsExpired": int(expired_q), "expiredPct": _pct(expired_q, total), "lots": soon[:8]}
    say = "%s%% of stock, %d units, expires within %d days." % (facts["expiringPct"], soon_q, days)
    if expired_q:
        say += " %d units are already past date: pull them." % expired_q
    if soon:
        say += " First to go: %s lot %s on %s." % (soon[0]["item"], soon[0]["lotNumber"], soon[0]["expires"])
    card = {"type": "table", "title": "Expiring within %d days" % days, "columns": ["Item", "Lot", "Units", "Expires"],
            "rows": [[r["item"], r["lotNumber"], r["units"], r["expires"]] for r in soon[:8]]}
    return result("expiring", {"days": days}, facts, say, [card], ["SC_Data.ProductInventory (expirationDate)"])


def briefing(db, cfg, now=None):
    """Sam's Monday morning in four sentences: the dashboard, spoken."""
    exp = expiring(db, cfg)["facts"]
    late = late_orders(db, cfg)["facts"]
    sup = supplier_performance(db, cfg)["facts"]
    hum = humidity(db, cfg, now=now)
    rev = revenue(db, cfg)["facts"]
    worst = sup["suppliers"][0]
    hf = hum["facts"]
    damp = sorted([z for z in hf["zones"] if z["hoursOver"]], key=lambda z: -z["hoursOver"])
    facts = {"asOf": cfg.get("asOf"),
             "expiringPct": exp["expiringPct"], "expiringWindowDays": exp["windowDays"], "unitsExpiringSoon": exp["unitsExpiringSoon"], "unitsExpired": exp["unitsExpired"],
             "dueWithinDays": 3, "forecastHours": 48,
             "lateOrders": late["lateOrders"], "lateValue": late["lateValue"], "dueNext3Days": late["dueNext3Days"],
             "worstSupplier": worst["supplier"], "worstOnTimePct": worst["onTimePct"], "overallOnTimePct": sup["overallOnTimePct"],
             "trucksRunningLate": sup.get("trucksRunningLate", 0),
             "dampZones": [{"zone": z["zone"], "hoursOver": z["hoursOver"], "firstOver": z["firstOver"], "softLots": z["softLots"]} for z in damp],
             "topBasket": rev["products"][0]["product"] if rev["products"] else None,
             "topBasketRevenue": rev["products"][0]["revenue"] if rev["products"] else None, "totalRevenue": rev["totalRevenue"]}
    parts = ["Good morning Sam."]
    parts.append("%d store orders are late and %d more ship in the next 3 days." % (late["lateOrders"], late["dueNext3Days"]))
    parts.append("%s is the least reliable supplier at %s%% on time; %d trucks are running late." % (worst["supplier"], worst["onTimePct"], facts["trucksRunningLate"]))
    parts.append("%s%% of stock expires within %d days." % (exp["expiringPct"], exp["windowDays"]))
    if damp:
        z = damp[0]
        parts.append("Damp air: %s goes over its limit for %d hours, move %d soft lots." % (z["zone"], z["hoursOver"], z["softLots"]))
    else:
        parts.append("No damp spell in the next 48 hours.")
    figures = [["Late store orders", late["lateOrders"]], ["Ship in next 3 days", late["dueNext3Days"]],
               ["Expiring within 21 days", "%s%%" % exp["expiringPct"]], ["Supplier on time", "%s%%" % sup["overallOnTimePct"]],
               ["Trucks running late", facts["trucksRunningLate"]], ["Revenue to date", _money(rev["totalRevenue"])]]
    cards = [{"type": "figures", "title": "Monday morning, as of " + str(cfg.get("asOf")), "items": figures}] + hum["cards"]
    return result("briefing", {}, facts, " ".join(parts), cards,
                  ["SC_Data.SalesOrder", "SC_Data.SupplyShipment", "SC_Data.ProductInventory", "Walkie_Data.WeatherHour", "SC_Data.SalesOrderLine"])


def handbook(passages, question=""):
    """Answer a how-to question from the warehouse handbook passages Vector Search found."""
    use = [p for p in passages if p.get("kind") == "handbook"][:2]
    if not use:
        return result("handbook", {}, {"passages": []}, "The handbook has nothing on that. Ask the shift lead.")
    first = use[0]
    text = first["text"].strip()
    say = text if len(text) <= 260 else text[:260].rsplit(". ", 1)[0] + "."
    facts = {"passages": [{"ref": p["ref"], "title": p["title"], "text": p["text"], "score": p.get("score")} for p in use]}
    return result("handbook", {"question": question}, facts, say,
                  [{"type": "passages", "title": "From the warehouse handbook", "items": [[p["title"], p["text"]] for p in use]}],
                  ["Walkie_Data.Passage (handbook) via IRIS Vector Search"])


def raise_issue(note, subject=None):
    """Proposes an SCO issue; the page asks Sam to confirm before it is created."""
    facts = {"note": note, "subject": subject, "needsConfirmation": True}
    return result("raise_issue", {"note": note, "subject": subject}, facts,
                  "I can log this as an issue in Supply Chain Orchestrator. Tap confirm to create it.",
                  [{"type": "confirm", "title": "New SCO issue", "note": note, "subject": subject}], ["SC_Data.Issue"])


TOOLS = ["briefing", "supplier_performance", "next_lot", "stock", "humidity", "late_orders", "revenue", "expiring", "handbook", "raise_issue"]


def run(db, cfg, tool, args, passages=None, question="", now=None):
    args = args or {}
    if tool == "briefing":
        return briefing(db, cfg, now=now)
    if tool == "supplier_performance":
        return supplier_performance(db, cfg, args.get("supplier"))
    if tool == "next_lot":
        return next_lot(db, cfg, args.get("item"), args.get("min_days"))
    if tool == "stock":
        return stock(db, cfg, args.get("item"))
    if tool == "humidity":
        return humidity(db, cfg, now=now)
    if tool == "late_orders":
        return late_orders(db, cfg, args.get("customer"))
    if tool == "revenue":
        return revenue(db, cfg, args.get("item"))
    if tool == "expiring":
        return expiring(db, cfg)
    if tool == "handbook":
        return handbook(passages or [], question)
    if tool == "raise_issue":
        return raise_issue(args.get("note") or question, args.get("item") or args.get("supplier"))
    return result(tool, args, {"error": "unknown tool"}, "I do not know how to do that yet.")
