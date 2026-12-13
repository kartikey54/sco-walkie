/// Warehouse zones (own dataset): how drafty each is and its humidity limit.
/// Indoor RH = 38 + DraftFactor x (outdoor RH - 38).
Class Walkie.Data.Zone Extends %Persistent
{

Property ZoneId As %String;

Property Name As %String(MAXLEN = 100);

Property DraftFactor As %Numeric(SCALE = 2);

Property RhLimitPct As %Numeric(SCALE = 1);

Index ZoneIdIdx On ZoneId [ Unique ];

}
