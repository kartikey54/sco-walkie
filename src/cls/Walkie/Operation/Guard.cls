/// Grounding check (python/walkie/guard.py): every number, lot number and date the model
/// says must be in the facts the tool returned; otherwise Sam hears the tool's own sentence.
Class Walkie.Operation.Guard Extends Ens.BusinessOperation
{

Method OnMessage(pRequest As Walkie.Msg.GuardRequest, Output pResponse As Walkie.Msg.GuardResponse) As %Status
{
    set pResponse = ##class(Walkie.Msg.GuardResponse).%New()
    set r = {}.%FromJSON(##class(Walkie.Py).Check(pRequest.Answer, pRequest.FactsJson, pRequest.ExtraText))
    set pResponse.Grounded = r.grounded
    set pResponse.Checked = r.checked
    set bad = "", it = r.unsupported.%GetIterator()
    while it.%GetNext(, .u) { set bad = bad_$select(bad="": "", 1: ", ")_u }
    set pResponse.Unsupported = $extract(bad, 1, 1000)
    set pResponse.Final = $select(r.grounded && ($zstrip(pRequest.Answer, "<>W") '= ""): pRequest.Answer, 1: pRequest.Fallback)
    quit $$$OK
}

}
