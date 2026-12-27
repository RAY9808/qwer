# Run on the PC that already reaches the home server with "ssh homeserver".
# Messages are ASCII so that Windows PowerShell 5.1 reads this file correctly.
param([string]$Server = 'homeserver', [switch]$SkipKeys, [switch]$SkipClients)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
$repo = Split-Path $PSScriptRoot -Parent
$python = 'C:/ProgramData/HomeData/runtime/python.exe'
$target = 'C:/ProgramData/PublicDataMCP'
$ssh = @('-T', '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes', '-o', 'ConnectTimeout=8')

function Invoke-Server([string]$Command) {
    & ssh.exe @ssh $Server $python -I -B -X utf8 "$target/run.py" $Command
    if ($LASTEXITCODE) { throw "Server step failed: $Command" }
}

Write-Host '[1/5] Checking SSH and server Python'
& ssh.exe @ssh $Server $python --version
if ($LASTEXITCODE) { throw 'Cannot reach the server. Check Tailscale and server power.' }

Write-Host '[2/5] Copying files (HomeData is not modified)'
$stage = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
$folder = Join-Path $stage 'PublicDataMCP'
try {
    foreach ($name in 'dart', 'realestate') {
        New-Item -ItemType Directory -Force (Join-Path $folder $name) | Out-Null
        Copy-Item (Join-Path (Join-Path $repo $name) 'server.py') (Join-Path $folder $name)
    }
    Copy-Item (Join-Path $PSScriptRoot 'run.py') $folder
    & scp.exe -q -r -o BatchMode=yes -o StrictHostKeyChecking=yes $folder "${Server}:C:/ProgramData/"
    if ($LASTEXITCODE) { throw 'Copy failed' }
} finally {
    if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
}
Invoke-Server 'protect'

if (-not $SkipKeys) {
    Write-Host '[3/5] API keys (input is hidden, press Enter to keep the saved value)'
    $keys = @{}
    foreach ($name in 'DART_API_KEY', 'VWORLD_API_KEY', 'DATA_GO_KR_KEY') {
        $secure = Read-Host $name -AsSecureString
        $keys[$name] = (New-Object Net.NetworkCredential('', $secure)).Password
    }
    $keys['VWORLD_DOMAIN'] = Read-Host 'VWORLD_DOMAIN (service URL registered at vworld.kr, without https://)'
    ($keys | ConvertTo-Json -Compress) | & ssh.exe @ssh $Server $python -I -B -X utf8 "$target/run.py" keys
    if ($LASTEXITCODE) { throw 'Saving keys failed' }
}

Write-Host '[4/5] Testing real API calls on the server'
& ssh.exe @ssh $Server $python -I -B -X utf8 "$target/run.py" check
if ($LASTEXITCODE) { Write-Warning 'An API check failed. See the FAIL line above.' }

if (-not $SkipClients) {
    Write-Host '[5/5] Registering in the apps on this PC'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $utf8 = New-Object Text.UTF8Encoding($false)
    $servers = [ordered]@{ home_dart = 'dart'; home_realestate = 'realestate' }
    $common = $ssh + @('-o', 'ServerAliveInterval=30', $Server, $python, '-I', '-B', '-X', 'utf8', "$target/run.py")

    $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
    $codex = Join-Path $codexHome 'config.toml'
    if (Test-Path $codex) {
        $text = [IO.File]::ReadAllText($codex)
        $added = ''
        foreach ($name in $servers.Keys) {
            if ($text -notmatch "(?m)^\s*\[mcp_servers\.$name\]") {
                $list = (($common + $servers[$name]) | ForEach-Object { '"' + $_ + '"' }) -join ', '
                $added += "`n[mcp_servers.$name]`ncommand = `"ssh.exe`"`nargs = [$list]`nstartup_timeout_sec = 30`n"
            }
        }
        if ($added) {
            Copy-Item $codex "$codex.$stamp.bak"
            [IO.File]::WriteAllText($codex, $text.TrimEnd() + "`n" + $added, $utf8)
        }
        Write-Host '  Codex: ok'
    } else { Write-Host '  Codex: config not found, skipped' }

    $claude = if ($env:APPDATA) { Join-Path $env:APPDATA 'Claude/claude_desktop_config.json' }
    if ($claude -and (Test-Path $claude)) {
        $config = [IO.File]::ReadAllText($claude) | ConvertFrom-Json
        if (-not $config) { $config = New-Object PSObject }
        if (-not $config.PSObject.Properties['mcpServers']) {
            $config | Add-Member mcpServers (New-Object PSObject)
        }
        foreach ($name in $servers.Keys) {
            $entry = [ordered]@{ command = 'ssh.exe'; args = @($common + $servers[$name]) }
            $config.mcpServers | Add-Member $name ([PSCustomObject]$entry) -Force
        }
        Copy-Item $claude "$claude.$stamp.bak"
        [IO.File]::WriteAllText($claude, ($config | ConvertTo-Json -Depth 50), $utf8)
        Write-Host '  Claude Desktop: ok'
    } else { Write-Host '  Claude Desktop: config not found, skipped' }
}
Write-Host 'Done. Fully quit and reopen Codex or Claude Desktop.'
