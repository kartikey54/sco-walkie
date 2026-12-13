/// Walkie REST API, web application /walkie/api
Class Walkie.API.REST Extends %CSP.REST
{

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

Parameter HandleCorsRequest = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
  <Route Url="/status" Method="GET" Call="Status"/>
  <Route Url="/ask" Method="POST" Call="Ask"/>
  <Route Url="/dashboard" Method="GET" Call="Dashboard"/>
  <Route Url="/lots/next" Method="GET" Call="NextLot"/>
  <Route Url="/traces" Method="GET" Call="Traces"/>
  <Route Url="/trace/:session" Method="GET" Call="Trace"/>
  <Route Url="/feedback" Method="POST" Call="Feedback"/>
  <Route Url="/issue" Method="POST" Call="Issue"/>
  <Route Url="/issues" Method="GET" Call="Issues"/>
  <Route Url="/humidity/refresh" Method="POST" Call="RefreshHumidity"/>
</Routes>
}

/// Every POST must carry the header "X-Walkie: 1" (the page sends it). A plain HTML form or a
/// cross-site text/plain POST cannot set a custom header, so other sites cannot drive it.
ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
    if (pMethod = "POST") && (%request.GetCgiEnv("HTTP_X_WALKIE") = "") {
        set pContinue = 0
        set %response.Status = "403 Forbidden"
        set %response.ContentType = "application/json"
        write {"error": "POST requests need the header X-Walkie: 1"}.%ToJSON()
    }
    quit $$$OK
}

/// Is everything up? Embedder, model endpoint, production, data.
ClassMethod Status() As %Status
{
    set o = {"app": "walkie", "asOf": (##class(Walkie.Config).AsOf()), "embedder": (##class(Walkie.Py).Embedder())}
    &sql(SELECT COUNT(*) INTO :n FROM Walkie_Data.Passage)
    set o.passages = +n
    &sql(SELECT COUNT(*) INTO :lots FROM SC_Data.ProductInventory)
    set o.inventoryLots = +lots
    do o.%Set("productionRunning", ##class(Ens.Director).IsProductionRunning(), "boolean")
    set llm = ##class(Walkie.Setup.Production).LLMSettings()
    set o.llm = llm
    set p = {}.%FromJSON(##class(Walkie.Py).Ping(llm.url, llm.provider))
    do o.llm.%Set("reachable", p.ok, "boolean")
    if p.ok && $isobject(p.detail) {
        set have = 0, it = p.detail.%GetIterator()
        while it.%GetNext(, .m) { set:($piece(m, ":")=$piece(llm.model, ":"))&&(($piece(m, ":", 2)=$piece(llm.model, ":", 2))||($piece(llm.model, ":", 2)="")) have = 1 }
        do o.llm.%Set("modelReady", have, "boolean")
    } else {
        do o.llm.%Set("modelReady", 0, "boolean")
        set o.llm.detail = p.detail
    }
    set o.weatherRefreshed = $get(^Walkie("weatherRefreshed"))
    write o.%ToJSON()
    quit $$$OK
}

/// Body: {"question": "...", "channel": "voice"|"text", "planner": ""|"auto"|"model"|"router"|"offline"}
ClassMethod Ask() As %Status
{
    set body = ..Body()
    set q = $zstrip(body.question, "<>W")
    if q = "" { set %response.Status = "400 Bad Request" write {"error": "question is empty"}.%ToJSON() quit $$$OK }
    set planner = body.planner
    if (planner '= "") && '$listfind($listbuild("auto", "model", "router", "offline"), planner) { set planner = "" }
    set sc = ##class(Walkie.Service.Ask).Ask(q, $select(body.channel="voice": "voice", 1: "text"), planner, .answer)
    if 'sc || '$isobject(answer) {
        set %response.Status = "500 Internal Server Error"
        write {"error": ($system.Status.GetErrorText(sc))}.%ToJSON()
        quit $$$OK
    }
    set o = ##class(Walkie.Trace).TurnJson(answer.TurnId)
    set o.visualTrace = "/csp/"_$zconvert($namespace, "L")_"/EnsPortal.VisualTrace.zen?SESSIONID="_answer.SessionId
    do ..WriteLong(o.%ToJSON())
    quit $$$OK
}

/// The phone's "Today" screen without asking anything: the briefing tool's figures and cards.
ClassMethod Dashboard() As %Status
{
    set r = {}.%FromJSON(##class(Walkie.Py).RunTool("briefing", "{}", "", "[]"))
    set r.issues = ##class(Walkie.Issues).List()
    do ..WriteLong(r.%ToJSON())
    quit $$$OK
}

/// Task 2: GET /lots/next?item=PART003&minDays=21. item may be an id, a name, or how Sam says
/// it ("candy canes"): IRIS Vector Search resolves it.
ClassMethod NextLot() As %Status
{
    set item = $zstrip($get(%request.Data("item", 1)), "<>W")
    set minDays = $get(%request.Data("minDays", 1))
    if item = "" { set %response.Status = "400 Bad Request" write {"error": "item is required, e.g. ?item=PART003 or ?item=candy canes"}.%ToJSON() quit $$$OK }
    set resolved = item, how = "id or name"
    &sql(SELECT uid INTO :pid FROM SC_Data.Product WHERE uid = :item OR name = :item)
    if SQLCODE '= 0 {
        set hits = {}.%FromJSON(##class(Walkie.Py).Retrieve(item)).hits
        set best = "", score = 0, it = hits.%GetIterator()
        while it.%GetNext(, .h) { if (h.kind = "product") && (h.score > score) { set best = h.ref, score = h.score } }
        if best = "" { set %response.Status = "404 Not Found" write {"error": ("unknown item "_item)}.%ToJSON() quit $$$OK }
        set resolved = best, how = "vector search ("_$fnumber(score, "", 3)_")"
    }
    set r = {}.%FromJSON(##class(Walkie.Py).RunTool("next_lot", {"item": (resolved), "min_days": ($select(minDays'="": +minDays, 1: ""))}.%ToJSON(), "", "[]"))
    set out = r.facts, out.say = r.say, out.resolvedBy = how, out.asked = item
    write out.%ToJSON()
    quit $$$OK
}

ClassMethod Traces() As %Status
{
    set limit = +$get(%request.Data("limit", 1), 30)
    set:(limit<1)||(limit>200) limit = 30
    do ..WriteLong(##class(Walkie.Trace).Recent(limit).%ToJSON())
    quit $$$OK
}

ClassMethod Trace(session As %String) As %Status
{
    if session '? 1.N { set %response.Status = "400 Bad Request" write {"error": "session must be a number"}.%ToJSON() quit $$$OK }
    do ..WriteLong(##class(Walkie.Trace).Session(session).%ToJSON())
    quit $$$OK
}

/// Body: {"turnId": 12, "score": 1|-1|0}
ClassMethod Feedback() As %Status
{
    set body = ..Body()
    set t = ##class(Walkie.Data.Turn).%OpenId(+body.turnId)
    if '$isobject(t) { set %response.Status = "404 Not Found" write {"error": "no such turn"}.%ToJSON() quit $$$OK }
    set t.Feedback = $case(+body.score, 1: 1, -1: -1, : 0)
    set sc = t.%Save()
    write {"ok": (+sc), "turnId": (+body.turnId), "feedback": (t.Feedback)}.%ToJSON()
    quit $$$OK
}

/// Body: {"note": "...", "turnId": 12, "subject": "PART003"} -> SCO issue (after Sam confirms on the page)
ClassMethod Issue() As %Status
{
    set body = ..Body()
    write ##class(Walkie.Issues).FromVoice($extract(body.note, 1, 400), body.turnId, body.subject).%ToJSON()
    quit $$$OK
}

ClassMethod Issues() As %Status
{
    do ..WriteLong(##class(Walkie.Issues).List().%ToJSON())
    quit $$$OK
}

ClassMethod RefreshHumidity() As %Status
{
    do ..WriteLong(##class(Walkie.Humidity).Refresh(1).%ToJSON())
    quit $$$OK
}

ClassMethod Body() As %DynamicObject
{
    try {
        set body = {}.%FromJSON(%request.Content)
    } catch {
        set body = {}
    }
    quit $select($isobject($get(body)): body, 1: {})
}

/// Write a JSON string that may be longer than one write.
ClassMethod WriteLong(s As %String)
{
    for i = 1:30000:$length(s) { write $extract(s, i, i + 29999) }
}

}
