/// Task 3: modelled indoor humidity per zone and hour. Backs WalkieDampZoneHours.
Class Walkie.Cube.ZoneHumidity Extends %DeepSee.CubeDefinition [ DependsOn = Walkie.Data.ZoneHour ]
{

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="WalkieZoneHumidity" displayName="Walkie: zone humidity" sourceClass="Walkie.Data.ZoneHour" countMeasureName="%COUNT">
  <dimension name="zone" displayName="Zone" hasAll="false">
    <hierarchy name="H1">
      <level name="name" displayName="Zone" sourceProperty="ZoneName"/>
    </hierarchy>
  </dimension>
  <dimension name="next48" displayName="Over limit, next 48 h" hasAll="false">
    <hierarchy name="H1">
      <level name="flag" displayName="Over limit, next 48 h" sourceExpression="$select(%source.Over48h:&quot;Yes&quot;,1:&quot;No&quot;)"/>
    </hierarchy>
  </dimension>
  <dimension name="hour" displayName="Hour" type="time" sourceProperty="HourStart" hasAll="false">
    <hierarchy name="H1">
      <level name="day" timeFunction="DayMonthYear"/>
    </hierarchy>
  </dimension>
  <measure name="rh" displayName="Indoor RH %" sourceProperty="IndoorRhPct" aggregate="MAX" type="number" scale="1"/>
</cube>
}

}
