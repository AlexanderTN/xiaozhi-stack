<#
  Start the offline AI fallback (run after each Windows boot, before switching the robot to it).

    cd deploy\local-ai
    powershell -ExecutionPolicy Bypass -File .\start-local-ai.ps1          # foreground, Ctrl+C stops
    powershell -ExecutionPolicy Bypass -File .\start-local-ai.ps1 -Background   # log: local-ai.log

  1. makes sure Ollama runs (127.0.0.1 only) and preloads the LLM on the Arc iGPU
  2. starts the speech server (ASR + TTS + LLM proxy) on 127.0.0.1:18090; the Windows port
     proxy publishes it on :8090 to WSL only (see setup-local-ai.ps1)
  3. HF_HUB_OFFLINE=1: no model hub calls at run time
#>
param(
    [switch]$Background,
    [string]$LlmModel = "qwen3:4b-instruct",
    [string]$Voice = "Trúc Ly",          # VieNeu preset; GET http://127.0.0.1:18090/v1/voices
    [ValidateSet("int8", "fp32")] [string]$Precision = "int8",
    [ValidateSet("v3turbo", "v3nano")] [string]$Mode = "v3turbo"
)
$ErrorActionPreference = "Stop"
$Here = $PSScriptRoot
$Py = Join-Path $Here ".venv\Scripts\python.exe"
if (-not (Test-Path $Py)) { throw "Run setup-local-ai.ps1 first" }

# ---- shared secret between this server and the console's local model configs
$keyFile = Join-Path $Here ".api_key"
if (-not (Test-Path $keyFile)) {
    $bytes = New-Object byte[] 24; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    [IO.File]::WriteAllText($keyFile, "lai-" + [BitConverter]::ToString($bytes).Replace("-", "").ToLower())
}
$env:LOCAL_AI_API_KEY = (Get-Content $keyFile -Raw).Trim()

# ---- Ollama
$ollama = (Get-Command ollama -ErrorAction SilentlyContinue).Source
if (-not $ollama) { $ollama = "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" }
foreach ($k in "OLLAMA_MODELS", "OLLAMA_KEEP_ALIVE", "OLLAMA_MAX_LOADED_MODELS", "OLLAMA_IGPU_ENABLE",
            "OLLAMA_CONTEXT_LENGTH", "OLLAMA_NUM_PARALLEL", "LLAMA_ARG_CACHE_RAM") {
    $v = [Environment]::GetEnvironmentVariable($k, "User"); if ($v) { Set-Item "Env:$k" $v }
}
function Test-Ollama { try { Invoke-RestMethod http://127.0.0.1:11434/api/version -TimeoutSec 2 | Out-Null; $true } catch { $false } }
if (-not (Test-Ollama)) {
    Write-Host "==> Starting Ollama"
    Start-Process (Join-Path (Split-Path $ollama) "ollama app.exe")
    for ($i = 0; $i -lt 30 -and -not (Test-Ollama); $i++) { Start-Sleep 1 }
    if (-not (Test-Ollama)) { throw "Ollama did not start" }
}
Write-Host "==> Preloading $LlmModel"
$body = @{ model = $LlmModel; messages = @(); keep_alive = "24h" } | ConvertTo-Json
Invoke-RestMethod http://127.0.0.1:11434/api/chat -Method Post -Body $body -ContentType "application/json" -TimeoutSec 180 | Out-Null
& $ollama ps

# ---- speech server
$drive = Split-Path -Qualifier $Here
$env:TEMP = "$drive\AI_SETUP\tmp"; $env:TMP = $env:TEMP; New-Item -ItemType Directory -Force $env:TEMP | Out-Null
$env:HF_HOME = Join-Path $Here "models\hf"
$env:HF_HUB_OFFLINE = "1"
$env:HF_HUB_DISABLE_SYMLINKS_WARNING = "1"
$env:PYTHONIOENCODING = "utf-8"
$env:TTS_DEFAULT_VOICE = $Voice
$env:TTS_PRECISION = $Precision
$env:TTS_MODE = $Mode
$env:LOCAL_AI_BIND = "127.0.0.1"
$env:LOCAL_AI_PORT = "18090"

$old = Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object CommandLine -like "*speech_server.py*"
if ($old) { Write-Host "==> Stopping the previous speech server"; $old | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } }

$proxy = netsh interface portproxy show v4tov4 | Select-String "8090\s+127\.0\.0\.1\s+18090"
if (-not $proxy) { Write-Warning "Port proxy :8090 missing - containers cannot reach this. Run: .\setup-local-ai.ps1 -Firewall" }

Write-Host "==> Speech server on 127.0.0.1:18090 (WSL/containers: http://<WSL gateway>:8090)"
if ($Background) {
    $log = Join-Path $Here "local-ai.log"
    Start-Process $Py -ArgumentList "speech_server.py" -WorkingDirectory $Here -WindowStyle Hidden `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    for ($i = 0; $i -lt 120; $i++) {
        try { if ((Invoke-RestMethod http://127.0.0.1:18090/health -TimeoutSec 2).ok) { break } } catch {}
        Start-Sleep 1
    }
    Invoke-RestMethod http://127.0.0.1:18090/health
    Write-Host "Logs: $log.err (uvicorn writes to stderr)"
} else {
    Set-Location $Here
    & $Py speech_server.py
}
