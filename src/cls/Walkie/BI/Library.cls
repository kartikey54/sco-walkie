/// IRIS BI pivots and two dashboards (folder "Walkie"):
///   "Assistant traces"  the LLM-ops view: questions by tool, answer time, tokens, grounded share, Sam's thumbs
///   "Warehouse"         supplier on-time, late store orders, stock by expiry, damp zone-hours, revenue
/// Management Portal: Analytics > User Portal > Walkie.
Class Walkie.BI.Library Extends %DeepSee.UserLibrary.Container
{

XData Contents [ XMLNamespace = "http://www.intersystems.com/deepsee/library" ]
{
<items>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Answers by tool" folderName="Walkie" title="Questions by tool" shared="true" public="true" cubeName="WalkieTurns" manualMode="true" mdx="SELECT {[Measures].[%COUNT],[Measures].[seconds],[Measures].[maxSeconds],[Measures].[llmCalls],[Measures].[promptTokens],[Measures].[completionTokens]} ON 0, NON EMPTY [tool].[H1].[name].Members ON 1 FROM [WalkieTurns]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Grounded by tool" folderName="Walkie" title="Grounded answers by tool" shared="true" public="true" cubeName="WalkieTurns" manualMode="true" mdx="SELECT NON EMPTY [grounded].[H1].[flag].Members ON 0, NON EMPTY [tool].[H1].[name].Members ON 1 FROM [WalkieTurns]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Who answered" folderName="Walkie" title="Plan and answer by model or tool" shared="true" public="true" cubeName="WalkieTurns" manualMode="true" mdx="SELECT NON EMPTY [answer].[H1].[source].Members ON 0, NON EMPTY [plan].[H1].[source].Members ON 1 FROM [WalkieTurns]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Answer time by hour" folderName="Walkie" title="Answer time by hour" shared="true" public="true" cubeName="WalkieTurns" manualMode="true" mdx="SELECT {[Measures].[%COUNT],[Measures].[seconds]} ON 0, NON EMPTY [asked].[H1].[hour].Members ON 1 FROM [WalkieTurns]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Feedback" folderName="Walkie" title="Sam's thumbs by tool" shared="true" public="true" cubeName="WalkieTurns" manualMode="true" mdx="SELECT NON EMPTY [feedback].[H1].[vote].Members ON 0, NON EMPTY [tool].[H1].[name].Members ON 1 FROM [WalkieTurns]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Supplier on time" folderName="Walkie" title="Supplier deliveries vs committed" shared="true" public="true" cubeName="WalkieSupplierDelivery" manualMode="true" mdx="SELECT NON EMPTY [delivery].[H1].[status].Members ON 0, NON EMPTY [supplier].[H1].[name].Members ON 1 FROM [WalkieSupplierDelivery]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Late store orders" folderName="Walkie" title="Store orders by lateness" shared="true" public="true" cubeName="WalkieSalesOrders" manualMode="true" mdx="SELECT NON EMPTY [lateness].[H1].[band].Members ON 0, NON EMPTY [customer].[H1].[name].Members ON 1 FROM [WalkieSalesOrders]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Stock by expiry" folderName="Walkie" title="Units by expiry band" shared="true" public="true" cubeName="WalkieLotExpiry" manualMode="true" mdx="SELECT NON EMPTY CROSSJOIN([expiry].[H1].[band].Members,{[Measures].[units]}) ON 0, NON EMPTY [item].[H1].[name].Members ON 1 FROM [WalkieLotExpiry]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Damp hours by zone" folderName="Walkie" title="Forecast hours over the limit, by zone" shared="true" public="true" cubeName="WalkieZoneHumidity" manualMode="true" mdx="SELECT {[Measures].[%COUNT],[Measures].[rh]} ON 0, NON EMPTY [zone].[H1].[name].Members ON 1 FROM [WalkieZoneHumidity] %FILTER [next48].[H1].[flag].&amp;[Yes]">
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="Revenue by basket" folderName="Walkie" title="Revenue by basket" shared="true" public="true" cubeName="WalkieSalesLines" manualMode="true" mdx="SELECT {[Measures].[revenue],[Measures].[units]} ON 0, NON EMPTY ORDER([product].[H1].[name].Members,[Measures].[revenue],BDESC) ON 1 FROM [WalkieSalesLines]">
</pivot>
<dashboard xmlns="http://www.intersystems.com/deepsee/library" name="Assistant traces" folderName="Walkie" title="Walkie: assistant traces" description="Every question Sam asked: tools, answer time, tokens, grounding, feedback" shared="true" public="true">
  <widget name="byTool" type="pivot" subtype="pivot" title="Questions by tool" dataSource="Walkie/Answers by tool.pivot" homeRowL="0" homeColL="0" colSpanL="6" rowSpanL="5"></widget>
  <widget name="grounded" type="pivot" subtype="barChartStacked" title="Grounded answers by tool" dataSource="Walkie/Grounded by tool.pivot" homeRowL="0" homeColL="6" colSpanL="4" rowSpanL="5"></widget>
  <widget name="who" type="pivot" subtype="pivot" title="Plan and answer: model or tool" dataSource="Walkie/Who answered.pivot" homeRowL="5" homeColL="0" colSpanL="3" rowSpanL="4"></widget>
  <widget name="byHour" type="pivot" subtype="columnChart" title="Answer time by hour" dataSource="Walkie/Answer time by hour.pivot" homeRowL="5" homeColL="3" colSpanL="4" rowSpanL="4"></widget>
  <widget name="thumbs" type="pivot" subtype="pivot" title="Sam's thumbs" dataSource="Walkie/Feedback.pivot" homeRowL="5" homeColL="7" colSpanL="3" rowSpanL="4"></widget>
</dashboard>
<dashboard xmlns="http://www.intersystems.com/deepsee/library" name="Warehouse" folderName="Walkie" title="Walkie: warehouse" description="The figures behind the morning briefing" shared="true" public="true">
  <widget name="suppliers" type="pivot" subtype="barChartStacked" title="Supplier deliveries vs committed" dataSource="Walkie/Supplier on time.pivot" homeRowL="0" homeColL="0" colSpanL="5" rowSpanL="5"></widget>
  <widget name="orders" type="pivot" subtype="pivot" title="Store orders by lateness" dataSource="Walkie/Late store orders.pivot" homeRowL="0" homeColL="5" colSpanL="5" rowSpanL="5"></widget>
  <widget name="expiry" type="pivot" subtype="barChartStacked" title="Units by expiry band" dataSource="Walkie/Stock by expiry.pivot" homeRowL="5" homeColL="0" colSpanL="4" rowSpanL="5"></widget>
  <widget name="damp" type="pivot" subtype="pivot" title="Damp hours by zone, next 48 h" dataSource="Walkie/Damp hours by zone.pivot" homeRowL="5" homeColL="4" colSpanL="3" rowSpanL="5"></widget>
  <widget name="revenue" type="pivot" subtype="barChart" title="Revenue by basket" dataSource="Walkie/Revenue by basket.pivot" homeRowL="5" homeColL="7" colSpanL="3" rowSpanL="5"></widget>
</dashboard>
</items>
}

}
