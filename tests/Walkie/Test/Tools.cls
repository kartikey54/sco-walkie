/// The tools agree with the contest rules and with the cubes behind the Business KPIs.
Class Walkie.Test.Tools Extends %UnitTest.TestCase
{

Method Run(tool As %String, args As %DynamicObject = "") As %DynamicObject
{
    quit {}.%FromJSON(##class(Walkie.Py).RunTool(tool, $select($isobject(args): args.%ToJSON(), 1: "{}"), "", "[]"))
}

/// Task 2: the next lot has 21+ days left, and no lot with 21+ days left expires before it.
Method TestNextLotFirstExpiryFirstOut()
{
    set asOfH = $zdateh(##class(Walkie.Config).AsOf(), 3)
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.Product WHERE type = 'Part'")
    while rs.%Next() {
        set r = ..Run("next_lot", {"item": (rs.uid)})
        set lot = r.facts.lot
        if lot = "" { continue }
        do $$$AssertTrue(lot.daysLeft >= 21, rs.uid_": picked lot has "_lot.daysLeft_" days left")
        set cutoff = $zdate(asOfH + 21, 3)_" 00:00:00"
        set exp = lot.expires_" 00:00:00", pid = rs.uid
        &sql(SELECT COUNT(*) INTO :earlier FROM SC_Data.ProductInventory WHERE productId = :pid AND quantity > 0 AND expirationDate >= :cutoff AND expirationDate < :exp)
        do $$$AssertEquals(earlier, 0, rs.uid_": no usable lot expires before "_lot.lotNumber)
    }
}

Method TestNextLotExplainsSkips()
{
    set r = ..Run("next_lot", {"item": "PART003", "min_days": 400})
    set it = r.facts.skipped.%GetIterator()
    while it.%GetNext(, .s) { do $$$AssertTrue(s.reason '= "", s.lotNumber_" skipped because "_s.reason) }
}

/// Task 1: the tool's on-time rate equals the cube behind the WalkieSupplierOnTime KPI.
Method TestSupplierOnTimeMatchesCube()
{
    set r = ..Run("supplier_performance")
    set onTime = ..MDX("SELECT FROM [WalkieSupplierDelivery] WHERE [delivery].[H1].[status].&[OnTime]")
    set late = ..MDX("SELECT FROM [WalkieSupplierDelivery] WHERE [delivery].[H1].[status].&[Late]")
    do $$$AssertEquals(r.facts.overallOnTimePct, $fnumber(onTime / (onTime + late) * 100, "", 1), "tool and cube agree: "_r.facts.overallOnTimePct_"%")
}

/// Task 4: late store orders, tool vs cube behind WalkieLateStoreOrders.
Method TestLateOrdersMatchCube()
{
    set r = ..Run("late_orders")
    set cube = ..MDX("SELECT FROM [WalkieSalesOrders] WHERE [lateness].[H1].[band].&[Late]")
    do $$$AssertEquals(r.facts.lateOrders, cube, "tool and cube agree: "_cube_" late orders")
}

Method TestBriefingSaysOnlyItsFacts()
{
    set r = ..Run("briefing")
    set g = {}.%FromJSON(##class(Walkie.Py).Check(r.say, r.facts.%ToJSON(), ""))
    do $$$AssertTrue(g.grounded, "the briefing sentence passes its own grounding check ("_g.unsupported.%ToJSON()_")")
}

ClassMethod MDX(mdx As %String) As %Numeric
{
    set rs = ##class(%DeepSee.ResultSet).%New()
    $$$ThrowOnError(rs.%PrepareMDX(mdx))
    $$$ThrowOnError(rs.%Execute())
    quit +rs.%GetOrdinalValue(1)
}

}
