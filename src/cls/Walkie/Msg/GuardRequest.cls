/// Step 5: is every number, lot and date in the model's answer in the facts?
Class Walkie.Msg.GuardRequest Extends Ens.Request
{

Property Answer As %String(MAXLEN = 4000);

Property FactsJson As %String(MAXLEN = "");

/// Extra text the answer may quote (handbook passages, the tool's sentence).
Property ExtraText As %String(MAXLEN = "");

/// What Sam hears instead when the answer fails.
Property Fallback As %String(MAXLEN = 4000);

Method Summary() As %DynamicObject
{
    quit {"answer": (..Answer), "fallback": (..Fallback)}
}

}
