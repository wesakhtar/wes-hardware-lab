# WES Hardware Lab

Evidence-first local-AI benchmarking on constrained hardware.

**Hardware:** HP Victus · Intel Core i5-11400H (6C/12T) · NVIDIA RTX 3050 Ti
Laptop GPU (4GB VRAM) · 16GB DDR4-3200 (32GB planned) · 512GB NVMe · Windows + WSL2

## Method
Staged, gated experiments. Each stage needs explicit owner approval.
Safety gates check available RAM/VRAM/SSD before any install or inference.
Estimates are labelled estimates; measurements are labelled with provenance.

## Progress
- **Stage A — LLMFit trial:** LLMFit 1.1.27 installed under gates; simulated
  available RAM (14.4GB @16GB, 28.8GB @32GB) vs actual (3.4GB free under load)
  documented. Rankings polluted by community fine-tunes; speed estimates
  inflated vs measured anchors. Shortlist families confirmed.
- **B0 — Script validation:** benchmark script parsed with PowerShell
  Parser::ParseInput, 0 errors, SHA-256 verified. Not executed.
- **B1 — Install + model:** Ollama 0.40.26 installed; Qwen3.5-4B (4.2B,
  Q4_K_M, vision projector) pulled and digest-verified. No inference.
  Postflight available RAM 5.95GB vs 6GB gate (marginal, noted).
- **B2 — Inference benchmarks:** pending owner approval.

## Browser anchors (not native inference)
Llama 3.2 1B ~71.5 tok/s, 3B ~35 tok/s in Chrome Beta WebGPU laboratory,
RTX 3050 Ti explicitly selected. Quantisation/context unverified.

## Model shortlist
Now (16GB): Qwen3.5-4B everyday; DeepSeek-R1-0528-Qwen3-8B reasoning;
Phi-4-mini speed; Qwen2.5-Coder-7B coding.
After 32GB: gpt-oss-20b, Qwen3-Coder-30B-A3B (MoE).
32GB buys MoE/offload headroom, not GPU speed; 4GB VRAM is the bottleneck.
