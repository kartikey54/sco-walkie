/// SCO issues Walkie creates: humidity alerts (task 3) and what Sam asks it to log by voice.
Class Walkie.Issues
{

/// Create or update one issue. A closed issue stays closed (Sam already dealt with it).
ClassMethod Upsert(uid As %String, category As %String, desc As %String, objType As %String, objId As %String, trigger As %String, severity As %Integer, urgency As %Integer, data As %DynamicObject) As %DynamicObject
{
    set id = ""
    &sql(SELECT ID INTO :id FROM SC_Data.Issue WHERE uid = :uid)
    set issue = $select(SQLCODE=0: ##class(SC.Data.Issue).%OpenId(id), 1: "")
    set new = '$isobject(issue)
    if 'new && (issue.status = "closed") {
        quit {"uid": (uid), "action": "left closed"}
    }
    if new {
        set issue = ##class(SC.Data.Issue).%New()
        set issue.uid = uid
        set issue.status = "open"
        set issue.triggerType = "externalEvent"
        set issue.source = ##class(Walkie.Config).#ISSUESOURCE
        set issue.issueCategory = category
    }
    // SCO keeps at most 128 characters of description and 512 of issueData
    set issue.description = $extract(desc, 1, 128)
    set issue.severity = severity
    set issue.urgency = urgency
    set issue.impactedObjectType = objType
    set issue.impactedObjectId = objId
    set issue.triggerObjectId = $extract(trigger, 1, 64)
    set issue.issueRegion = ##class(Walkie.Config).#WAREHOUSE
    set issue.issueData = $extract(data.%ToJSON(), 1, 512)
    set sc = issue.%Save()
    quit {"uid": (uid), "action": ($select(new: "created", 1: "updated")), "saved": ($select(sc: 1, 1: $system.Status.GetErrorText(sc))), "description": (issue.description)}
}

/// Sam confirmed "log this": an issue with his words, linked to the conversation turn.
ClassMethod FromVoice(note As %String, turnId As %Integer = "", subject As %String = "") As %DynamicObject
{
    set note = $zstrip(note, "<>W")
    quit:note="" {"error": "empty note"}
    set uid = "WK-NOTE-"_$translate($zdatetime($ztimestamp, 8, 1, 3), ": .")
    set type = "Location", obj = ##class(Walkie.Config).#WAREHOUSE
    if subject '= "" {
        &sql(SELECT uid INTO :p FROM SC_Data.Product WHERE uid = :subject)
        if SQLCODE = 0 { set type = "Product", obj = subject }
        &sql(SELECT uid INTO :s FROM SC_Data.Supplier WHERE uid = :subject)
        if SQLCODE = 0 { set type = "Supplier", obj = subject }
    }
    set data = {"note": (note), "turnId": (turnId), "loggedBy": "Walkie (voice)"}
    quit ..Upsert(uid, "Floor report", "Floor report: "_note, type, obj, subject, 3, 2, data)
}

/// Open Walkie issues, newest first.
ClassMethod List() As %DynamicArray
{
    set out = []
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, issueCategory, description, severity, urgency, status, recordCreatedTime FROM SC_Data.Issue WHERE source = ? AND status <> 'closed' ORDER BY recordCreatedTime DESC", ##class(Walkie.Config).#ISSUESOURCE)
    while rs.%Next() {
        do out.%Push({"uid": (rs.uid), "category": (rs.issueCategory), "description": (rs.description), "severity": (+rs.severity), "urgency": (+rs.urgency), "status": (rs.status), "created": (rs.recordCreatedTime)})
    }
    quit out
}

}
