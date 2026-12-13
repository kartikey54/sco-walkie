/// Embedded Python entry points. The logic lives in plain Python (python/walkie, copied to
/// <mgr>/walkie/python by the installer); these methods only hand IRIS to it and return JSON.
Class Walkie.Py
{

ClassMethod BuildIndex(dataDir As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.build_index(iris, dataDir))
}

ClassMethod Retrieve(question As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.retrieve(iris, question))
}

ClassMethod RouterPlan(question As %String, hitsJson As %String, embedderName As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.router_plan(question, json.loads(hitsJson or "[]"), embedderName), default=str)
}

ClassMethod PlanMessages(question As %String, hitsJson As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.plan_messages(question, json.loads(hitsJson or "[]")))
}

ClassMethod PlanSchema() As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.prompts.PLAN_SCHEMA)
}

ClassMethod AcceptModelPlan(content As %String, routerPlanJson As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
plan, notes = g.accept_model_plan(iris, content, json.loads(routerPlanJson))
plan["notes"] = notes
return json.dumps(plan, default=str)
}

ClassMethod RunTool(tool As %String, argsJson As %String, question As %String, hitsJson As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.run_tool(iris, tool, json.loads(argsJson or "{}"), question, json.loads(hitsJson or "[]")), default=str)
}

ClassMethod AnswerMessages(question As %String, toolResultJson As %String, hitsJson As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.answer_messages(question, json.loads(toolResultJson), json.loads(hitsJson or "[]")))
}

ClassMethod Check(answer As %String, factsJson As %String, extraText As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return json.dumps(g.check(answer, json.loads(factsJson or "{}"), extraText or ""))
}

ClassMethod Chat(messagesJson As %String, url As %String, model As %String, provider As %String, apiKey As %String, schemaJson As %String, timeout As %Integer, maxTokens As %Integer) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
schema = json.loads(schemaJson) if schemaJson else None
return json.dumps(g.llm.chat(json.loads(messagesJson), url, model, provider=provider, api_key=apiKey or "", schema=schema, timeout=int(timeout or 60), max_tokens=int(maxTokens or 300)))
}

ClassMethod Ping(url As %String, provider As %String) As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
ok, detail = g.llm.ping(url, provider)
return json.dumps({"ok": ok, "detail": detail})
}

ClassMethod Embedder() As %String [ Language = python ]
{
import iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
return g.embedder(iris).name
}

ClassMethod DownloadModel() As %String [ Language = python ]
{
import json, iris
import sys
d = iris.cls("Walkie.Config").PythonDir()
if d not in sys.path:
    sys.path.insert(0, d)
from walkie import irisglue as g
try:
    got = g.embed.download(iris.cls("Walkie.Config").ModelDir())
    return json.dumps({"ok": True, "downloaded": got})
except Exception as e:
    return json.dumps({"ok": False, "error": str(e)[:300]})
}

}
