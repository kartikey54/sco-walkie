/// Step 1: find the closest intents, entities and handbook passages (IRIS Vector Search).
Class Walkie.Msg.RetrieveRequest Extends Ens.Request
{

Property Question As %String(MAXLEN = 1000);

Method Summary() As %DynamicObject
{
    quit {"question": (..Question)}
}

}
