Class Walkie.Msg.LLMResponse Extends Ens.Response
{

Property Content As %String(MAXLEN = "");

Property Provider As %String;

Property Model As %String(MAXLEN = 100);

Property PromptTokens As %Integer;

Property CompletionTokens As %Integer;

Property Ms As %Integer;

/// Empty when the call worked.
Property Error As %String(MAXLEN = 1000);

Method Summary() As %DynamicObject
{
    quit {"content": (..Content), "provider": (..Provider), "model": (..Model), "promptTokens": (..PromptTokens), "completionTokens": (..CompletionTokens), "ms": (..Ms), "error": (..Error)}
}

}
