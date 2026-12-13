/// Modelled indoor humidity per zone and forecast hour (rebuilt on every weather refresh).
/// Source of the WalkieZoneHumidity cube and the humidity Business KPI.
Class Walkie.Data.ZoneHour Extends %Persistent
{

Property ZoneId As %String;

Property ZoneName As %String(MAXLEN = 100);

Property HourStart As %TimeStamp;

Property IndoorRhPct As %Numeric(SCALE = 1);

Property LimitPct As %Numeric(SCALE = 1);

/// 1 when IndoorRhPct is over LimitPct
Property Over As %Boolean;

Property Over48h As %Boolean;

Index ZoneHourIdx On (ZoneId, HourStart);

}
