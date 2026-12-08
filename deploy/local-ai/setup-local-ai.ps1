<#
  One-time setup of the OFFLINE AI fallback for the xiaozhi stack (Windows host).

    ASR  sherpa-onnx Zipformer-RNNT Vietnamese (70k h)   CPU   ~0.1 s / utterance
    LLM  Qwen3 4B Instruct 2507 (Ollama, Arc iGPU)        GPU   ~0.5 s to first token, ~20 tok/s
    TTS  VieNeu-TTS v3 Turbo int8 (ONNX Runtime)          CPU   RTF ~0.3

  Everything is downloaded ONCE here; at run time nothing leaves the machine
  (start-local-ai.ps1 sets HF_HUB_OFFLINE=1, Ollama stays on 127.0.0.1).

    cd deploy\local-ai
    powershell -ExecutionPolicy Bypass -File .\setup-local-ai.ps1            # everything
    powershell -ExecutionPolicy Bypass -File .\setup-local-ai.ps1 -Firewall  # only the firewall rule (admin)

  Needs: Python 3.10+, Ollama for Windows, ~12 GB free on this drive.
#>
param(
    [switch]$Firewall,                       # only add the firewall rule (self-elevates)
    [string]$LlmModel = "qwen3:4b-instruct",
    [string]$VisionModel = "gemma3:4b",
    [string]$OllamaModels = "",              # where Ollama keeps models; default: <drive of this folder>\AI_SETUP\ollama\models
    [int]$Port = 8090
)
$ErrorActionPreference = "Stop"
$Here = $PSScriptRoot
$Py = Join-Path $Here ".venv\Scripts\python.exe"

function Add-FirewallRule {
    # The speech server listens on 127.0.0.1:$($Port+10000) only. A Windows port proxy (IP Helper
    # service, not python.exe, so existing "block python" rules do not matter) publishes it on
    # :$Port, and the firewall admits that port from the WSL2 / Docker NAT range (172.16.0.0/12) only.
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
               ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Host "==> Port proxy + firewall rule need admin: a UAC prompt will open"
        Start-Process powershell -Verb RunAs -Wait -ArgumentList @(
            "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"", "-Firewall", "-Port", $Port)
        return
    }
    $inner = $Port + 10000
    netsh interface portproxy delete v4tov4 listenport=$Port listenaddress=0.0.0.0 2>$null | Out-Null
    netsh interface portproxy add v4tov4 listenport=$Port listenaddress=0.0.0.0 connectport=$inner connectaddress=127.0.0.1 | Out-Null
    Set-Service iphlpsvc -StartupType Automatic; Start-Service iphlpsvc
    $name = "xiaozhi local-ai (WSL only)"
    Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $name -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Port `
        -RemoteAddress 172.16.0.0/12 -Profile Any | Out-Null
    Write-Host "==> Port proxy 0.0.0.0:$Port -> 127.0.0.1:$inner; firewall admits :$Port from 172.16.0.0/12 (WSL) only"
}

if ($Firewall) { Add-FirewallRule; return }

# Keep temp files and caches off a full system drive.
$drive = (Split-Path -Qualifier $Here)
$env:TEMP = "$drive\AI_SETUP\tmp"; $env:TMP = $env:TEMP; New-Item -ItemType Directory -Force $env:TEMP | Out-Null
$env:PIP_CACHE_DIR = "$drive\AI_SETUP\pip-cache"
$env:HF_HOME = Join-Path $Here "models\hf"
$env:HF_HUB_DISABLE_SYMLINKS_WARNING = "1"

Write-Host "==> Python venv + packages"
if (-not (Test-Path $Py)) { python -m venv (Join-Path $Here ".venv") }
& $Py -m pip install -q --upgrade pip
& $Py -m pip install -q -r (Join-Path $Here "requirements.txt")

Write-Host "==> ASR model (sherpa-onnx Zipformer Vietnamese, int8)"
$models = Join-Path $Here "models"; New-Item -ItemType Directory -Force $models | Out-Null
$asr = "sherpa-onnx-zipformer-vi-int8-2025-04-20"
if (-not (Test-Path (Join-Path $models "$asr\tokens.txt"))) {
    $tar = Join-Path $env:TEMP "$asr.tar.bz2"
    curl.exe -fSL -o $tar "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/$asr.tar.bz2"
    tar -xjf $tar -C $models; Remove-Item $tar
}

Write-Host "==> TTS model (VieNeu-TTS v3 Turbo int8) - first load downloads it"
& $Py -c "from vieneu import Vieneu; t=Vieneu(mode='v3turbo', backend='onnx', precision='int8'); print(len(t.list_preset_voices()), 'voices')"

Write-Host "==> Ollama"
$ollama = (Get-Command ollama -ErrorAction SilentlyContinue).Source
if (-not $ollama) { $ollama = "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" }
if (-not (Test-Path $ollama)) { throw "Ollama is not installed: https://ollama.com/download/windows" }
if (-not $OllamaModels) { $OllamaModels = "$drive\AI_SETUP\ollama\models" }
New-Item -ItemType Directory -Force $OllamaModels | Out-Null
# The desktop app ignores OLLAMA_MODELS when its own "Model location" setting is set: set both.
[Environment]::SetEnvironmentVariable("OLLAMA_MODELS", $OllamaModels, "User")
[Environment]::SetEnvironmentVariable("OLLAMA_KEEP_ALIVE", "24h", "User")       # no reload between chats
[Environment]::SetEnvironmentVariable("OLLAMA_MAX_LOADED_MODELS", "1", "User")  # RAM is shared with WSL
[Environment]::SetEnvironmentVariable("OLLAMA_IGPU_ENABLE", "1", "User")        # Intel Arc iGPU via Vulkan
[Environment]::SetEnvironmentVariable("OLLAMA_CONTEXT_LENGTH", "8192", "User")  # ~3.7k-token agent prompt + history
# 2 slots: chat titles/summaries (manager-api) use the other one and do not evict the conversation's KV cache
[Environment]::SetEnvironmentVariable("OLLAMA_NUM_PARALLEL", "2", "User")
# llama-server keeps evicted prompts in RAM (default cap 8 GB); RAM is shared with the iGPU and WSL
[Environment]::SetEnvironmentVariable("LLAMA_ARG_CACHE_RAM", "2048", "User")
$db = "$env:LOCALAPPDATA\Ollama\db.sqlite"
Get-Process "ollama app", ollama, llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 2
if (Test-Path $db) {
    Copy-Item $db "$db.bak" -Force
    & $Py -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute('update settings set models=?, expose=0', (sys.argv[2],)); c.commit()" $db $OllamaModels
}
foreach ($k in "OLLAMA_MODELS", "OLLAMA_KEEP_ALIVE", "OLLAMA_MAX_LOADED_MODELS", "OLLAMA_IGPU_ENABLE",
            "OLLAMA_CONTEXT_LENGTH", "OLLAMA_NUM_PARALLEL", "LLAMA_ARG_CACHE_RAM") {
    Set-Item "Env:$k" ([Environment]::GetEnvironmentVariable($k, "User"))
}
Remove-Item Env:OLLAMA_HOST -ErrorAction SilentlyContinue   # stay on 127.0.0.1; the speech server proxies it
Start-Process (Join-Path (Split-Path $ollama) "ollama app.exe")
Start-Sleep 8
& $ollama pull $LlmModel
& $ollama pull $VisionModel   # photos (VLLM_LocalGemma); the chat model has no vision

Add-FirewallRule
Write-Host "`nDone. Start it with: .\start-local-ai.ps1   (then in WSL, deploy/: ./scripts/ai-mode.sh local)"
