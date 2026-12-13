Class Walkie.Msg.GuardResponse Extends Ens.Response
{

Property Grounded As %Boolean;

/// Numbers or ids in the answer that are not in the facts.
Property Unsupported As %String(MAXLEN = 1000);

Property Checked As %Integer;

/// The answer Sam hears.
Property Final As %String(MAXLEN = 4000);

Method Summary() As %DynamicObject
{
    quit {"grounded": (''..Grounded), "unsupported": (..Unsupported), "checked": (..Checked), "final": (..Final)}
}

}
