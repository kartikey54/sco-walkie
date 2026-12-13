/// What Sam hears and sees.
Class Walkie.Msg.Answer Extends Ens.Response
{

Property Text As %String(MAXLEN = 4000);

Property Tool As %String;

Property ArgsJson As %String(MAXLEN = 2000);

Property PlanSource As %String;

Property AnswerSource As %String;

Property Grounded As %Boolean;

Property TurnId As %Integer;

Property SessionId As %Integer;

Property TotalMs As %Integer;

Method Summary() As %DynamicObject
{
    quit {"text": (..Text), "tool": (..Tool), "args": (..ArgsJson), "planSource": (..PlanSource), "answerSource": (..AnswerSource), "grounded": (''..Grounded), "turnId": (..TurnId), "totalMs": (..TotalMs)}
}

}
