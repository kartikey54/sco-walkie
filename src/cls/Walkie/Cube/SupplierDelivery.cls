/// Task 1: every supply shipment, on time or late against the committed arrival (8 h grace).
/// Backs the Business KPI WalkieSupplierOnTime.
Class Walkie.Cube.SupplierDelivery Extends %DeepSee.CubeDefinition [ DependsOn = (Walkie.Config, Walkie.Lookup) ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieSupplierDelivery" displayName="Walkie: supplier deliveries" sourceClass="SC.Data.SupplyShipment" countMeasureName="%COUNT" defaultListing="Shipments">
  <dimension name="supplier" displayName="Supplier" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Supplier" sourceExpression="##class(Walkie.Lookup).Name(&quot;Supplier&quot;,%source.supplierId)"/>
    </hierarchy>
  </dimension>
  <dimension name="delivery" displayName="Delivery vs committed" hasAll="false">
    <hierarchy name="H1">
      <level name="status" displayName="Delivery status" sourceExpression="##class(Walkie.Lookup).DeliveryStatus(%source.committedTimeOfArrival,%source.actualTimeOfArrival)"/>
    </hierarchy>
  </dimension>
  <dimension name="committed" displayName="Committed arrival" type="time" sourceProperty="committedTimeOfArrival" hasAll="false">
    <hierarchy name="H1">
      <level name="week" timeFunction="WeekYear"/>
    </hierarchy>
  </dimension>
  <listing name="Shipments" fieldList="uid,supplierId,status,committedTimeOfArrival,actualTimeOfArrival,estimatedTimeOfArrival"/>
</cube>
}

}
