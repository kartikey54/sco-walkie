/// Contest task 3: humidity alerts.
///   Ingest  hourly outdoor humidity for the warehouse coordinates (SC_Data.Location) from
///           Open-Meteo, no API key; offline, the recorded fixture is replayed from this hour
///   Model   indoor RH per zone = 38 + DraftFactor x (outdoor - 38) -> Walkie_Data.ZoneHour
///   Alert   one SCO issue per zone and day when a zone goes over its limit in the next 48 h,
///           naming the cookie, chocolate and snack lots stored there
///   KPI     WalkieDampZoneHours (cube WalkieZoneHumidity)
/// Runs every hour from the Walkie.Weather service in the SCO production.
Class Walkie.Humidity
{

ClassMethod Refresh(live As %Boolean = 1) As %DynamicObject
{
    set out = {"weather": ({}.%FromJSON(..Ingest(live)))}
    set out.zoneHours = ..ModelZones()
    set out.issues = ..RaiseIssues()
    set sc = ##class(%DeepSee.Utils).%BuildCube("WalkieZoneHumidity", 0, 0)
    set out.cube = $select(sc: "ok", 1: $system.Status.GetErrorText(sc))
    set ^Walkie("weatherRefreshed") = $zdatetime($ztimestamp, 3, 1, 0)
    quit out
}

ClassMethod Ingest(live As %Boolean = 1) As %String [ Language = python ]
{
import csv, json, os, urllib.request, iris
from datetime import datetime, timedelta
cfg = iris.cls("Walkie.Config")
wh = cfg._GetParameter("WAREHOUSE")
lat = lon = None
for la, lo, coords in iris.sql.exec("SELECT latitude, longitude, coordinates FROM SC_Data.Location WHERE uid = ?", wh):
    lat, lon = la, lo
    if (not lat or not lon) and coords and "," in coords:
        lat, lon = [c.strip() for c in coords.split(",")[:2]]
if not lat:
    lat, lon = "40.264070", "-76.795410"
now = datetime.utcnow().replace(minute=0, second=0, microsecond=0)
stamp = now.strftime("%Y-%m-%d %H:%M:%S")
rows, source, err = [], "open-meteo", ""
if live:
    url = ("https://api.open-meteo.com/v1/forecast?latitude=%s&longitude=%s&hourly=relative_humidity_2m,temperature_2m,precipitation"
           "&past_days=1&forecast_days=3&timezone=GMT") % (lat, lon)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "sco-walkie/1.0"})
        with urllib.request.urlopen(req, timeout=20) as r:
            h = json.loads(r.read().decode())["hourly"]
        for t, rh, tc, pr in zip(h["time"], h["relative_humidity_2m"], h["temperature_2m"], h["precipitation"]):
            if rh is not None:
                rows.append((t.replace("T", " ") + ":00", rh, tc, pr))
    except Exception as e:
        err = str(e)[:200]
if not rows:
    # offline: replay the recorded winter storm (own dataset) starting at this hour
    source = "fixture"
    path = os.path.join(cfg.AppDir(), "data", "walkie", "weather-fixture.csv")
    with open(path, newline="") as f:
        for i, r in enumerate(csv.DictReader(f)):
            t = (now + timedelta(hours=i - 24)).strftime("%Y-%m-%d %H:%M:%S")
            rows.append((t, float(r["rh"]), float(r["tempC"]), float(r["precipMm"] or 0)))
try:
    iris.sql.exec("DELETE FROM Walkie_Data.WeatherHour")
except Exception as exc:  # SQLCODE 100 (nothing to delete) comes back as an empty error
    if str(exc).strip():
        raise
ins = iris.sql.prepare("INSERT INTO Walkie_Data.WeatherHour (HourStart, OutdoorRhPct, TempC, PrecipMm, Source, FetchedAt) VALUES (?, ?, ?, ?, ?, ?)")
for t, rh, tc, pr in rows:
    ins.execute(t, rh, tc if tc is not None else 0, pr if pr is not None else 0, source, stamp)
return json.dumps({"source": source, "rows": len(rows), "error": err, "latitude": str(lat), "longitude": str(lon)})
}

/// Rebuild Walkie_Data.ZoneHour from the weather rows.
ClassMethod ModelZones() As %Integer
{
    &sql(DELETE FROM Walkie_Data.ZoneHour)
    set now = $extract($zdatetime($ztimestamp, 3, 1, 0), 1, 13)_":00:00", until = $system.SQL.Functions.DATEADD("hh", 48, now)
    set n = 0
    set zs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ZoneId, Name, DraftFactor, RhLimitPct FROM Walkie_Data.Zone")
    while zs.%Next() {
        set ws = ##class(%SQL.Statement).%ExecDirect(, "SELECT HourStart, OutdoorRhPct FROM Walkie_Data.WeatherHour ORDER BY HourStart")
        while ws.%Next() {
            set z = ##class(Walkie.Data.ZoneHour).%New()
            set z.ZoneId = zs.ZoneId, z.ZoneName = zs.Name, z.HourStart = ws.HourStart, z.LimitPct = zs.RhLimitPct
            set z.IndoorRhPct = $normalize(38 + (zs.DraftFactor * (ws.OutdoorRhPct - 38)), 1)
            set z.Over = (z.IndoorRhPct > zs.RhLimitPct)
            // string compare of ODBC timestamps: ] means "sorts after"
            set z.Over48h = z.Over && ((ws.HourStart = now) || (ws.HourStart ] now)) && (until ] ws.HourStart)
            do z.%Save()
            set n = n + 1
        }
    }
    quit n
}

/// One SCO issue per zone and day for zones over their limit in the next 48 h. Idempotent;
/// a closed issue stays closed.
ClassMethod RaiseIssues() As %DynamicArray
{
    set out = []
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ZoneId, MAX(ZoneName) AS ZoneName, COUNT(*) AS hours, MIN(HourStart) AS firstHour, MAX(IndoorRhPct) AS peak, MAX(LimitPct) AS lim FROM Walkie_Data.ZoneHour WHERE Over48h = 1 GROUP BY ZoneId")
    while rs.%Next() {
        set lots = 0, units = 0, first = ""
        set c = ##class(%SQL.Statement).%ExecDirect(, "SELECT pi.uid, pi.lotNumber, pi.quantity FROM Walkie_Data.LotZone lz, SC_Data.ProductInventory pi, SC_Data.Product p WHERE pi.uid = lz.InventoryId AND p.uid = pi.productId AND lz.ZoneId = ? AND pi.quantity > 0 AND p.productCategory IN ('Cookies', 'Chocolate', 'Snacks') ORDER BY pi.quantity DESC", rs.ZoneId)
        while c.%Next() { set lots = lots + 1, units = units + c.quantity set:first="" first = c.uid }
        set day = $translate($piece(rs.firstHour, " "), "-")
        set uid = "WK-DAMP-"_rs.ZoneId_"-"_day
        set desc = rs.ZoneName_": RH up to "_rs.peak_"% (limit "_rs.lim_"%) for "_rs.hours_" h from "_$extract(rs.firstHour, 1, 16)_" UTC; "_lots_" soft lots"
        set data = {"zone": (rs.ZoneId), "hoursOver": (+rs.hours), "firstHour": (rs.firstHour), "peakPct": (+rs.peak), "limitPct": (+rs.lim), "softLots": (lots), "softUnits": (units),
                    "action": "Move cookies, chocolate and snacks to Aisle B centre racks; keep dock doors shut; dehumidifier on (handbook damp-weather)."}
        do out.%Push(##class(Walkie.Issues).Upsert(uid, "Humidity", desc, $select(first'="": "ProductInventory", 1: "Location"), $select(first'="": first, 1: ##class(Walkie.Config).#WAREHOUSE), rs.ZoneId, $select(rs.hours >= 12: 1, rs.hours >= 4: 2, 1: 3), 1, data))
    }
    quit out
}

}
