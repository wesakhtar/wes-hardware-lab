# Architecture (proposed, not executed)
Owner approval -> resource gates -> Ollama localhost -> model ->
bench JSON (tok/s, placement, sampled peaks, done_reason).
Protected WSL2 is snapshot-only, separate from execution.
Quantisation claims only where verified from model metadata.
