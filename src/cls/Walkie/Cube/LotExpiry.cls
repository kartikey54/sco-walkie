/// Task 4: inventory lots by expiry band (relative to the snapshot day). Backs WalkieExpiringStockPct.
Class Walkie.Cube.LotExpiry Extends %DeepSee.CubeDefinition [ DependsOn = (Walkie.Config, Walkie.Lookup) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieLotExpiry" displayName="Walkie: stock by expiry" sourceClass="SC.Data.ProductInventory" countMeasureName="%COUNT" defaultListing="Lots">
  <dimension name="item" displayName="Item" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Item" sourceExpression="##class(Walkie.Lookup).Name(&quot;Product&quot;,%source.productId)"/>
    </hierarchy>
  </dimension>
  <dimension name="expiry" displayName="Expiry" hasAll="false">
    <hierarchy name="H1">
      <level name="band" displayName="Expiry band" sourceExpression="##class(Walkie.Lookup).ExpiryBand(%source.expirationDate)"/>
    </hierarchy>
  </dimension>
  <measure name="units" displayName="Units" sourceProperty="quantity" aggregate="SUM" type="number" scale="0"/>
  <listing name="Lots" fieldList="uid,productId,lotNumber,quantity,expirationDate"/>
</cube>
}

}
