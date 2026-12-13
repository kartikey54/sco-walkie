Class Walkie.Msg.ToolResponse Extends Ens.Response
{

/// {tool, args, facts, say, cards, sources}
Property ResultJson As %String(MAXLEN = "");

/// The tool's own spoken sentence.
Property Say As %String(MAXLEN = 4000);

Property Sources As %String(MAXLEN = 1000);

Property Ms As %Integer;

Property Error As %String(MAXLEN = 1000);

Method Summary() As %DynamicObject
{
    set o = {"say": (..Say), "sources": (..Sources), "ms": (..Ms), "error": (..Error)}
    try { set o.facts = {}.%FromJSON(..ResultJson).facts } catch {}
    quit o
}

}
