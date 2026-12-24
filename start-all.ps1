# Starts the whole Fraud Detection MLOps demo and opens every page.
# Ports used (none shared with other projects):
#   Jenkins 8080 | API 8002 | Prometheus 9091 | Grafana 3001 | MLflow 5600

$ErrorActionPreference = 'Continue'
$env:MLFLOW_DISABLE_AGENT_HINT = '1'
$root = $PSScriptRoot
$k    = 'C:\Program Files\Docker\Docker\resources\bin\kubectl.exe'
$ns   = 'fraud-detection-mlops'

function Test-Port($p) {
    $c = New-Object Net.Sockets.TcpClient
    try { $c.ConnectAsync('127.0.0.1', $p).Wait(1000) -and $c.Connected } catch { $false } finally { $c.Close() }
}
function Start-Window($title, $cmd) {
    Start-Process powershell -ArgumentList '-NoExit', '-Command', "`$Host.UI.RawUI.WindowTitle='$title'; $cmd"
}
function Wait-Port($p, $name) {
    Write-Host "Waiting for $name on port $p..."
    for ($i = 0; $i -lt 120 -and -not (Test-Port $p); $i++) { Start-Sleep 2 }
    if (Test-Port $p) { Write-Host "  $name is up" -ForegroundColor Green } else { Write-Host "  $name did not start" -ForegroundColor Red }
}

# 1. Docker
if (-not (Get-Process 'Docker Desktop' -ErrorAction SilentlyContinue)) {
    Write-Host 'Starting Docker Desktop...'
    Start-Process 'C:\Program Files\Docker\Docker\Docker Desktop.exe'
}
Write-Host 'Waiting for Docker...'
while (-not (docker version --format '{{.Server.Version}}' 2>$null)) { Start-Sleep 5 }

# 2. Kubernetes + the API pods (deployed by Jenkins) + monitoring pods (deployed by Terraform)
Write-Host 'Waiting for Kubernetes...'
while (-not (& $k --context docker-desktop get svc fraud-detection-service 2>$null)) { Start-Sleep 5 }
& $k config use-context docker-desktop | Out-Null
& $k rollout status deploy/fraud-detection-deployment --timeout=300s
if (-not (& $k -n $ns get deploy grafana 2>$null)) {
    Write-Host 'Monitoring not found, creating it with Terraform...'
    Push-Location "$root\terraform"; terraform apply -auto-approve -input=false; Pop-Location
}
& $k -n $ns rollout status deploy/prometheus --timeout=300s
& $k -n $ns rollout status deploy/grafana --timeout=300s

# 3. Jenkins
if (-not (Test-Port 8080)) { Start-Window 'Jenkins :8080' 'java -jar C:\Jenkins\jenkins.war' }

# 4. Port-forwards from Kubernetes to this laptop
#    Each window reconnects by itself if a pod restarts and the forward drops.
function Start-Forward($title, $kargs) {
    Start-Window $title "while (`$true) { & '$k' $kargs;Write-Host 'Forward dropped, reconnecting...'; Start-Sleep 3 }"
}
if (-not (Test-Port 8002)) { Start-Forward 'API :8002'        'port-forward svc/fraud-detection-service 8002:80' }
if (-not (Test-Port 9091)) { Start-Forward 'Prometheus :9091' "-n $ns port-forward svc/prometheus 9091:9090" }
if (-not (Test-Port 3001)) { Start-Forward 'Grafana :3001'    "-n $ns port-forward svc/grafana 3001:3000" }

# 5. MLflow UI
if (-not (Test-Port 5600)) {
    Start-Window 'MLflow :5600' "`$env:MLFLOW_DISABLE_AGENT_HINT='1'; Set-Location '$root'; & '$root\venv\Scripts\mlflow.exe' ui --backend-store-uri sqlite:///mlflow.db --port 5600"
}

Wait-Port 8002 'API'; Wait-Port 9091 'Prometheus'; Wait-Port 3001 'Grafana'; Wait-Port 5600 'MLflow'; Wait-Port 8080 'Jenkins'

Write-Host ''
Write-Host 'All running!' -ForegroundColor Green
Write-Host 'Grafana opens without a login (http://localhost:3001)'
'http://localhost:8080/job/fraud-detection-mlops4/',
'http://localhost:8002/health',
'http://localhost:8002/docs',
'http://localhost:8002/metrics',
'http://localhost:9091/targets',
'http://localhost:3001/d/fraud-detection',
'http://localhost:5600' | ForEach-Object { Start-Process $_ }
