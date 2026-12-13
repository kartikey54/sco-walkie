/// Task 3: a damp spell becomes SCO issues for the zones that go over their limit.
Class Walkie.Test.Humidity Extends %UnitTest.TestCase
{

Property Created As %String;

/// Replays the recorded December storm (own dataset), so the test does not depend on today's weather.
Method TestStormRaisesDockIssue()
{
    set r = ##class(Walkie.Humidity).Refresh(0)
    do $$$AssertEquals(r.weather.source, "fixture", "recorded storm replayed")
    do $$$AssertTrue(r.zoneHours > 0, "zone hours modelled ("_r.zoneHours_")")
    set dock = "", it = r.issues.%GetIterator()
    while it.%GetNext(, .i) {
        set:i.action="created" ..Created = ..Created_$lb(i.uid)
        set:i.uid["WK-DAMP-Z-DOCK" dock = i.uid
    }
    do $$$AssertTrue(dock '= "", "the receiving dock goes over its limit: "_dock)
    &sql(SELECT COUNT(*) INTO :c FROM Walkie_Data.ZoneHour WHERE ZoneId = 'Z-C' AND Over48h = 1)
    do $$$AssertEquals(c, 0, "the dry chocolate bay stays under its limit")
    set h = {}.%FromJSON(##class(Walkie.Py).RunTool("humidity", "{}", "", "[]"))
    do $$$AssertTrue(h.say [ "Receiving dock", "the humidity answer names the dock: "_h.say)
}

Method OnAfterAllTests() As %Status
{
    // remove the storm's issues and go back to the live forecast
    set p = 0
    while $listnext(..Created, p, uid) { &sql(DELETE FROM SC_Data.Issue WHERE uid = :uid) }
    do ##class(Walkie.Humidity).Refresh(1)
    quit $$$OK
}

}
