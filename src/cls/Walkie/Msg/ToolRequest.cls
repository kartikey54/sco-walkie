/// Step 3: run one warehouse tool on SCO data.
Class Walkie.Msg.ToolRequest Extends Ens.Request
{

Property Tool As %String;

Property ArgsJson As %String(MAXLEN = 2000);

Property Question As %String(MAXLEN = 1000);

/// Vector Search hits (the handbook tool answers from these).
Property HitsJson As %String(MAXLEN = "");

Method Summary() As %DynamicObject
{
    quit {"tool": (..Tool), "args": (..ArgsJson), "question": (..Question)}
}

}
