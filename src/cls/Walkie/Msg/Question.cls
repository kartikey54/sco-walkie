/// Sam's question, as the Walkie.Ask service receives it.
Class Walkie.Msg.Question Extends Ens.Request
{

Property Question As %String(MAXLEN = 1000);

/// voice or text
Property Channel As %String [ InitialExpression = "text" ];

/// Override the agent's Planner setting for this question: router, model or auto ("" = setting).
Property Planner As %String;

Method Summary() As %DynamicObject
{
    quit {"question": (..Question), "channel": (..Channel), "planner": (..Planner)}
}

}
