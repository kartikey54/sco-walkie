/// A call to the language model (plan or answer).
Class Walkie.Msg.LLMRequest Extends Ens.Request
{

/// plan or answer
Property Purpose As %String;

/// OpenAI-style [{role, content}]
Property MessagesJson As %String(MAXLEN = "");

/// JSON schema the reply must follow ("" = free text)
Property SchemaJson As %String(MAXLEN = "");

Property MaxTokens As %Integer [ InitialExpression = 300 ];

Method Summary() As %DynamicObject
{
    set o = {"purpose": (..Purpose), "maxTokens": (..MaxTokens)}
    try { set o.messages = [].%FromJSON(..MessagesJson) } catch { set o.messages = ..MessagesJson }
    quit o
}

}
