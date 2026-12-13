/// Entry point of the assistant production: the REST API hands each question to this
/// service, which starts a new Interoperability session and waits for the agent's answer.
Class Walkie.Service.Ask Extends Ens.BusinessService
{

Property TimeoutSeconds As %Integer [ InitialExpression = 240 ];

Parameter SETTINGS = "TimeoutSeconds:Basic";

Method OnProcessInput(pInput As Walkie.Msg.Question, Output pOutput As Walkie.Msg.Answer) As %Status
{
    quit ..SendRequestSync(##class(Walkie.Config).#AGENT, pInput, .pOutput, ..TimeoutSeconds)
}

/// Ask a question through the production. Returns the answer message (or an error status).
ClassMethod Ask(question As %String, channel As %String = "text", planner As %String = "", Output answer As Walkie.Msg.Answer) As %Status
{
    set answer = ""
    set sc = ##class(Ens.Director).CreateBusinessService(##class(Walkie.Config).#SERVICE, .svc)
    quit:'sc sc
    set q = ##class(Walkie.Msg.Question).%New()
    set q.Question = $extract($zstrip(question, "<>W"), 1, 1000)
    set q.Channel = channel
    set q.Planner = planner
    quit svc.ProcessInput(q, .answer)
}

}
