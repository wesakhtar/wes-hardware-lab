# WES Hardware Lab — STAGE A: preflight + LLMFit only (revised 29 Dec 2026)
# Paste this whole block into PowerShell on the Victus and press Enter.
# Does: read-only preflight -> pass/fail gates -> install LLMFit (winget) ->
#       verify detection -> export recommendations (16GB & 32GB x general/coding/reasoning).
# Does NOT: install Ollama, download any model, run llmfit serve/bench/share,
#           stop/shut down Ubuntu WSL2, Muse Gadget, BISCUIT, or any service.
# Verified against official docs 29 Dec 2026:
#   winget id AlexsJones.llmfit; llmfit doctor --no-update-check; llmfit --json system;
#   llmfit --memory=4G --ram=16G --cpu-cores=6 --max-context 8192 recommend --json --use-case <case> --limit 10
#   (github.com/AlexsJones/llmfit docs/cli.md)

$ErrorActionPreference = 'Stop'
$lab = "$env:USERPROFILE\Desktop\WES-Hardware-Lab"
$stageA = Join-Path $lab 'stage-a'
New-Item -ItemType Directory -Force $stageA | Out-Null
$summary = Join-Path $stageA 'stage-a-summary.txt'
"Stage A run: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File $summary

function Gate([bool]$ok, [string]$label, [string]$detail) {
  $line = '{0} | {1} | {2}' -f $(if ($ok) {'PASS'} else {'FAIL'}), $label, $detail
  Write-Host $line -ForegroundColor $(if ($ok) {'Green'} else {'Red'})
  $line | Out-File $summary -Append
  if (-not $ok) { throw "Stage A stopped at gate: $label" }
}
function Refresh-Path {
  $env:Path = [System.Environment]::GetEnvironmentVariable('Path','Machine') + ';' +
              [System.Environment]::GetEnvironmentVariable('Path','User')
}
$script:LlmfitInstalled = $false
function Find-VramValues($node, [string]$path) {
  # Recursively collect numeric fields whose name indicates GPU VRAM capacity.
  $found = @()
  if ($null -eq $node) { return $found }
  if ($node -is [System.Array]) {
    for ($i = 0; $i -lt $node.Count; $i++) { $found += Find-VramValues $node[$i] "$path[$i]" }
    return $found
  }
  if ($node -is [pscustomobject]) {
    foreach ($prop in $node.PSObject.Properties) {
      $childPath = if ($path) { "$path.$($prop.Name)" } else { $prop.Name }
      $isVramField = ($prop.Name -match '(?i)vram') -or
                     ($prop.Name -match '(?i)gpu' -and $prop.Name -match '(?i)memory|mem')
      $isCapacity  = ($prop.Name -notmatch '(?i)used|free|available|bandwidth|percent|util')
      if ($isVramField -and $isCapacity -and $prop.Value -is [ValueType]) {
        $found += [pscustomobject]@{ Path = $childPath; Value = [double]$prop.Value }
      } else {
        $found += Find-VramValues $prop.Value $childPath
      }
    }
  }
  return $found
}
function ConvertTo-GB([double]$value, [string]$path) {
  # Normalise by magnitude/name: bytes -> GB, MiB -> GB, otherwise assume GB.
  if ($path -match '(?i)byte') { return $value / 1GB }
  if ($value -gt 100000) { return $value / 1GB }        # bytes
  if ($value -gt 100)    { return $value / 1024 }       # MiB
  return $value                                          # already GB
}

try {
  Write-Host '=== A1. Read-only preflight ===' -ForegroundColor Cyan

  $os  = Get-CimInstance Win32_OperatingSystem
  $cs  = Get-CimInstance Win32_ComputerSystem
  $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
  $ramTotalGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
  $ramFreeGB  = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
  $drive = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))
  $freeGB = [math]::Round($drive.Free / 1GB, 1)

  $preflight = @(
    "OS: $($os.Caption) $($os.Version)"
    "CPU: $($cpu.Name) cores=$($cpu.NumberOfCores) threads=$($cpu.NumberOfLogicalProcessors)"
    "RAM total GB: $ramTotalGB  free GB: $ramFreeGB"
    "System drive $($env:SystemDrive) free GB: $freeGB"
  )
  $preflight | Tee-Object (Join-Path $stageA 'preflight.txt')
  $preflight | Out-File $summary -Append

  Gate ($freeGB -ge 10) 'SSD free space >= 10GB' "$freeGB GB free"
  Gate ($ramTotalGB -ge 14 -and $ramTotalGB -le 18) 'RAM total is 16GB class' "$ramTotalGB GB"
  Gate ($cpu.NumberOfCores -eq 6) 'CPU is 6-core (i5-11400H)' "$($cpu.Name)"

  # GPU via nvidia-smi (read-only query). No nvidia-smi = stop; never guess VRAM.
  $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
  Gate ($null -ne $smi) 'nvidia-smi present' $(if ($smi) {$smi.Source} else {'not found'})
  $gpuLine = (& nvidia-smi --query-gpu=name,memory.total,memory.used,driver_version --format=csv,noheader,nounits | Select-Object -First 1)
  "GPU: $gpuLine" | Tee-Object (Join-Path $stageA 'preflight-gpu.txt') -Append
  $gpuParts = $gpuLine -split ',\s*'
  $gpuName = $gpuParts[0]; $vramTotalMiB = [int]$gpuParts[1]; $vramUsedMiB = [int]$gpuParts[2]
  Gate ($gpuName -match '3050 Ti') 'GPU is RTX 3050 Ti Laptop' $gpuName
  Gate ($vramTotalMiB -ge 3500 -and $vramTotalMiB -le 4500) 'VRAM total is 4GB class (no 8GB substitution)' "$vramTotalMiB MiB total, $vramUsedMiB MiB used"

  # Protected workloads: record only. Nothing is stopped, restarted or shut down.
  $protected = Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessName -match 'wsl|vmmem|biscuit|gadget|chrome|ollama' } |
    Select-Object ProcessName, Id, @{n='RAM_MB';e={[math]::Round($_.WorkingSet64/1MB)}}
  $protected | Format-Table -AutoSize | Out-String |
    Tee-Object (Join-Path $stageA 'preflight-processes.txt')
  Get-Service -Name 'LxssManager' -ErrorAction SilentlyContinue |
    Select-Object Name, Status | Format-Table -AutoSize | Out-String |
    Out-File (Join-Path $stageA 'preflight-processes.txt') -Append
  'Protected-workload snapshot recorded; no process or service was touched.' | Out-File $summary -Append

  Write-Host '=== A2. Verify package, then install LLMFit only ===' -ForegroundColor Cyan
  $winget = Get-Command winget -ErrorAction SilentlyContinue
  Gate ($null -ne $winget) 'winget present' $(if ($winget) {$winget.Source} else {'not found'})

  winget show --exact --id AlexsJones.llmfit --accept-source-agreements |
    Tee-Object (Join-Path $stageA 'winget-show-llmfit.txt')
  Gate ($LASTEXITCODE -eq 0) 'winget package AlexsJones.llmfit exists' "exit $LASTEXITCODE"

  winget install --exact --id AlexsJones.llmfit --accept-source-agreements --accept-package-agreements |
    Tee-Object (Join-Path $stageA 'winget-install-llmfit.txt')
  # winget returns non-zero if already installed / no upgrade; the real gate is the command resolving.
  Refresh-Path
  $llmfit = Get-Command llmfit -ErrorAction SilentlyContinue
  if ($null -ne $llmfit) { $script:LlmfitInstalled = $true }
  Gate ($null -ne $llmfit) 'llmfit on PATH after install' $(if ($llmfit) {$llmfit.Source} else {'not found - open a new PowerShell and re-run'})

  llmfit --version | Tee-Object (Join-Path $stageA 'llmfit-version.txt')
  Gate ($LASTEXITCODE -eq 0) 'llmfit --version runs' "exit $LASTEXITCODE"

  Write-Host '=== A3. Detection gate (must see the real 4GB card) ===' -ForegroundColor Cyan
  llmfit doctor --no-update-check | Tee-Object (Join-Path $stageA 'llmfit-doctor.txt')
  Gate ($LASTEXITCODE -eq 0) 'llmfit doctor runs' "exit $LASTEXITCODE"

  $systemJson = llmfit --json system
  $systemJson | Out-File (Join-Path $stageA 'llmfit-system.json')
  Gate ($LASTEXITCODE -eq 0) 'llmfit --json system runs' "exit $LASTEXITCODE"
  $systemText = $systemJson -join "`n"
  $system = $systemText | ConvertFrom-Json   # throws (and stops) if not valid JSON
  Gate ($systemText -match '3050') 'LLMFit detected the RTX 3050 Ti' 'name found in system JSON'
  # Positive validation: parse the actual VRAM capacity field(s) and require 4GB class.
  $vramFields = @(Find-VramValues $system '')
  $vramReport = ($vramFields | ForEach-Object {
    '{0} = {1} ({2:N2} GB)' -f $_.Path, $_.Value, (ConvertTo-GB $_.Value $_.Path)
  }) -join '; '
  "LLMFit VRAM fields: $vramReport" | Tee-Object $summary -Append
  Gate ($vramFields.Count -ge 1) 'LLMFit JSON contains a VRAM capacity field' $vramReport
  $vramGB = @($vramFields | ForEach-Object { ConvertTo-GB $_.Value $_.Path })
  $inRange = @($vramGB | Where-Object { $_ -ge 3.5 -and $_ -le 4.5 })
  Gate ($inRange.Count -ge 1) 'LLMFit VRAM positively validated at 4GB class' $vramReport
  Gate (@($vramGB | Where-Object { $_ -gt 4.5 }).Count -eq 0) 'No LLMFit VRAM field above 4.5GB' $vramReport

  Write-Host '=== A4. Recommendation exports: 16GB & 32GB x general/coding/reasoning ===' -ForegroundColor Cyan
  foreach ($ram in 16, 32) {
    foreach ($case in 'general','coding','reasoning') {
      $file = Join-Path $stageA "llmfit-recommend-$case-${ram}gb.json"
      $out = llmfit --memory=4G --ram=${ram}G --cpu-cores=6 --max-context 8192 recommend --json --use-case $case --limit 10
      $code = $LASTEXITCODE
      $out | Out-File $file
      $valid = $false
      try { $null = ($out -join "`n") | ConvertFrom-Json; $valid = $true } catch { $valid = $false }
      Gate ($code -eq 0 -and $valid -and (Get-Item $file).Length -gt 100) "Export $case ${ram}GB" "exit $code, valid JSON=$valid, $((Get-Item $file).Length) bytes"
    }
  }

  'STAGE A: ALL GATES PASS' | Tee-Object $summary -Append
  Write-Host "=== STAGE A DONE. Outputs in $stageA - tell Mate 'Stage A done'. Ollama NOT installed. ===" -ForegroundColor Green
}
catch {
  "STAGE A STOPPED: $($_.Exception.Message)" | Tee-Object $summary -Append
  Write-Host "Stage A stopped: $($_.Exception.Message)" -ForegroundColor Red
  if ($script:LlmfitInstalled) {
    $note = 'Note: LLMFit WAS installed before this failure and remains installed (no rollback attempted). No Ollama, no model download, no protected service was touched.'
  } else {
    $note = 'Note: failure occurred before LLMFit installation completed. No Ollama, no model download, no protected service was touched.'
  }
  $note | Tee-Object $summary -Append
  Write-Host $note -ForegroundColor Yellow
  Write-Host "Tell Mate the FAIL line above." -ForegroundColor Yellow
}
