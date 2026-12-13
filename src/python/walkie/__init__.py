"""Walkie: a local, traceable voice assistant for Sam's warehouse on InterSystems SCO.

Plain-Python core (no IRIS import here) so it can be unit tested outside IRIS:
  embed   sentence embeddings (ONNX MiniLM, or a hashing fallback with no download)
  router  deterministic planner: question + vector hits -> tool + arguments
  llm     tiny client for Ollama or any OpenAI-compatible endpoint (urllib only)
  guard   grounding check: every number and lot id in an answer must come from the facts
  tools   the warehouse tools (supplier on-time, next lot, humidity, ...), SQL in, facts out
  prompts system prompts for planning and for the spoken answer
"""

__version__ = "1.0.0"
