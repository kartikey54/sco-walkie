/// Small helpers the cubes call per source row (names instead of ids, status bands).
Class Walkie.Lookup
{

ClassMethod Name(table As %String, id As %String) As %String
{
    quit:id="" ""
    if '$data(%WKCache(table, id), name) {
        set name = id
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data."_table_" WHERE uid = ?", id)
        set:rs.%Next()&&(rs.name'="") name = rs.name
        set %WKCache(table, id) = name
    }
    quit name
}

/// OnTime / Late against the committed arrival with GRACEHOURS grace; InTransit if not yet arrived
/// by the end of the snapshot day.
ClassMethod DeliveryStatus(committed As %String, actual As %String) As %String
{
    quit:actual="" "InTransit"
    set end = $zdate($zdateh(##class(Walkie.Config).AsOf(), 3) + 1, 3)_" 00:00:00"
    quit:(actual = end)||(actual ] end) "InTransit"
    quit:committed="" "OnTime"
    set lateBy = $system.SQL.Functions.DATEDIFF("mi", committed, actual)
    quit $select(lateBy > (##class(Walkie.Config).#GRACEHOURS * 60): "Late", 1: "OnTime")
}

/// Expired / Within 21 days / Later / No date, relative to the snapshot day.
ClassMethod ExpiryBand(expires As %String) As %String
{
    quit:expires="" "No date"
    set asOfH = $zdateh(##class(Walkie.Config).AsOf(), 3)
    set days = $zdateh($piece(expires, " "), 3) - asOfH
    quit $select(days < 0: "Expired", days < ##class(Walkie.Config).#MINSHIPDAYS: "Within 21 days", 1: "Later")
}

/// Late / Due in 3 days / On track / Shipped or closed, relative to the snapshot day.
ClassMethod OrderBand(status As %String, committedShip As %String) As %String
{
    quit:(status'="Open")&&(status'="PartialShip") "Shipped or closed"
    quit:committedShip="" "On track"
    set days = $zdateh($piece(committedShip, " "), 3) - $zdateh(##class(Walkie.Config).AsOf(), 3)
    quit $select(days < 0: "Late", days <= 3: "Due in 3 days", 1: "On track")
}

}
