/// Runs one warehouse tool (python/walkie/tools.py) against SCO's data model (SC_Data).
Class Walkie.Operation.Tools Extends Ens.BusinessOperation
{

Method OnMessage(pRequest As Walkie.Msg.ToolRequest, Output pResponse As Walkie.Msg.ToolResponse) As %Status
{
    set pResponse = ##class(Walkie.Msg.ToolResponse).%New()
    set t0 = $zhorolog
    try {
        set json = ##class(Walkie.Py).RunTool(pRequest.Tool, pRequest.ArgsJson, pRequest.Question, pRequest.HitsJson)
        set r = {}.%FromJSON(json)
        set pResponse.ResultJson = json
        set pResponse.Say = r.say
        set src = "", it = r.sources.%GetIterator()
        while it.%GetNext(, .s) { set src = src_$select(src="": "", 1: "; ")_s }
        set pResponse.Sources = $extract(src, 1, 1000)
    } catch ex {
        set pResponse.Error = $extract(ex.DisplayString(), 1, 1000)
        set pResponse.Say = "Sorry, I could not read that from Supply Chain Orchestrator."
        set pResponse.ResultJson = {"tool": (pRequest.Tool), "facts": {"error": (pResponse.Error)}, "say": (pResponse.Say), "cards": [], "sources": []}.%ToJSON()
    }
    set pResponse.Ms = ($zhorolog - t0) * 1000 \ 1
    quit $$$OK
}

}
