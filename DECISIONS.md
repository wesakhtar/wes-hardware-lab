# Decisions

- Qwen3.5-4B first test: best everyday fit at 16GB/4GB VRAM.
- gpt-oss-20b deferred to 32GB RAM (14GB download, MoE experts in RAM).
- Dense 14B+ rejected: full weights read from DDR4 each token, ~3-6 tok/s.
- LLMFit: useful detection/catalogue, ranking/speed not trusted uncalibrated.
- No Ollama account: local-only operation.
- B1 accepted complete despite 5.95GB postflight RAM vs 6GB gate.
