# Methodology

- Positive-validation gates (verify 4GB VRAM class, not merely exclude 8GB).
- Available RAM = Task Manager metric (Available MBytes), gate >=6GB.
- Available VRAM gate >=3GB; SSD gates 15GB preflight / 10GB postflight.
- Protected workloads (WSL2 etc.) snapshot only, never stopped.
- Controlled benchmarks: fixed prompts, num_ctx 4096/8192, think on/off,
  cold/warm loads, sampled peaks labelled sampled, done_reason recorded.
- Ownership-scoped cleanup: only models/jobs the script started.
