/// The installer left a working assistant behind: data, vector index, production, KPIs.
Class Walkie.Test.Setup Extends %UnitTest.TestCase
{

Method TestOwnDataset()
{
    &sql(SELECT COUNT(*) INTO :z FROM Walkie_Data.Zone)
    do $$$AssertEquals(z, 5, "5 zones")
    &sql(SELECT COUNT(*) INTO :n FROM Walkie_Data.LotZone)
    &sql(SELECT COUNT(*) INTO :lots FROM SC_Data.ProductInventory)
    do $$$AssertEquals(n, lots, "every inventory lot has a zone ("_n_")")
    &sql(SELECT COUNT(*) INTO :orphans FROM Walkie_Data.LotZone lz WHERE NOT EXISTS (SELECT 1 FROM SC_Data.ProductInventory pi WHERE pi.uid = lz.InventoryId))
    do $$$AssertEquals(orphans, 0, "no zone row points at a missing lot")
}

Method TestVectorIndex()
{
    for kind = "handbook", "intent", "product", "supplier", "customer" {
        &sql(SELECT COUNT(*) INTO :n FROM Walkie_Data.Passage WHERE Kind = :kind)
        do $$$AssertTrue(n > 0, kind_" passages indexed ("_n_")")
    }
    &sql(SELECT COUNT(*) INTO :empty FROM Walkie_Data.Passage WHERE Embedding IS NULL)
    do $$$AssertEquals(empty, 0, "every passage has an embedding")
    do $$$AssertEquals(##class(Walkie.Py).Embedder(), "all-MiniLM-L6-v2 (onnx)", "the ONNX sentence model is loaded")
}

Method TestProductionItems()
{
    set prod = ##class(Ens.Config.Production).%OpenId(##class(Ens.Director).GetActiveProductionName())
    do $$$AssertTrue($isobject(prod), "SCO production exists")
    quit:'$isobject(prod)
    kill have
    for i = 1:1:prod.Items.Count() { set have(prod.Items.GetAt(i).Name) = 1 }
    for name = "Walkie.Ask", "Walkie.Agent", "Walkie.Retriever", "Walkie.LLM", "Walkie.Tools", "Walkie.Guard", "Walkie.Weather" {
        do $$$AssertTrue($data(have(name)), name_" is in the production")
    }
}

Method TestKPIsRegistered()
{
    for name = "WalkieSupplierOnTime", "WalkieExpiringStockPct", "WalkieLateStoreOrders", "WalkieRevenue", "WalkieDampZoneHours", "WalkieGroundedPct", "WalkieAnswerSeconds" {
        do $$$AssertTrue(##class(Walkie.Setup.KPIs).Exists(name), name_" registered with SCO")
    }
}

}
