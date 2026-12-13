/// IRIS Vector Search finds what Sam means, said the way he says it.
Class Walkie.Test.Search Extends %UnitTest.TestCase
{

Method Top(question As %String, kind As %String) As %DynamicObject
{
    set hits = {}.%FromJSON(##class(Walkie.Py).Retrieve(question)).hits
    set best = "", it = hits.%GetIterator()
    while it.%GetNext(, .h) { if (h.kind = kind) && ((best = "") || (h.score > best.score)) { set best = h } }
    quit best
}

Method TestSpokenItemNames()
{
    do $$$AssertEquals(..Top("candy canes", "product").ref, "PART001", "candy canes -> PART001")
    do $$$AssertEquals(..Top("the gingerbread men", "product").ref, "PART004", "gingerbread men -> PART004")
    do $$$AssertEquals(..Top("chocolate santa figures", "product").ref, "PART008", "chocolate santas -> PART008")
    do $$$AssertEquals(..Top("the bakery", "supplier").ref, "SUP-0002", "the bakery -> Golden Oven Bakery")
}

Method TestIntents()
{
    do $$$AssertEquals(..Top("will the cookies go soft in the damp air", "intent").ref, "humidity", "damp -> humidity")
    do $$$AssertEquals(..Top("which store orders missed the ship date", "intent").ref, "late_orders", "missed ship date -> late_orders")
}

Method TestHandbook()
{
    do $$$AssertEquals(..Top("a case arrived crushed and wet", "handbook").ref, "damaged-stock", "crushed case -> damaged stock section")
    do $$$AssertEquals(..Top("when does the truck to the stores leave", "handbook").ref, "shipping-cutoff", "truck time -> shipping cut-off")
}

}
