/// Business KPIs registered with SCO's KPI service (the same JSON that
/// POST /api/SC/scbi/v1/kpi/definitions accepts). Values: GET /api/SC/scbi/v1/kpi/values/{name}.
/// Tasks 1, 3 and 4 of the contest, plus two KPIs about the assistant itself.
Class Walkie.Setup.KPIs
{

XData Definitions [ MimeType = application/json ]
{
[
  {
    "name": "WalkieSupplierOnTime",
    "label": "Supplier on-time delivery",
    "description": "Delivered supply shipments that arrived by the committed time (8 h grace), share of all delivered",
    "type": "Supplier performance",
    "baseObject": "SupplyShipment",
    "status": "active",
    "watchingThreshold": 80,
    "warningThreshold": 65,
    "deepseeKpiSpec": {
      "cube": "WalkieSupplierDelivery",
      "kpiMeasure": "%COUNT",
      "valueType": "percentage",
      "baseConditions": ["{[delivery].[H1].[status].&[OnTime],[delivery].[H1].[status].&[Late]}"],
      "kpiConditions": ["[delivery].[H1].[status].&[OnTime]"],
      "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieExpiringStockPct",
    "label": "Stock expiring within 21 days",
    "description": "Units in lots that expire within 21 days of the snapshot day, share of all units",
    "type": "Inventory",
    "baseObject": "ProductInventory",
    "status": "active",
    "watchingThreshold": 5,
    "warningThreshold": 10,
    "deepseeKpiSpec": {
      "cube": "WalkieLotExpiry",
      "kpiMeasure": "units",
      "valueType": "percentage",
      "baseConditions": [],
      "kpiConditions": ["[expiry].[H1].[band].&[Within 21 days]"],
      "kpiDimensions": [{"name": "item", "label": "Item", "cubeDimension": "[item].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieLateStoreOrders",
    "label": "Late store orders",
    "description": "Open store orders past their committed ship date",
    "type": "Customer service",
    "baseObject": "SalesOrder",
    "status": "active",
    "watchingThreshold": 5,
    "warningThreshold": 15,
    "deepseeKpiSpec": {
      "cube": "WalkieSalesOrders",
      "kpiMeasure": "%COUNT",
      "valueType": "raw",
      "kpiConditions": ["[lateness].[H1].[band].&[Late]"],
      "kpiDimensions": [{"name": "customer", "label": "Customer", "cubeDimension": "[customer].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieRevenue",
    "label": "Revenue by basket (USD)",
    "description": "Sales order line value by gift basket",
    "type": "Sales",
    "baseObject": "SalesOrderLine",
    "status": "active",
    "deepseeKpiSpec": {
      "cube": "WalkieSalesLines",
      "kpiMeasure": "revenue",
      "valueType": "raw",
      "kpiConditions": [],
      "kpiDimensions": [{"name": "basket", "label": "Basket", "cubeDimension": "[product].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieDampZoneHours",
    "label": "Zone-hours over the humidity limit, next 48 h",
    "description": "Forecast hours in which a warehouse zone's modelled humidity is over its limit",
    "type": "Inventory",
    "baseObject": "Location",
    "status": "active",
    "watchingThreshold": 1,
    "warningThreshold": 6,
    "deepseeKpiSpec": {
      "cube": "WalkieZoneHumidity",
      "kpiMeasure": "%COUNT",
      "valueType": "raw",
      "kpiConditions": ["[next48].[H1].[flag].&[Yes]"],
      "kpiDimensions": [{"name": "zone", "label": "Zone", "cubeDimension": "[zone].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieGroundedPct",
    "label": "Assistant answers grounded in SCO data",
    "description": "Share of Walkie answers whose every number, lot and date was found in the tool's facts",
    "type": "Assistant",
    "baseObject": "Issue",
    "status": "active",
    "watchingThreshold": 95,
    "warningThreshold": 90,
    "deepseeKpiSpec": {
      "cube": "WalkieTurns",
      "kpiMeasure": "%COUNT",
      "valueType": "percentage",
      "baseConditions": [],
      "kpiConditions": ["[grounded].[H1].[flag].&[Yes]"],
      "kpiDimensions": [{"name": "tool", "label": "Tool", "cubeDimension": "[tool].[H1].[name]"}]
    }
  },
  {
    "name": "WalkieAnswerSeconds",
    "label": "Assistant answer time (s, average)",
    "description": "Average seconds from question to answer, all steps included",
    "type": "Assistant",
    "baseObject": "Issue",
    "status": "active",
    "deepseeKpiSpec": {
      "cube": "WalkieTurns",
      "kpiMeasure": "seconds",
      "valueType": "raw",
      "kpiConditions": [],
      "kpiDimensions": [{"name": "tool", "label": "Tool", "cubeDimension": "[tool].[H1].[name]"}]
    }
  }
]
}

/// Create or replace every definition. Returns a JSON summary.
ClassMethod Install() As %DynamicArray
{
    set out = []
    set defs = ##class(%DynamicArray).%FromJSON(##class(%Dictionary.CompiledXData).%OpenId($classname()_"||Definitions").Data)
    set impl = ##class(SC.Core.API.KPI.KpiApiImpl).%New()
    set iter = defs.%GetIterator()
    while iter.%GetNext(.i, .def) {
        set r = {"name": (def.name)}
        try {
            if ..Exists(def.name) {
                do impl.UpdateKpiDefinition(def.name, def)
                set r.action = "updated"
            } else {
                do impl.CreateKpiDefinition(def)
                set r.action = "created"
            }
            set r.ok = ..Exists(def.name)
        } catch ex {
            set r.ok = 0, r.error = ex.DisplayString()
        }
        do out.%Push(r)
    }
    quit out
}

ClassMethod Exists(name As %String) As %Boolean
{
    &sql(SELECT ID INTO :id FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = :name)
    quit SQLCODE = 0
}

}
