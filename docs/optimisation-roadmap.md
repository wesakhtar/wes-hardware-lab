# Post-baseline optimisation roadmap (documentation only)

B2 baseline preserved unchanged. No execution authorised.

## Software optimisation research matrix (after B2 baseline)
| Area | Question | Measure |
|---|---|---|
| Quantisation | Q4_K_M vs Q5/Q8 fit in 4GB | tok/s, quality rubric |
| Context/KV | 4k vs 8k, KV quant | VRAM, latency |
| Offload | GPU layers split | placement, tok/s |
| Runtime | Ollama vs llama.cpp | same prompts |
| Thinking | on/off | quality, tokens |

## 32GB comparison
Repeat baseline after RAM upgrade; gpt-oss-20b, Qwen3-Coder-30B-A3B.

## Experimental MoE
MoE experts in RAM, active params speed; only after 32GB evidence.
