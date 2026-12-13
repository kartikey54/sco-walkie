/// One-step setup, run by the IPM module (module.xml) and so by the Docker build:
///   do ##class(Walkie.Setup.Installer).Run("/usr/irissys/mgr/walkie/")
/// 1. contest snapshot into SC_Data (downloaded from sc-developer-contest-setup; skipped if loaded)
/// 2. Walkie dataset (zones, lot locations) into Walkie_Data
/// 3. sentence-embedding model (all-MiniLM-L6-v2, ONNX), else the hashing fallback
/// 4. IRIS Vector Search index: handbook, intent examples, SCO names and spoken aliases
/// 5. web apps /walkie (phone page) and /walkie/api (REST)
/// 6. SCO production items: Walkie.Ask, Walkie.Agent, Walkie.Retriever, Walkie.LLM, Walkie.Tools, Walkie.Guard, Walkie.Weather
/// 7. humidity refresh (forecast, zone model, SCO issues), cubes, Business KPIs
Class Walkie.Setup.Installer
{

Parameter WEBAPP = "/walkie";

Parameter APIAPP = "/walkie/api";

Parameter ROLE = "WalkieApp";

Parameter CUBES = "WalkieSupplierDelivery,WalkieLotExpiry,WalkieSalesOrders,WalkieSalesLines,WalkieZoneHumidity,WalkieTurns";

ClassMethod Run(appDir As %String, liveWeather As %Boolean = 1) As %Status
{
    set sc = $$$OK
    // IPM runs this inside a transaction; SCO and interoperability APIs commit on their own,
    // so remember the level and restore it before returning
    set tlevel = $tlevel
    try {
        set appDir = ##class(%File).NormalizeDirectory(appDir)
        set ^Walkie("appDir") = appDir
        write "Walkie setup from ", appDir, !

        write "1/7 contest snapshot: "
        &sql(SELECT COUNT(*) INTO :n FROM SC_Data.SalesOrder)
        if n < 100 {
            set dir = appDir_"cache/dataset/"
            set dl = {}.%FromJSON(##class(Walkie.Setup.Loader).Download(dir))
            write dl.%ToJSON(), !, "    "
            if dl.failed.%Size() { $$$ThrowStatus($$$ERROR($$$GeneralError, "dataset download failed: "_dl.failed.%ToJSON())) }
            write ##class(Walkie.Setup.Loader).LoadContest(dir), !
        } else {
            write "already in SC_Data (", n, " sales orders), not reloaded", !
        }

        write "2/7 own dataset: ", ##class(Walkie.Setup.Loader).LoadOwn(appDir_"data/walkie/"), !

        write "3/7 embedding model: "
        set m = {}.%FromJSON(##class(Walkie.Py).DownloadModel())
        write m.%ToJSON(), " -> ", ##class(Walkie.Py).Embedder(), !

        write "4/7 vector index: ", ##class(Walkie.Py).BuildIndex(appDir_"data/walkie/"), !

        write "5/7 web apps", !
        set s = ..WebApps(appDir_"web/")
        if 's { write "    ", $system.Status.GetErrorText(s), ! set sc = $system.Status.AppendStatus(sc, s) }

        write "6/7 production items: "
        set s = ##class(Walkie.Setup.Production).Install()
        write $select(s: "ok", 1: $system.Status.GetErrorText(s)), !
        set:'s sc = $system.Status.AppendStatus(sc, s)

        write "7/7 humidity, cubes, KPIs", !
        set h = ##class(Walkie.Humidity).Refresh(liveWeather)
        write "    humidity: ", h.weather.%ToJSON(), ", ", h.zoneHours, " zone-hours, ", h.issues.%Size(), " issues", !
        for i = 1:1:$length(..#CUBES, ",") {
            set cube = $piece(..#CUBES, ",", i)
            set s = ##class(%DeepSee.Utils).%BuildCube(cube, 0, 0)
            write "    cube ", cube, ": ", $select(s: "ok", 1: $system.Status.GetErrorText(s)), !
        }
        write "    KPIs: ", ##class(Walkie.Setup.KPIs).Install().%ToJSON(), !
        set s = ..Analytics()
        write "    IRIS BI dashboards (folder Walkie): ", $select(s: "ok", 1: $system.Status.GetErrorText(s)), !
        &sql(SELECT COUNT(*) INTO :p FROM Walkie_Data.Passage)
        if p = 0 { $$$ThrowStatus($$$ERROR($$$GeneralError, "the vector index is empty")) }
        write "Done. Open http://localhost:52790/walkie/index.html (Docker) or http://<host>:<port>/walkie/index.html", !
    } catch ex {
        set sc = ex.AsStatus()
        write "Setup failed: ", $system.Status.GetErrorText(sc), !
    }
    while $tlevel < tlevel { tstart }
    quit sc
}

/// The pivots and dashboards are folder items created when Walkie.BI.Library compiles (after the
/// cubes exist). SCO ships /csp/<ns> with Analytics turned off, so the IRIS BI pages answer 403
/// until the web application's "Analytics" (DeepSeeEnabled) box is ticked.
ClassMethod Analytics() As %Status
{
    set ns = $namespace
    set sc = $system.OBJ.Compile("Walkie.BI.Library", "ck-d")
    new $namespace
    set $namespace = "%SYS"
    set app = $zconvert("/csp/"_ns, "L")
    if ##class(Security.Applications).Exists(app) {
        kill p
        set s = ##class(Security.Applications).Get(app, .p)
        if s && 'p("DeepSeeEnabled") {
            kill q
            set q("DeepSeeEnabled") = 1
            set s = ##class(Security.Applications).Modify(app, .q)
        }
        set:'s sc = $system.Status.AppendStatus(sc, s)
    }
    quit sc
}

/// Web applications: the phone page (static files) and the REST API, unauthenticated for the
/// demo, both limited to one narrow role.
ClassMethod WebApps(webDir As %String) As %Status
{
    set ns = $namespace
    new $namespace
    set $namespace = "%SYS"
    set sc = $$$OK
    set resources = "%DB_"_ns_":RW,%DB_IRISLIB:R,%DB_IRISTEMP:RW,%DeepSee_Portal:U"
    if '##class(Security.Roles).Exists(..#ROLE) {
        set sc = ##class(Security.Roles).Create(..#ROLE, "Walkie page and API", resources)
    } else {
        set p("Resources") = resources
        set sc = ##class(Security.Roles).Modify(..#ROLE, .p)
    }
    quit:'sc sc

    set target = ##class(%File).NormalizeDirectory($system.Util.ManagerDirectory()_"walkie/web")
    set webDir = ##class(%File).NormalizeDirectory(webDir)
    if webDir '= target {
        do ##class(%File).CreateDirectoryChain(target)
        set rs = ##class(%File).FileSetFunc(webDir)
        while rs.%Next() {
            continue:rs.Type'="F"
            do ##class(%File).CopyFile(rs.Name, target_rs.ItemName, 1)
        }
    }

    set $namespace = ns
    for stmt = "GRANT SELECT ON SCHEMA SC_Data TO "_..#ROLE,
               "GRANT SELECT, INSERT, UPDATE ON SC_Data.Issue TO "_..#ROLE,
               "GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA Walkie_Data TO "_..#ROLE,
               "GRANT SELECT ON SCHEMA Walkie_Msg TO "_..#ROLE,
               "GRANT SELECT ON Ens.MessageHeader TO "_..#ROLE {
        set r = ##class(%SQL.Statement).%ExecDirect(, stmt)
        write:r.%SQLCODE<0 "    ", stmt, ": ", r.%Message, !
    }
    set $namespace = "%SYS"

    kill props
    set props("NameSpace") = ns, props("Path") = target, props("Description") = "Walkie phone page"
    set props("AutheEnabled") = 64, props("MatchRoles") = ":"_..#ROLE, props("CookiePath") = ..#WEBAPP_"/"
    set props("ServeFiles") = 1, props("Recurse") = 1, props("Enabled") = 1
    // static files only: no class or Zen pages run through the unauthenticated page application
    set props("CSPZENEnabled") = 0, props("IsNameSpaceDefault") = 0
    set sc = $select(##class(Security.Applications).Exists(..#WEBAPP): ##class(Security.Applications).Modify(..#WEBAPP, .props), 1: ##class(Security.Applications).Create(..#WEBAPP, .props))
    quit:'sc sc

    kill props
    set props("NameSpace") = ns, props("DispatchClass") = "Walkie.API.REST", props("Description") = "Walkie REST API"
    set props("AutheEnabled") = 64, props("MatchRoles") = ":"_..#ROLE, props("Enabled") = 1
    set sc = $select(##class(Security.Applications).Exists(..#APIAPP): ##class(Security.Applications).Modify(..#APIAPP, .props), 1: ##class(Security.Applications).Create(..#APIAPP, .props))
    quit sc
}

}
