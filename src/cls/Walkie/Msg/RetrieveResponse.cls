Class Walkie.Msg.RetrieveResponse Extends Ens.Response
{

/// [{kind, ref, title, text, score}]
Property HitsJson As %String(MAXLEN = "");

Property Embedder As %String(MAXLEN = 100);

/// Readable top hits, one per line (for the Visual Trace).
Property TopHits As %String(MAXLEN = 4000);

Property Ms As %Integer;

Property Error As %String(MAXLEN = 1000);

Method Summary() As %DynamicObject
{
    quit {"embedder": (..Embedder), "topHits": (..TopHits), "ms": (..Ms), "error": (..Error)}
}

}
