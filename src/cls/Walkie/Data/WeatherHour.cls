/// Hourly outdoor weather at the warehouse (Open-Meteo forecast, or the recorded fixture offline).
Class Walkie.Data.WeatherHour Extends %Persistent
{

Property HourStart As %TimeStamp;

Property OutdoorRhPct As %Numeric(SCALE = 1);

Property TempC As %Numeric(SCALE = 1);

Property PrecipMm As %Numeric(SCALE = 2);

/// open-meteo or fixture
Property Source As %String;

Property FetchedAt As %TimeStamp;

Index HourIdx On HourStart [ Unique ];

}
