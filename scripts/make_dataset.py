"""Builds the Walkie own dataset (data/walkie/) that is generated rather than written by hand.

  zones.csv           warehouse zones: draft factor and humidity limit
  lotZones.csv        which zone every inventory lot of the contest snapshot sits in
  weather-fixture.csv 96 recorded hours of a real December storm at the warehouse coordinates
                      (Open-Meteo historical weather API, CC BY 4.0), replayed when offline

Usage: python3 scripts/make_dataset.py <contest dataset dir>   (productInventory.csv, products.csv)
The handbook, intent examples, spoken aliases and the evaluation questions are hand-written.
"""
import csv
import hashlib
import json
import os
import sys
import urllib.request

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "walkie")

ZONES = [
    ("Z-DOCK", "Receiving dock (doors 1-4)", 0.70, 70),
    ("Z-A", "Aisle A, north wall", 0.55, 65),
    ("Z-B", "Aisle B, centre racks", 0.30, 60),
    ("Z-C", "Aisle C, chocolate bay", 0.20, 55),
    ("Z-PACK", "Packing line", 0.40, 62),
]

# where each category usually sits: (zone, weight)
PLACEMENT = {
    "Cookies": [("Z-DOCK", 3), ("Z-A", 4), ("Z-B", 2), ("Z-PACK", 1)],
    "Chocolate": [("Z-C", 7), ("Z-A", 2), ("Z-DOCK", 1)],
    "Snacks": [("Z-A", 5), ("Z-DOCK", 2), ("Z-B", 3)],
    "Candy": [("Z-B", 6), ("Z-PACK", 2), ("Z-A", 2)],
    "Nuts": [("Z-B", 8), ("Z-PACK", 2)],
    "Beverage": [("Z-B", 10)],
    "Packaging": [("Z-PACK", 6), ("Z-DOCK", 4)],
}


def pick(uid, options):
    h = int(hashlib.md5(uid.encode()).hexdigest()[:8], 16)
    total = sum(w for _, w in options)
    x = h % total
    for zone, w in options:
        if x < w:
            return zone
        x -= w
    return options[-1][0]


def main(src):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "zones.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["ZoneId", "Name", "DraftFactor", "RhLimitPct"])
        w.writerows(ZONES)
    cats = {r["ID"]: r["Category"] for r in csv.DictReader(open(os.path.join(src, "products.csv"), encoding="utf-8-sig"))}
    rows = []
    for r in csv.DictReader(open(os.path.join(src, "productInventory.csv"), encoding="utf-8-sig")):
        rows.append([r["id"], r["ProductId"], pick(r["id"], PLACEMENT.get(cats.get(r["ProductId"]), [("Z-B", 1)]))])
    with open(os.path.join(OUT, "lotZones.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["InventoryId", "ProductId", "ZoneId"])
        w.writerows(rows)
    url = ("https://archive-api.open-meteo.com/v1/archive?latitude=40.26407&longitude=-76.79541"
           "&start_date=2025-12-08&end_date=2025-12-11&hourly=relative_humidity_2m,temperature_2m,precipitation&timezone=GMT")
    h = json.loads(urllib.request.urlopen(url, timeout=30).read().decode())["hourly"]
    with open(os.path.join(OUT, "weather-fixture.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["time", "rh", "tempC", "precipMm"])
        for row in zip(h["time"], h["relative_humidity_2m"], h["temperature_2m"], h["precipitation"]):
            w.writerow(row)
    print("zones", len(ZONES), "lots", len(rows), "weather hours", len(h["time"]))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "dataset")
