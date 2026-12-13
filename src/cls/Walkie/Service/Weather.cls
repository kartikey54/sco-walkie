/// Contest task 3, data integration: every hour pulls the humidity forecast for the
/// warehouse, re-models the zones and raises or updates SCO humidity issues.
Class Walkie.Service.Weather Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

/// Pull the live forecast (1) or replay the recorded storm (0, offline demo).
Property LiveWeather As %Boolean [ InitialExpression = 1 ];

Parameter SETTINGS = "LiveWeather:Basic";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    set sc = $$$OK
    try {
        // the adapter also fires when the production starts: skip if refreshed in the last 20 minutes
        set last = $get(^Walkie("weatherRefreshed"))
        if (last '= "") && ($system.SQL.Functions.DATEDIFF("mi", last, $zdatetime($ztimestamp, 3, 1, 0)) < 20) quit
        set r = ##class(Walkie.Humidity).Refresh(..LiveWeather)
        $$$LOGINFO("Walkie weather refresh: "_$extract(r.%ToJSON(), 1, 1000))
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
