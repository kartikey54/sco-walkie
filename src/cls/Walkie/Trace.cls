/// Reads a Walkie trace back out of the Interoperability message store: every request and
/// response in the session (Ens.MessageHeader) with its body's summary, paired into spans.
/// This is the "IRIS Interoperability as the traceability tool for a GenAI pipeline" idea:
/// the same data the Visual Trace shows, as JSON, queryable with SQL, purged with the
/// production's own message purge.
Class Walkie.Trace
{

/// {session, turn, spans:[{step, target, purpose, startMs, ms, request, response, error}], visualTrace}
ClassMethod Session(sessionId As %Integer) As %DynamicObject
{
    set out = {"session": (+sessionId), "spans": []}
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, TimeCreated, SourceConfigName, TargetConfigName, MessageBodyClassName, MessageBodyId, Type, CorrespondingMessageId, IsError FROM Ens.MessageHeader WHERE SessionId = ? ORDER BY ID", sessionId)
    set t0 = ""
    kill req
    while rs.%Next() {
        set t = ..Ms(rs.TimeCreated)
        set:t0="" t0 = t
        set body = ..Body(rs.MessageBodyClassName, rs.MessageBodyId)
        if rs.Type = 1 {
            set span = {"id": (rs.ID), "from": (rs.SourceConfigName), "target": (rs.TargetConfigName), "message": (rs.MessageBodyClassName),
                        "startMs": (t - t0), "ms": null, "request": (body), "response": null}
            set:rs.MessageBodyClassName="Walkie.Msg.LLMRequest" span.purpose = body.purpose
            set req(rs.ID) = out.spans.%Size()
            do out.spans.%Push(span)
        } else {
            set i = $get(req(+rs.CorrespondingMessageId))
            if i '= "" {
                set span = out.spans.%Get(i)
                set span.ms = t - t0 - span.startMs
                set span.response = body
                set:rs.IsError span.error = 1
            }
        }
    }
    set id = ""
    &sql(SELECT ID INTO :id FROM Walkie_Data.Turn WHERE SessionId = :sessionId)
    if SQLCODE = 0 { set out.turn = ..TurnJson(id) }
    set out.visualTrace = "/csp/"_$zconvert($namespace, "L")_"/EnsPortal.VisualTrace.zen?SESSIONID="_(+sessionId)
    quit out
}

ClassMethod Body(cls As %String, id As %String) As %DynamicObject
{
    quit:(cls="")||(id="") {}
    try {
        set o = $classmethod(cls, "%OpenId", id)
        if '$isobject(o) { return {} }
        if $system.CLS.IsMthd(o, "Summary") { return o.Summary() }
        return {"class": (cls)}
    } catch {
        return {"class": (cls)}
    }
    quit {}
}

/// ODBC timestamp with fractional seconds -> milliseconds since 1840
ClassMethod Ms(ts As %String) As %Integer
{
    set h = $zdatetimeh(ts, 3, , , , , , , , , "")
    quit:h="" 0
    quit ($piece(h, ",") * 86400 + $piece(h, ",", 2)) * 1000 \ 1
}

ClassMethod TurnJson(id As %Integer) As %DynamicObject
{
    set t = ##class(Walkie.Data.Turn).%OpenId(id)
    quit:'$isobject(t) {}
    set o = {"id": (id), "session": (t.SessionId), "asked": (t.Asked), "question": (t.Question), "channel": (t.Channel), "tool": (t.Tool),
             "planSource": (t.PlanSource), "planNotes": (t.PlanNotes), "routerConfidence": (t.RouterConfidence),
             "answer": (t.Answer), "answerSource": (t.AnswerSource), "grounded": (''t.Grounded), "unsupported": (t.Unsupported),
             "embedder": (t.Embedder), "model": (t.Model), "llmCalls": (t.LLMCalls), "promptTokens": (t.PromptTokens), "completionTokens": (t.CompletionTokens),
             "retrieveMs": (t.RetrieveMs), "planMs": (t.PlanMs), "toolMs": (t.ToolMs), "answerMs": (t.AnswerMs), "totalMs": (t.TotalMs),
             "feedback": (t.Feedback), "error": (t.Error)}
    try { set o.args = {}.%FromJSON(t.ArgsJson) } catch { set o.args = {} }
    try {
        set c = {}.%FromJSON(t.CardsJson)
        set o.cards = c.cards, o.sources = c.sources
    } catch { set o.cards = [], o.sources = [] }
    quit o
}

/// Latest turns and the numbers an LLM-ops view needs.
ClassMethod Recent(limit As %Integer = 30) As %DynamicObject
{
    set out = {"turns": [], "stats": {}}
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP ? ID, SessionId, Asked, Question, Tool, PlanSource, AnswerSource, Grounded, TotalMs, PromptTokens, CompletionTokens, Feedback, Model FROM Walkie_Data.Turn ORDER BY ID DESC", limit)
    while rs.%Next() {
        do out.turns.%Push({"id": (rs.ID), "session": (rs.SessionId), "asked": (rs.Asked), "question": (rs.Question), "tool": (rs.Tool),
            "planSource": (rs.PlanSource), "answerSource": (rs.AnswerSource), "grounded": (''rs.Grounded), "totalMs": (rs.TotalMs),
            "tokens": (rs.PromptTokens + rs.CompletionTokens), "feedback": (rs.Feedback), "model": (rs.Model)})
    }
    set s = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n, AVG(TotalMs) AS avgMs, MAX(TotalMs) AS maxMs, SUM(PromptTokens) AS pt, SUM(CompletionTokens) AS ct, SUM(CASE WHEN Grounded = 1 THEN 1 ELSE 0 END) AS g, SUM(CASE WHEN AnswerSource = 'model' THEN 1 ELSE 0 END) AS m, SUM(CASE WHEN PlanSource = 'model' THEN 1 ELSE 0 END) AS pm, SUM(CASE WHEN Feedback = 1 THEN 1 ELSE 0 END) AS up, SUM(CASE WHEN Feedback = -1 THEN 1 ELSE 0 END) AS down FROM Walkie_Data.Turn")
    if s.%Next() && s.n {
        set out.stats = {"turns": (+s.n), "avgSeconds": ($fnumber(s.avgMs / 1000, "", 1)), "maxSeconds": ($fnumber(s.maxMs / 1000, "", 1)),
            "promptTokens": (+s.pt), "completionTokens": (+s.ct), "groundedPct": ($fnumber(s.g / s.n * 100, "", 1)),
            "modelAnswerPct": ($fnumber(s.m / s.n * 100, "", 1)), "modelPlanPct": ($fnumber(s.pm / s.n * 100, "", 1)), "thumbsUp": (+s.up), "thumbsDown": (+s.down)}
    }
    quit out
}

}
