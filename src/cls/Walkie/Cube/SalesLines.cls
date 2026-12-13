/// Task 4: revenue by gift basket (sales order lines). Backs WalkieRevenue.
Class Walkie.Cube.SalesLines Extends %DeepSee.CubeDefinition [ DependsOn = (Walkie.Config, Walkie.Lookup) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieSalesLines" displayName="Walkie: revenue" sourceClass="SC.Data.SalesOrderLine" countMeasureName="%COUNT">
  <dimension name="product" displayName="Basket" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Basket" sourceExpression="##class(Walkie.Lookup).Name(&quot;Product&quot;,%source.productId)"/>
    </hierarchy>
  </dimension>
  <measure name="revenue" displayName="Revenue" sourceProperty="value" aggregate="SUM" type="number" scale="2"/>
  <measure name="units" displayName="Units" sourceProperty="quantity" aggregate="SUM" type="number" scale="0"/>
</cube>
}

}
