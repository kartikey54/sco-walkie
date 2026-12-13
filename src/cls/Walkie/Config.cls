/// Settings shared by every Walkie class.
Class Walkie.Config
{

/// The contest snapshot is "as of Friday, December 11, 2026": Sam's today for the data.
/// (Weather is live: the humidity forecast is always for the real next 48 hours.)
Parameter ASOF = "2026-12-11";

Parameter WAREHOUSE = "LOC-WARE-001";

/// A lot must still have this many days of shelf life to be picked (contest task 2).
Parameter MINSHIPDAYS = 21;

/// A supplier delivery within this many hours of the committed arrival counts as on time.
Parameter GRACEHOURS = 8;

Parameter ISSUESOURCE = "Walkie";

/// The contest dataset (sc-developer-contest-setup, MIT), pinned to one commit.
Parameter DATASETURL = "https://raw.githubusercontent.com/isc-chlangle/sc-developer-contest-setup/90f15b90705043aab2cd79092db925acc3604a62/dataset/";

/// Production item names (Visual Trace shows these).
Parameter SERVICE = "Walkie.Ask";

Parameter AGENT = "Walkie.Agent";

ClassMethod AppDir() As %String
{
    quit $get(^Walkie("appDir"), ##class(%File).NormalizeDirectory($system.Util.ManagerDirectory()_"walkie"))
}

ClassMethod PythonDir() As %String
{
    quit ##class(%File).NormalizeDirectory(..AppDir()_"python")
}

ClassMethod ModelDir() As %String
{
    quit ##class(%File).NormalizeDirectory(..AppDir()_"model")
}

ClassMethod AsOf() As %String
{
    quit $get(^Walkie("asOf"), ..#ASOF)
}

/// Settings the Python tools read, as JSON.
ClassMethod Json() As %String
{
    quit {"asOf": (..AsOf()), "warehouse": (..#WAREHOUSE), "minShipDays": (..#MINSHIPDAYS), "graceHours": (..#GRACEHOURS), "issueSource": (..#ISSUESOURCE)}.%ToJSON()
}

ClassMethod DatasetUrl() As %String
{
    quit ..#DATASETURL
}

}
