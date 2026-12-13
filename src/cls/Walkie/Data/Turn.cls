/// One question and answer: the summary row of a trace. The full trace (every step's
/// request and response, prompts, tokens, timings) is the Interoperability session
/// SessionId: open it in the Visual Trace or GET /walkie/api/trace/{SessionId}.
Class Walkie.Data.Turn Extends %Persistent
{

Property SessionId As %Integer;

Property Asked As %TimeStamp [ InitialExpression = {$zdatetime($ztimestamp, 3, 1, 0)} ];

Property Question As %String(MAXLEN = 1000);

/// voice or text
Property Channel As %String;

Property Tool As %String;

Property ArgsJson As %String(MAXLEN = 2000);

/// router or model
Property PlanSource As %String;

Property PlanNotes As %String(MAXLEN = 2000);

Property RouterConfidence As %Numeric(SCALE = 3);

Property Answer As %String(MAXLEN = 4000);

/// model (checked by the guard) or tool (the tool's own sentence)
Property AnswerSource As %String;

Property Grounded As %Boolean;

Property Unsupported As %String(MAXLEN = 1000);

Property Embedder As %String(MAXLEN = 100);

Property Model As %String(MAXLEN = 100);

Property LLMCalls As %Integer [ InitialExpression = 0 ];

Property PromptTokens As %Integer [ InitialExpression = 0 ];

Property CompletionTokens As %Integer [ InitialExpression = 0 ];

Property RetrieveMs As %Integer;

Property PlanMs As %Integer;

Property ToolMs As %Integer;

Property AnswerMs As %Integer;

Property TotalMs As %Integer;

/// Sam's thumbs: 1 up, -1 down, 0 none
Property Feedback As %Integer [ InitialExpression = 0 ];

Property CardsJson As %String(MAXLEN = "");

Property Error As %String(MAXLEN = 1000);

Index SessionIdx On SessionId;

Index AskedIdx On Asked;

}
