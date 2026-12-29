# WES Hardware Lab
## Problem
What local AI is actually usable on a laptop with 4GB VRAM and 16GB RAM,
without cloud services?
## Hardware (reported; verify before publication)
HP Victus, Intel Core i5-11400H (6C/12T), NVIDIA RTX 3050 Ti Laptop GPU
4GB VRAM, 16GB DDR4-3200 (32GB planned, conditional), 512GB NVMe,
Windows 11 + Ubuntu WSL2.
## Methodology
Positive pass/fail resource gates before any install or inference;
measured results labelled separately from estimates and browser anchors;
exact prompts retained; sampled peaks labelled sampled; ownership-scoped
cleanup; protected workloads never interrupted.
## Results so far (measured)
- LLMFit 1.1.27 validated 4.0GB VRAM; simulated available RAM assumed 90% of total, optimistic vs measured.
- Ollama 0.40.26 reported installed; qwen3.5:4b (4.2B, Q4_K_M, ~3.3GB) reported downloaded and verified (later evidence supersedes earlier no-install state); no native inference run yet.
- Browser anchors (Chrome Beta, ITpris WebGPU lab, RTX 3050 Ti selected,
  quantisation/context unknown, sample counts unknown): Llama 3.2 1B 71.5 tok/s reported warm average,
  3B up to ~35 tok/s reported peak. Not comparable with native inference.
## Limitations
4GB VRAM constrains full-GPU model size; larger models need partial offload, so speed depends on placement; 32GB RAM buys offload headroom, not GPU speed.
Native benchmark pipeline is proposed, not executed. Public stage-b script
v4 is unvalidated - do not run; v5 held pending parse check.
## Reproducibility
Scripts in scripts/; gates: >=6GB available RAM, >=3GB free VRAM.
## Engineering relevance
Constrained-hardware evaluation, maintenance-planning extraction tasks,
asset-management document workflows.
