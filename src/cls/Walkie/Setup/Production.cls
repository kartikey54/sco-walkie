/// Adds the Walkie items to the running SCO production (SCO runs one production per namespace).
/// Model settings come from the environment at install time (docker-compose.yml) and can be
/// changed later on the Walkie.LLM item in the Management Portal.
Class Walkie.Setup.Production
{

ClassMethod Install() As %Status
{
    set sc = $$$OK
    try {
        set prodName = ##class(Ens.Director).GetActiveProductionName()
        set:prodName="" prodName = "SC.Core.BP.SCDefaultProduction"
        set prod = ##class(Ens.Config.Production).%OpenId(prodName)
        if '$isobject(prod) { set sc = $$$ERROR($$$GeneralError, "no production "_prodName) quit }
        kill have
        for i = 1:1:prod.Items.Count() { set have(prod.Items.GetAt(i).Name) = i }

        set env("Provider") = $system.Util.GetEnviron("WALKIE_LLM_PROVIDER")
        set env("URL") = $system.Util.GetEnviron("WALKIE_LLM_URL")
        set env("Model") = $system.Util.GetEnviron("WALKIE_LLM_MODEL")
        set env("Planner") = $system.Util.GetEnviron("WALKIE_PLANNER")

        set items = $listbuild(
            $listbuild("Walkie.Ask", "Walkie.Service.Ask", 0, "Walkie: Sam's questions from the REST API (one session each)"),
            $listbuild("Walkie.Agent", "Walkie.Process.Agent", 2, "Walkie: retrieve, plan, run tool, answer, guard"),
            $listbuild("Walkie.Retriever", "Walkie.Operation.Retriever", 1, "Walkie: IRIS Vector Search over handbook, intents and SCO entities"),
            $listbuild("Walkie.LLM", "Walkie.Operation.LLM", 1, "Walkie: language model (local Ollama by default)"),
            $listbuild("Walkie.Tools", "Walkie.Operation.Tools", 1, "Walkie: warehouse tools on SC_Data"),
            $listbuild("Walkie.Guard", "Walkie.Operation.Guard", 1, "Walkie: grounding check of the model's answer"),
            $listbuild("Walkie.Weather", "Walkie.Service.Weather", 1, "Walkie: hourly humidity forecast, zone model, SCO humidity issues"))
        set changed = 0
        for k = 1:1:$listlength(items) {
            set def = $list(items, k)
            set name = $list(def, 1)
            if $data(have(name), idx) {
                set item = prod.Items.GetAt(idx)
            } else {
                set item = ##class(Ens.Config.Item).%New()
                set item.Name = name, item.ClassName = $list(def, 2), item.PoolSize = $list(def, 3), item.Enabled = 1
                set item.Comment = $list(def, 4)
                do prod.Items.Insert(item)
                set changed = 1
            }
            if name = "Walkie.Weather" { do ..Set(item, "Adapter", "CallInterval", 3600) set changed = 1 }
            if name = "Walkie.LLM" {
                for s = "Provider", "URL", "Model" { if env(s) '= "" { do ..Set(item, "Host", s, env(s)) set changed = 1 } }
            }
            if (name = "Walkie.Agent") && (env("Planner") '= "") { do ..Set(item, "Host", "Planner", env("Planner")) set changed = 1 }
        }
        if changed {
            set sc = prod.%Save()
            quit:'sc
            set sc = prod.SaveToClass()
            quit:'sc
        }
        if ##class(Ens.Director).IsProductionRunning() {
            set sc = ##class(Ens.Director).UpdateProduction(120, 1)
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

ClassMethod Set(item As Ens.Config.Item, target As %String, name As %String, value As %String)
{
    set found = 0
    for i = 1:1:item.Settings.Count() {
        set s = item.Settings.GetAt(i)
        if (s.Name = name) && (s.Target = target) { set s.Value = value, found = 1 quit }
    }
    quit:found
    set s = ##class(Ens.Config.Setting).%New()
    set s.Name = name, s.Target = target, s.Value = value
    do item.Settings.Insert(s)
}

/// The model the assistant uses now: {provider, url, model}
ClassMethod LLMSettings() As %DynamicObject
{
    set o = {"provider": "ollama", "url": "http://ollama:11434", "model": "qwen3:1.7b"}
    set prodName = ##class(Ens.Director).GetActiveProductionName()
    set prod = ##class(Ens.Config.Production).%OpenId(prodName)
    quit:'$isobject(prod) o
    for i = 1:1:prod.Items.Count() {
        set item = prod.Items.GetAt(i)
        continue:item.Name'="Walkie.LLM"
        for j = 1:1:item.Settings.Count() {
            set s = item.Settings.GetAt(j)
            set:s.Name="Provider" o.provider = s.Value
            set:s.Name="URL" o.url = s.Value
            set:s.Name="Model" o.model = s.Value
        }
    }
    quit o
}

}
