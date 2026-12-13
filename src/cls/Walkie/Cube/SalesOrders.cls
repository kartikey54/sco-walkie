/// Task 4: store orders by lateness against the committed ship date. Backs WalkieLateStoreOrders.
Class Walkie.Cube.SalesOrders Extends %DeepSee.CubeDefinition [ DependsOn = (Walkie.Config, Walkie.Lookup) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieSalesOrders" displayName="Walkie: store orders" sourceClass="SC.Data.SalesOrder" countMeasureName="%COUNT" defaultListing="Orders">
  <dimension name="customer" displayName="Customer" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Customer" sourceExpression="##class(Walkie.Lookup).Name(&quot;Customer&quot;,%source.customerId)"/>
    </hierarchy>
  </dimension>
  <dimension name="lateness" displayName="Lateness" hasAll="false">
    <hierarchy name="H1">
      <level name="band" displayName="Lateness" sourceExpression="##class(Walkie.Lookup).OrderBand(%source.orderStatus,%source.committedShipDate)"/>
    </hierarchy>
  </dimension>
  <measure name="value" displayName="Order value" sourceProperty="orderValue" aggregate="SUM" type="number" scale="2"/>
  <listing name="Orders" fieldList="uid,customerId,orderStatus,committedShipDate,orderValue"/>
</cube>
}

}
