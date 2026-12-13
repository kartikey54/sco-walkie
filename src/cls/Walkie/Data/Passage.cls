/// What IRIS Vector Search searches: handbook sections, intent examples, and the names and
/// spoken aliases of every product, supplier and customer (Kind says which).
/// Embedding: all-MiniLM-L6-v2, 384 dimensions, L2-normalised (or the hashing fallback).
Class Walkie.Data.Passage Extends %Persistent
{

Property Kind As %String(VALUELIST = ",handbook,intent,product,supplier,customer");

/// Tool name for intents, SCO uid for entities, section id for the handbook.
Property Ref As %String(MAXLEN = 200);

Property Title As %String(MAXLEN = 300);

Property Text As %String(MAXLEN = 4000);

Property Embedding As %Vector(DATATYPE = "DOUBLE", LEN = 384);

Index KindIdx On Kind;

}
