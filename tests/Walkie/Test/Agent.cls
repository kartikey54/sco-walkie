/// One question through the production: the answer, the summary row and the trace.
Class Walkie.Test.Agent Extends %UnitTest.TestCase
{

Method TestOfflineAnswerAndTrace()
{
    set sc = ##class(Walkie.Service.Ask).Ask("Which lot of candy canes should I pack next?", "text", "offline", .a)
    do $$$AssertStatusOK(sc, "asked through Walkie.Ask")
    quit:'sc
    do $$$AssertEquals(a.Tool, "next_lot", "tool next_lot")
    do $$$AssertTrue(a.ArgsJson [ "PART001", "item PART001 ("_a.ArgsJson_")")
    do $$$AssertEquals(a.AnswerSource, "tool", "offline: the tool's own sentence")
    set t = ##class(Walkie.Trace).Session(a.SessionId)
    set targets = "", it = t.spans.%GetIterator()
    while it.%GetNext(, .s) { set targets = targets_","_s.target }
    do $$$AssertTrue(targets [ "Walkie.Retriever", "trace has the retrieval step")
    do $$$AssertTrue(targets [ "Walkie.Tools", "trace has the tool step")
    do $$$AssertTrue(targets '[ "Walkie.LLM", "offline: no model call")
    do $$$AssertEquals(t.turn.question, "Which lot of candy canes should I pack next?", "turn row linked to the session")
}

/// With the model forced: if it is reachable it words the answer (checked); if not, Sam still gets the tool's answer.
Method TestModelOrFallback()
{
    set llm = ##class(Walkie.Setup.Production).LLMSettings()
    set up = {}.%FromJSON(##class(Walkie.Py).Ping(llm.url, llm.provider)).ok
    set sc = ##class(Walkie.Service.Ask).Ask("How many store orders are late?", "text", "model", .a)
    do $$$AssertStatusOK(sc, "asked")
    quit:'sc
    do $$$AssertEquals(a.Tool, "late_orders", "tool late_orders")
    do $$$AssertTrue(a.Text '= "", "Sam gets an answer")
    set turn = ##class(Walkie.Data.Turn).%OpenId(a.TurnId)
    if 'up {
        do $$$AssertEquals(a.AnswerSource, "tool", "model unreachable: tool's sentence")
        do $$$AssertTrue(turn.PlanNotes [ "model unavailable", "the trace says why")
    } else {
        do $$$AssertTrue(turn.LLMCalls >= 1, "model was called ("_turn.LLMCalls_")")
        do $$$AssertTrue(turn.Grounded || (a.AnswerSource = "tool"), "an ungrounded model answer never reaches Sam")
    }
}

Method TestGuard()
{
    set facts = {"lateOrders": 93, "lot": {"lotNumber": "LOT-179458B8"}}.%ToJSON()
    do $$$AssertTrue({}.%FromJSON(##class(Walkie.Py).Check("93 orders are late; pack LOT-179458B8.", facts, "")).grounded, "true numbers pass")
    do $$$AssertNotTrue({}.%FromJSON(##class(Walkie.Py).Check("97 orders are late.", facts, "")).grounded, "an invented number fails")
    do $$$AssertNotTrue({}.%FromJSON(##class(Walkie.Py).Check("Pack LOT-00000000.", facts, "")).grounded, "an invented lot fails")
}

Method TestVoiceIssue()
{
    set r = ##class(Walkie.Issues).FromVoice("Dock door 3 seal is broken (unit test)", "", "")
    do $$$AssertEquals(r.action, "created", "issue created in SCO")
    &sql(SELECT source, issueCategory INTO :src, :cat FROM SC_Data.Issue WHERE uid = :r.uid)
    do $$$AssertEquals(src_"/"_cat, "Walkie/Floor report", "source and category")
    &sql(DELETE FROM SC_Data.Issue WHERE uid = :r.uid)
}

}
