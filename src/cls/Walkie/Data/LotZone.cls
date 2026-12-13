/// Which zone each inventory lot (SC_Data.ProductInventory.uid) sits in (own dataset).
Class Walkie.Data.LotZone Extends %Persistent
{

Property InventoryId As %String(MAXLEN = 64);

Property ZoneId As %String;

Index InventoryIdx On InventoryId [ Unique ];

Index ZoneIdx On ZoneId;

}
