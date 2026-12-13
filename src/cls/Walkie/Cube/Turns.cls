/// The assistant's own observability: every question and answer (Walkie_Data.Turn).
/// Backs the KPIs WalkieGroundedPct and WalkieAnswerSeconds and the "Walkie traces" dashboard.
Class Walkie.Cube.Turns Extends %DeepSee.CubeDefinition [ DependsOn = Walkie.Data.Turn ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieTurns" displayName="Walkie: assistant traces" sourceClass="Walkie.Data.Turn" countMeasureName="%COUNT" defaultListing="Turns">
  <dimension name="tool" displayName="Tool" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Tool" sourceProperty="Tool"/>
    </hierarchy>
  </dimension>
  <dimension name="plan" displayName="Plan by" hasAll="false">
    <hierarchy name="H1">
      <level name="source" displayName="Plan by" sourceProperty="PlanSource"/>
    </hierarchy>
  </dimension>
  <dimension name="answer" displayName="Answer by" hasAll="false">
    <hierarchy name="H1">
      <level name="source" displayName="Answer by" sourceProperty="AnswerSource"/>
    </hierarchy>
  </dimension>
  <dimension name="grounded" displayName="Grounded" hasAll="false">
    <hierarchy name="H1">
      <level name="flag" displayName="Grounded" sourceExpression="$select(%source.Grounded:&quot;Yes&quot;,1:&quot;No&quot;)"/>
    </hierarchy>
  </dimension>
  <dimension name="feedback" displayName="Sam's feedback" hasAll="false">
    <hierarchy name="H1">
      <level name="vote" displayName="Feedback" sourceExpression="$case(%source.Feedback,1:&quot;Up&quot;,-1:&quot;Down&quot;,:&quot;None&quot;)"/>
    </hierarchy>
  </dimension>
  <dimension name="asked" displayName="Asked" type="time" sourceProperty="Asked" hasAll="false">
    <hierarchy name="H1">
      <level name="day" timeFunction="DayMonthYear"/>
      <level name="hour" timeFunction="HourNumber"/>
    </hierarchy>
  </dimension>
  <measure name="seconds" displayName="Answer time (s)" sourceExpression="%source.TotalMs/1000" aggregate="AVG" type="number" scale="1"/>
  <measure name="maxSeconds" displayName="Slowest (s)" sourceExpression="%source.TotalMs/1000" aggregate="MAX" type="number" scale="1"/>
  <measure name="promptTokens" displayName="Prompt tokens" sourceProperty="PromptTokens" aggregate="SUM" type="number" scale="0"/>
  <measure name="completionTokens" displayName="Completion tokens" sourceProperty="CompletionTokens" aggregate="SUM" type="number" scale="0"/>
  <measure name="llmCalls" displayName="Model calls" sourceProperty="LLMCalls" aggregate="SUM" type="number" scale="0"/>
  <listing name="Turns" fieldList="SessionId,Asked,Question,Tool,PlanSource,AnswerSource,Grounded,TotalMs,Answer"/>
</cube>
}

}
