/// The assistant, as an Interoperability business process. One question = one session:
///   1 Walkie.Retriever  IRIS Vector Search: intents, entities, handbook passages
///   2 Walkie.LLM        (plan) the model picks the tool and arguments as JSON; the router
///                       (vector hits + keywords) is used instead when it is confident, when
///                       the model is unreachable, or when the model's plan is invalid
///   3 Walkie.Tools      runs the tool on SCO data, returns facts and a plain sentence
///   4 Walkie.LLM        (answer) the model words the answer for the phone speaker
///   5 Walkie.Guard      every number, lot and date must be in the facts, else the tool's sentence
/// The summary is saved in Walkie_Data.Turn with the session id; the session itself is the trace.
Class Walkie.Process.Agent Extends Ens.BusinessProcess
{

/// auto: router when confident, model otherwise; model: always ask the model; router: never ask
/// the model to plan; offline: no model call at all (router plan, tool's sentence)
Property Planner As %String(VALUELIST = ",auto,model,router,offline") [ InitialExpression = "auto" ];

/// Router confidence (top score minus runner-up) at or above which auto skips the model plan.
Property AutoConfidence As %Numeric [ InitialExpression = 0.05 ];

/// Let the model word the answer (checked by Walkie.Guard). Off: Sam hears the tool's sentence.
Property ModelAnswers As %Boolean [ InitialExpression = 1 ];

Parameter SETTINGS = "Planner:Agent,AutoConfidence:Agent,ModelAnswers:Agent";

Method OnRequest(pRequest As Walkie.Msg.Question, Output pResponse As Walkie.Msg.Answer) As %Status
{
    set t0 = $zhorolog
    set turn = ##class(Walkie.Data.Turn).%New()
    set turn.SessionId = ..%SessionId
    set turn.Question = pRequest.Question
    set turn.Channel = pRequest.Channel
    set notes = ""
    set sc = $$$OK
    try {
        // 1. retrieve
        set rq = ##class(Walkie.Msg.RetrieveRequest).%New()
        set rq.Question = pRequest.Question
        set sc = ..SendRequestSync("Walkie.Retriever", rq, .rr)
        quit:'sc
        set turn.Embedder = rr.Embedder, turn.RetrieveMs = rr.Ms
        set hits = rr.HitsJson
        if rr.Error '= "" { set notes = notes_rr.Error_"; " }

        // 2. plan
        set tp = $zhorolog
        set rplan = {}.%FromJSON(##class(Walkie.Py).RouterPlan(pRequest.Question, hits, rr.Embedder))
        set turn.RouterConfidence = rplan.confidence
        set planner = $select(pRequest.Planner '= "": pRequest.Planner, 1: ..Planner)
        set useModel = (planner = "model") || ((planner = "auto") && (rplan.confidence < ..AutoConfidence))
        set plan = rplan, plan.source = "router"
        if useModel {
            set lq = ##class(Walkie.Msg.LLMRequest).%New()
            set lq.Purpose = "plan"
            set lq.MessagesJson = ##class(Walkie.Py).PlanMessages(pRequest.Question, hits)
            set lq.SchemaJson = ##class(Walkie.Py).PlanSchema()
            set lq.MaxTokens = 120
            set sc = ..SendRequestSync("Walkie.LLM", lq, .lr)
            quit:'sc
            do ..Count(turn, lr)
            if lr.Error = "" {
                set plan = {}.%FromJSON(##class(Walkie.Py).AcceptModelPlan(lr.Content, rplan.%ToJSON()))
                set it = plan.notes.%GetIterator()
                while it.%GetNext(, .n) { set notes = notes_n_"; " }
            } else {
                set notes = notes_"model unavailable for planning ("_$extract(lr.Error, 1, 120)_"), used the router; "
            }
        } else {
            set notes = notes_"router confident ("_rplan.confidence_"), model plan skipped; "
        }
        set turn.PlanMs = ($zhorolog - tp) * 1000 \ 1
        set turn.PlanSource = plan.source
        set turn.Tool = plan.tool
        set turn.ArgsJson = plan.args.%ToJSON()

        // 3. tool
        set tq = ##class(Walkie.Msg.ToolRequest).%New()
        set tq.Tool = plan.tool, tq.ArgsJson = plan.args.%ToJSON(), tq.Question = pRequest.Question, tq.HitsJson = hits
        set sc = ..SendRequestSync("Walkie.Tools", tq, .tr)
        quit:'sc
        set turn.ToolMs = tr.Ms
        set:tr.Error'="" notes = notes_"tool error: "_tr.Error_"; "
        set result = {}.%FromJSON(tr.ResultJson)
        set turn.CardsJson = {"cards": (result.cards), "sources": (result.sources), "facts": (result.facts)}.%ToJSON()
        set final = tr.Say, turn.AnswerSource = "tool", turn.Grounded = 1

        // 4 + 5. model answer, then the guard
        set ta = $zhorolog
        if ..ModelAnswers && (tr.Error = "") && (plan.tool '= "raise_issue") && (planner '= "offline") {
            set lq = ##class(Walkie.Msg.LLMRequest).%New()
            set lq.Purpose = "answer"
            set lq.MessagesJson = ##class(Walkie.Py).AnswerMessages(pRequest.Question, tr.ResultJson, hits)
            set lq.MaxTokens = 160
            set sc = ..SendRequestSync("Walkie.LLM", lq, .lr)
            quit:'sc
            do ..Count(turn, lr)
            if lr.Error = "" {
                set gq = ##class(Walkie.Msg.GuardRequest).%New()
                set gq.Answer = $zstrip(lr.Content, "<>W")
                set gq.FactsJson = result.facts.%ToJSON()
                set extra = tr.Say
                set it = [].%FromJSON(hits).%GetIterator()
                while it.%GetNext(, .h) { set:h.kind="handbook" extra = extra_" "_h.text }
                set gq.ExtraText = extra
                set gq.Fallback = tr.Say
                set sc = ..SendRequestSync("Walkie.Guard", gq, .gr)
                quit:'sc
                set final = gr.Final
                set turn.Grounded = gr.Grounded
                set turn.Unsupported = gr.Unsupported
                set turn.AnswerSource = $select(gr.Grounded: "model", 1: "tool")
                set:'gr.Grounded notes = notes_"model answer had unsupported "_gr.Unsupported_", Sam heard the tool's sentence; "
            } else {
                set notes = notes_"model unavailable for the answer, used the tool's sentence; "
            }
        }
        set turn.AnswerMs = ($zhorolog - ta) * 1000 \ 1
        set turn.Answer = final
    } catch ex {
        set sc = ex.AsStatus()
    }
    if 'sc {
        set turn.Error = $extract($system.Status.GetErrorText(sc), 1, 1000)
        set:turn.Answer="" turn.Answer = "Sorry, something went wrong. The trace has the details."
        set sc = $$$OK
    }
    set turn.PlanNotes = $extract(notes, 1, 2000)
    set turn.TotalMs = ($zhorolog - t0) * 1000 \ 1
    do turn.%Save()

    set pResponse = ##class(Walkie.Msg.Answer).%New()
    set pResponse.Text = turn.Answer
    set pResponse.Tool = turn.Tool
    set pResponse.ArgsJson = turn.ArgsJson
    set pResponse.PlanSource = turn.PlanSource
    set pResponse.AnswerSource = turn.AnswerSource
    set pResponse.Grounded = turn.Grounded
    set pResponse.TurnId = turn.%Id()
    set pResponse.SessionId = ..%SessionId
    set pResponse.TotalMs = turn.TotalMs
    quit sc
}

Method Count(turn As Walkie.Data.Turn, lr As Walkie.Msg.LLMResponse)
{
    set turn.LLMCalls = turn.LLMCalls + 1
    set turn.PromptTokens = turn.PromptTokens + lr.PromptTokens
    set turn.CompletionTokens = turn.CompletionTokens + lr.CompletionTokens
    set:lr.Model'="" turn.Model = lr.Model
}

}
