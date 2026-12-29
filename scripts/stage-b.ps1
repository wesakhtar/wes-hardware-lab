# WES Hardware Lab - STAGE B v4: Ollama + Qwen3.5-4B benchmark (PREPARED, HELD - DO NOT RUN)
# Run ONLY after Wes separately approves Ollama installation + model download.
# Controls: num_ctx 4096 then 8192, think=false then true, explicit cold/warm loads.
# Records: sampled peak RAM/VRAM (500ms), generation + prompt-processing tok/s,
# load time, placement (ollama ps), done_reason/truncation, response + thinking.
# Protects Muse Gadget, Ubuntu WSL2, BISCUIT: snapshots only, never stopped.
# Exact original prompts (ChatGPT via Crosswalk): anchors 1B maintenance 71.9 /
# extraction 71.1 tok/s; 3B 33.7 / 35.0 (Chrome Beta ITpris WebGPU, quant/ctx unknown).
# Extraction rubric: currency, numeric bounds, software names, JSON null for
# sponsorship (absent from advert), no invented data.
$MaintenancePrompt = 'Explain the difference between preventive maintenance, corrective maintenance and predictive maintenance. Give one wastewater pumping station example for each. Keep your answer under 200 words.'
$JsonExtractionPrompt = @'
Extract the job title, employer, location, salary, software requirements and sponsorship status from the following fictional job advertisement. Return a JSON object only. Use null for missing information. Do not invent anything.

Advertisement: South Coast Water is recruiting a Maintenance Planner in Bristol. Salary £45,000–£52,000 per annum. Candidates should have experience with SAP PM, Excel and preventive maintenance scheduling.
'@

$ErrorActionPreference = 'Stop'
$PSDefaultParameterValues['Out-File:Encoding'] = 'utf8'
$lab = "$env:USERPROFILE\Desktop\WES-Hardware-Lab"
$stageB = Join-Path $lab ('stage-b\run-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force $stageB | Out-Null
$summary = Join-Path $stageB 'stage-b-summary.txt'
"Stage B v4 run: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File $summary
$script:OwnedJobs = @()
$script:ModelOwned = $false

function Gate([bool]$ok, [string]$label, [string]$detail) {
  $line = '{0} | {1} | {2}' -f $(if ($ok) {'PASS'} else {'FAIL'}), $label, $detail
  Write-Host $line -ForegroundColor $(if ($ok) {'Green'} else {'Red'})
  $line | Out-File $summary -Append
  if (-not $ok) { throw "Stage B stopped at gate: $label" }
}
function Refresh-Path {
  $env:Path = [System.Environment]::GetEnvironmentVariable('Path','Machine') + ';' +
              [System.Environment]::GetEnvironmentVariable('Path','User')
}
function Assert-Resources([string]$when, [double]$minSsdGB) {
  # Unrounded RAM; positive GPU bounds. Preflight, after install/pull, before cold loads.
  $drive = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))
  $freeGB = $drive.Free / 1GB
  Gate ($freeGB -ge $minSsdGB) "SSD free >= $minSsdGB GB ($when)" "$([math]::Round($freeGB,2)) GB free"
  $gpuLine = (& nvidia-smi --query-gpu=name,memory.total,memory.used,memory.free --format=csv,noheader,nounits | Select-Object -First 1)
  Gate ($LASTEXITCODE -eq 0) "nvidia-smi query ($when)" "exit $LASTEXITCODE"
  $g = $gpuLine -split ',\s*'
  Gate ($g[0] -match '3050 Ti') "GPU is RTX 3050 Ti Laptop ($when)" $g[0]
  Gate ([int]$g[1] -ge 3500 -and [int]$g[1] -le 4500) "VRAM total 4GB class ($when)" "$($g[1]) MiB total"
  Gate ([int]$g[3] -ge 3072) "Available VRAM >= 3GB ($when)" "$($g[3]) MiB free, $($g[2]) MiB used"
  $osNow = Get-CimInstance Win32_OperatingSystem
  $ramFreeGB = $osNow.FreePhysicalMemory / 1MB
  Gate ($ramFreeGB -ge 6) "Available system RAM >= 6GB ($when)" "$([math]::Round($ramFreeGB,2)) GB free"
}
function Wait-OllamaApi {
  $deadline = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $deadline) {
    try {
      $v = Invoke-RestMethod -Uri 'http://localhost:11434/api/version' -TimeoutSec 5
      "Ollama API ready at localhost:11434, version $($v.version)" | Out-File $summary -Append
      return
    } catch { Start-Sleep -Seconds 2 }
  }
  throw 'Ollama API not ready at localhost:11434 within 60s'
}
function Invoke-Benchmark([string]$bodyJson) {
  # JSON via -ArgumentList/param. Only this owned job is stopped/removed.
  # Sampled peaks (500ms), not true peaks. Pressure abort is terminal.
  # Exclusive test ownership established immediately before dispatch (pre-existing
  # model already refused in B2): cleanup applies even if first request fails/aborts.
  $script:ModelOwned = $true
  $job = Start-Job -ArgumentList $bodyJson -ScriptBlock {
    param([string]$json)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    Invoke-RestMethod -Method Post -Uri 'http://localhost:11434/api/generate' `
      -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec 600
  }
  $script:OwnedJobs += $job
  $sampledPeakVram = 0; $sampledPeakRamUsedGB = 0; $result = $null
  try {
    # Baseline sample covers job startup.
    $used0 = [int]((& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | Select-Object -First 1))
    if ($LASTEXITCODE -ne 0) { throw "nvidia-smi sampler query failed at startup, exit $LASTEXITCODE" }
    $sampledPeakVram = $used0
    while ($job.State -eq 'Running') {
      $used = [int]((& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | Select-Object -First 1))
      if ($LASTEXITCODE -ne 0) { throw "nvidia-smi sampler query failed, exit $LASTEXITCODE; suite terminated." }
      if ($used -gt $sampledPeakVram) { $sampledPeakVram = $used }
      $os = Get-CimInstance Win32_OperatingSystem
      $ramUsed = ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB
      $ramFreeGB = $os.FreePhysicalMemory / 1MB
      if ($ramUsed -gt $sampledPeakRamUsedGB) { $sampledPeakRamUsedGB = $ramUsed }
      if ($ramFreeGB -lt 1.5) {
        Stop-Job $job -ErrorAction SilentlyContinue
        if ($script:ModelOwned) { ollama stop qwen3.5:4b 2>$null }
        throw "Memory-pressure abort: free RAM $([math]::Round($ramFreeGB,2)) GB; suite terminated, no subsequent loads."
      }
      Start-Sleep -Milliseconds 500
    }
    $result = Receive-Job $job -Wait
    if ($job.State -eq 'Failed') { throw "Benchmark request job failed: $($job.ChildJobs[0].JobStateInfo.Reason)" }
  } finally {
    if ($job.State -eq 'Running') { Stop-Job $job -ErrorAction SilentlyContinue }
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    $script:OwnedJobs = @($script:OwnedJobs | Where-Object { $_.Id -ne $job.Id })
  }
  [pscustomobject]@{ Result = $result; SampledPeakVramMiB = $sampledPeakVram
                     SampledPeakRamUsedGB = [math]::Round($sampledPeakRamUsedGB,2) }
}
function Save-ProtectedSnapshot([string]$file) {
  Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -match 'wsl|vmmem|biscuit|gadget' } |
    Select-Object ProcessName, Id | Format-Table -AutoSize | Out-String |
    Out-File (Join-Path $stageB $file)
}

try {
  Write-Host '=== B1. Preflight gates ===' -ForegroundColor Cyan
  Assert-Resources 'preflight' 15
  Gate ($MaintenancePrompt -match 'wastewater pumping station' -and $JsonExtractionPrompt -match 'South Coast Water') `
    'Exact original maintenance + JSON prompts present' 'Crosswalk wording'
  Save-ProtectedSnapshot 'preflight-protected-processes.txt'

  Write-Host '=== B2. Verify package, install Ollama, pull model ===' -ForegroundColor Cyan
  winget show --exact --id Ollama.Ollama --accept-source-agreements |
    Tee-Object (Join-Path $stageB 'winget-show-ollama.txt')
  Gate ($LASTEXITCODE -eq 0) 'winget package Ollama.Ollama exists' "exit $LASTEXITCODE"
  if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) {
    winget install --exact --id Ollama.Ollama --accept-source-agreements --accept-package-agreements |
      Tee-Object (Join-Path $stageB 'winget-install-ollama.txt')
    Gate ($LASTEXITCODE -eq 0) 'winget install Ollama.Ollama' "exit $LASTEXITCODE"
    Refresh-Path
  }
  Gate ($null -ne (Get-Command ollama -ErrorAction SilentlyContinue)) 'ollama on PATH' ''
  ollama --version | Tee-Object (Join-Path $stageB 'ollama-version.txt')
  Gate ($LASTEXITCODE -eq 0) 'ollama --version runs' "exit $LASTEXITCODE"
  Wait-OllamaApi
  $preloaded = (Invoke-RestMethod -Uri 'http://localhost:11434/api/ps' -TimeoutSec 10).models
  Gate (-not ($preloaded | Where-Object { $_.name -match 'qwen3.5' })) `
    'No pre-existing qwen3.5 instance (ownership)' 'refusing to stop a model this script did not load'
  ollama pull qwen3.5:4b
  Gate ($LASTEXITCODE -eq 0) 'Model qwen3.5:4b pulled' "exit $LASTEXITCODE"
  ollama show qwen3.5:4b | Tee-Object (Join-Path $stageB 'qwen3.5-4b-show.txt')
  Gate ($LASTEXITCODE -eq 0) 'ollama show qwen3.5:4b' "exit $LASTEXITCODE"
  Invoke-RestMethod -Method Post -Uri 'http://localhost:11434/api/show' `
    -Body (@{ model = 'qwen3.5:4b' } | ConvertTo-Json) -ContentType 'application/json' -TimeoutSec 30 |
    ConvertTo-Json -Depth 8 | Out-File (Join-Path $stageB 'qwen3.5-4b-api-show.json')
  Assert-Resources 'after install/pull' 10

  Write-Host '=== B3. Controlled benchmarks via local API ===' -ForegroundColor Cyan
  $runs = @(
    @{ Name='cold-ctx4096-thinkoff'; Ctx=4096; Think=$false; Cold=$true
       Prompt='In two sentences, explain what a critical path is in project planning.' }
    @{ Name='warm-ctx4096-thinkoff'; Ctx=4096; Think=$false; Cold=$false
       Prompt='In two sentences, explain what a critical path is in project planning.' }
    @{ Name='warm-ctx4096-thinkoff-coding'; Ctx=4096; Think=$false; Cold=$false
       Prompt='Write a Python function that returns the longest word in a sentence, with a one-line example.' }
    @{ Name='warm-ctx4096-thinkoff-maintenance'; Ctx=4096; Think=$false; Cold=$false
       Prompt=$MaintenancePrompt }
    @{ Name='warm-ctx4096-thinkoff-json-extraction'; Ctx=4096; Think=$false; Cold=$false
       Prompt=$JsonExtractionPrompt }
    @{ Name='cold-reload-ctx8192-thinkoff'; Ctx=8192; Think=$false; Cold=$true
       Prompt='In two sentences, explain what a critical path is in project planning.' }
    @{ Name='cold-ctx4096-thinkon'; Ctx=4096; Think=$true; Cold=$true
       Prompt='A programme has 120 activities. 30% are critical. How many are not critical? Answer with the number and one line of working.' }
  )
  foreach ($run in $runs) {
    if ($run.Cold) {
      if ($script:ModelOwned) {
        ollama stop qwen3.5:4b
        Gate ($LASTEXITCODE -eq 0) 'Unload owned model before cold load' "exit $LASTEXITCODE"
        $script:ModelOwned = $false
      }
      Start-Sleep -Seconds 3
      Assert-Resources "before cold load $($run.Name)" 10
    }
    $body = @{
      model = 'qwen3.5:4b'; prompt = $run.Prompt; stream = $false
      think = $run.Think; keep_alive = '10m'
      options = @{ num_ctx = $run.Ctx; num_predict = 256; temperature = 0 }
    } | ConvertTo-Json -Depth 4
    $measured = Invoke-Benchmark $body
    $r = $measured.Result
    $genTps = if ($r.eval_duration -gt 0) { [math]::Round($r.eval_count / ($r.eval_duration / 1e9), 1) } else { 0 }
    $promptTps = if ($r.prompt_eval_duration -gt 0) { [math]::Round($r.prompt_eval_count / ($r.prompt_eval_duration / 1e9), 1) } else { 0 }
    $ps = ollama ps | Out-String
    Gate ($LASTEXITCODE -eq 0) 'ollama ps placement captured' "exit $LASTEXITCODE"
    $record = [ordered]@{
      run = $run.Name; num_ctx = $run.Ctx; think = $run.Think; cold_load = $run.Cold
      generation_tok_s = $genTps; prompt_processing_tok_s = $promptTps
      eval_count = $r.eval_count; prompt_eval_count = $r.prompt_eval_count
      load_seconds = [math]::Round($r.load_duration / 1e9, 2)
      total_seconds = [math]::Round($r.total_duration / 1e9, 2)
      sampled_peak_vram_mib = $measured.SampledPeakVramMiB
      sampled_peak_system_ram_used_gb = $measured.SampledPeakRamUsedGB
      done_reason = $r.done_reason; truncated = ($r.done_reason -eq 'length')
      ollama_ps = $ps.Trim(); response = $r.response; thinking = $r.thinking
    }
    $record | ConvertTo-Json -Depth 4 | Out-File (Join-Path $stageB "bench-$($run.Name).json")
    $line = '{0} | gen {1} tok/s | prompt {2} tok/s | sampled peak VRAM {3} MiB | sampled peak RAM used {4} GB | done_reason {5}' -f `
      $run.Name, $genTps, $promptTps, $measured.SampledPeakVramMiB, $measured.SampledPeakRamUsedGB, $r.done_reason
    Write-Host $line -ForegroundColor Cyan
    $line | Out-File $summary -Append
    Gate ($genTps -gt 0) "Benchmark $($run.Name) produced tokens" "$genTps tok/s"
  }

  'STAGE B: ALL GATES PASS' | Tee-Object $summary -Append
  Write-Host "=== STAGE B DONE. Outputs in $stageB - tell Mate 'Stage B done'. ===" -ForegroundColor Green
}
catch {
  "STAGE B STOPPED: $($_.Exception.Message)" | Tee-Object $summary -Append
  Write-Host "Stage B stopped: $($_.Exception.Message)" -ForegroundColor Red
}
finally {
  # Cleanup scoped to owned jobs/model only; protected services never stopped.
  if ($script:ModelOwned -and (Get-Command ollama -ErrorAction SilentlyContinue)) {
    ollama stop qwen3.5:4b 2>$null
    $deadline = (Get-Date).AddSeconds(30); $unloaded = $false
    while ((Get-Date) -lt $deadline) {
      try {
        $loaded = (Invoke-RestMethod -Uri 'http://localhost:11434/api/ps' -TimeoutSec 5).models
        if (-not ($loaded | Where-Object { $_.name -match 'qwen3.5' })) { $unloaded = $true; break }
      } catch { break }
      Start-Sleep -Seconds 2
    }
    "Cleanup: owned qwen3.5:4b unload requested; verified unloaded = $unloaded." | Out-File $summary -Append
  }
  foreach ($job in @($script:OwnedJobs)) {
    if ($job.State -eq 'Running') { Stop-Job $job -ErrorAction SilentlyContinue }
    Remove-Job $job -Force -ErrorAction SilentlyContinue
  }
  'Cleanup: owned jobs removed.' | Out-File $summary -Append
  Save-ProtectedSnapshot 'postflight-protected-processes.txt'
  'Protected-workload postflight snapshot recorded; nothing was stopped.' | Out-File $summary -Append
}
