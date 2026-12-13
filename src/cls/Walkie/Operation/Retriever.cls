/// Step 1 of every question: IRIS Vector Search over Walkie_Data.Passage
/// (VECTOR_COSINE on 384-dimension sentence embeddings computed in Embedded Python).
Class Walkie.Operation.Retriever Extends Ens.BusinessOperation
{

Method OnMessage(pRequest As Walkie.Msg.RetrieveRequest, Output pResponse As Walkie.Msg.RetrieveResponse) As %Status
{
    set pResponse = ##class(Walkie.Msg.RetrieveResponse).%New()
    set r = {}.%FromJSON(##class(Walkie.Py).Retrieve(pRequest.Question))
    set pResponse.HitsJson = r.hits.%ToJSON()
    set pResponse.Embedder = r.embedder
    set pResponse.Ms = r.ms
    set pResponse.Error = r.error
    set top = "", it = r.hits.%GetIterator()
    while it.%GetNext(, .h) {
        continue:h.kind="intent"&&(h.score<0.3)
        set top = top_h.kind_" "_h.ref_" "_$fnumber(h.score, "", 3)_" "_$extract(h.text, 1, 60)_$char(10)
    }
    set pResponse.TopHits = $extract(top, 1, 4000)
    quit $$$OK
}

}
