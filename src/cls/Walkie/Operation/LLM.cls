/// Calls the language model: a free local model through Ollama by default, or any
/// OpenAI-compatible endpoint. Every call is a message pair in the session, so the
/// Visual Trace shows the prompt, the reply, the model, the tokens and the time taken.
Class Walkie.Operation.LLM Extends Ens.BusinessOperation
{

/// ollama (native /api/chat) or openai (any OpenAI-compatible /chat/completions)
Property Provider As %String(VALUELIST = ",ollama,openai") [ InitialExpression = "ollama" ];

/// Base URL: http://ollama:11434 for the compose service, or e.g. https://api.openai.com/v1
Property URL As %String(MAXLEN = 500) [ InitialExpression = "http://ollama:11434" ];

Property Model As %String(MAXLEN = 100) [ InitialExpression = "qwen3:1.7b" ];

/// Interoperability credentials whose password is the API key (openai provider only).
Property Credentials As %String;

Property TimeoutSeconds As %Integer [ InitialExpression = 90 ];

Parameter SETTINGS = "Provider:Model,URL:Model,Model:Model,Credentials:Model:credentialsSelector,TimeoutSeconds:Model";

Method OnMessage(pRequest As Walkie.Msg.LLMRequest, Output pResponse As Walkie.Msg.LLMResponse) As %Status
{
    set pResponse = ##class(Walkie.Msg.LLMResponse).%New()
    set key = ""
    if ..Credentials '= "" {
        set cred = ##class(Ens.Config.Credentials).%OpenId(..Credentials)
        set:$isobject(cred) key = cred.Password
    }
    set r = {}.%FromJSON(##class(Walkie.Py).Chat(pRequest.MessagesJson, ..URL, ..Model, ..Provider, key, pRequest.SchemaJson, ..TimeoutSeconds, pRequest.MaxTokens))
    set pResponse.Content = r.content
    set pResponse.Provider = r.provider
    set pResponse.Model = r.model
    set pResponse.PromptTokens = r.promptTokens
    set pResponse.CompletionTokens = r.completionTokens
    set pResponse.Ms = r.ms
    set pResponse.Error = r.error
    $$$TRACE("LLM "_pRequest.Purpose_" "_r.model_" "_r.ms_" ms "_r.promptTokens_"+"_r.completionTokens_" tokens "_r.error)
    quit $$$OK
}

}
