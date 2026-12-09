<# : batch part first, PowerShell part below
@echo off
rem Windows: RDP over SSH tunnel to the VPS, reconnects by itself when it drops.
rem The Windows twin of termux-rdp-tunnel.sh. Double-click it, or run it in Windows Terminal.
rem Menu: 1 = connect, 2 = config, 3 = Cloudflare Access login, 4 = open Remote Desktop.
rem No key within 5 s = connect.
rem Needs the OpenSSH client (built into Windows 10 1809+ and Windows 11).
rem Cloudflare Tunnel mode also needs cloudflared: winget install Cloudflare.cloudflared
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText('%~f0'))"
exit /b
#>

$ErrorActionPreference = 'Stop'

$Dir     = Join-Path $env:APPDATA 'xrdp-tune'
$Conf    = Join-Path $Dir 'windows-rdp-tunnel.conf'
$SshConf = Join-Path $Dir 'ssh_config'
$RdpFile = Join-Path $Dir 'xrdp-tune.rdp'
$Vars    = 'HOST', 'SSH_USER', 'KEY', 'LOCAL_PORT', 'TARGET_PORT', 'CF', 'OPEN_RDP'

function Set-Defaults {
    $script:C = [ordered]@{
        HOST        = ''
        SSH_USER    = ''
        KEY         = Join-Path $env:USERPROFILE '.ssh\id_ed25519'
        LOCAL_PORT  = '3388'
        TARGET_PORT = '3389'
        CF          = '1'
        OPEN_RDP    = '1'
    }
}

function Load-Config {
    Set-Defaults
    if (Test-Path $Conf) {
        foreach ($line in Get-Content $Conf) {
            if ($line -match '^\s*([A-Z_]+)=(.*)$' -and $Vars -contains $Matches[1]) {
                $script:C[$Matches[1]] = $Matches[2]
            }
        }
    }
}

function Show-Config {
    Write-Host "  hostname:     $($C.HOST)"
    Write-Host "  user:         $($C.SSH_USER)"
    Write-Host "  key:          $($C.KEY)"
    Write-Host "  local port:   $($C.LOCAL_PORT)  (Remote Desktop: 127.0.0.1:$($C.LOCAL_PORT))"
    Write-Host "  target port:  $($C.TARGET_PORT)  (xrdp on the VPS)"
    Write-Host "  cloudflare:   $($C.CF)  (1 = through Cloudflare Tunnel, 0 = direct SSH)"
    Write-Host "  open RDP:     $($C.OPEN_RDP)  (1 = start Remote Desktop once the tunnel is up)"
}

# Ask NAME "prompt": Enter keeps the current value.
function Ask($name, $prompt) {
    $ans = Read-Host "$prompt [$($C[$name])]"
    if ($ans) { $script:C[$name] = $ans.Trim() }
}

function Configure {
    Ask HOST 'SSH hostname'
    Ask SSH_USER 'SSH user'
    Ask KEY 'Private key path'
    if ($C.KEY.StartsWith('~')) { $script:C.KEY = $env:USERPROFILE + $C.KEY.Substring(1) }
    Ask LOCAL_PORT 'Local port'
    Ask TARGET_PORT 'Target port on the VPS'
    Ask CF 'Through Cloudflare Tunnel? 1 = yes, 0 = direct'
    Ask OPEN_RDP 'Start Remote Desktop once the tunnel is up? 1 = yes, 0 = no'
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    ($Vars | ForEach-Object { "$_=$($C[$_])" }) | Set-Content -Encoding ASCII $Conf
    Write-Rdp
    Write-Host "Saved to $Conf"
}

function Config-Menu {
    while ($true) {
        Write-Host ''
        Write-Host "Config file: $Conf"
        if (Test-Path $Conf) { Show-Config } else { Write-Host '  (not saved yet)' }
        Write-Host '1) Edit  2) Delete / reset  3) Back'
        switch (Read-Host '>') {
            '1' { Configure }
            '2' {
                if ((Read-Host "Delete $Conf? [y/N]") -match '^[yY]$') {
                    Remove-Item -Force $Conf, $SshConf, $RdpFile -ErrorAction SilentlyContinue
                    Load-Config
                    Write-Host 'Deleted, back to defaults.'
                }
            }
            default { return }
        }
    }
}

function Find-Cloudflared {
    $cmd = Get-Command cloudflared -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in "${env:ProgramFiles(x86)}\cloudflared\cloudflared.exe",
                   "$env:ProgramFiles\cloudflared\cloudflared.exe") {
        if (Test-Path $p) { return $p }
    }
    return $null
}

# A config file instead of -o options: the cloudflared path usually has spaces in it
# (C:\Program Files (x86)\...), which ssh.exe only parses reliably from a file.
function Write-SshConfig {
    $lines = @(
        'Host xrdp-tune'
        "  HostName $($C.HOST)"
        "  User $($C.SSH_USER)"
        "  IdentityFile `"$($C.KEY)`""
        "  LocalForward $($C.LOCAL_PORT) 127.0.0.1:$($C.TARGET_PORT)"
        # Keepalive every 15 s: stops NAT and the Cloudflare connection from idling out,
        # and a dead link is noticed after 60 s instead of minutes.
        '  ServerAliveInterval 15'
        '  ServerAliveCountMax 4'
        '  TCPKeepAlive yes'
        # Local port taken: exit and retry instead of staying up without a tunnel.
        '  ExitOnForwardFailure yes'
    )
    if ($C.CF -eq '1') {
        $cf = Find-Cloudflared
        if (-not $cf) { throw 'cloudflared not found. Install it: winget install Cloudflare.cloudflared' }
        $lines += "  ProxyCommand `"$cf`" access ssh --hostname %h"
    }
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    $lines | Set-Content -Encoding ASCII $SshConf
}

# Remote Desktop file tuned for xrdp. Rewritten on every config save; edit the config, not this
# file. 32 bpp keeps the GFX pipeline (H.264 on mstsc); anything lower falls back to bitmaps.
function Write-Rdp {
    $lines = @(
        "full address:s:127.0.0.1:$($C.LOCAL_PORT)"
        "username:s:$($C.SSH_USER)"
        'session bpp:i:32'
        'screen mode id:i:2'
        'dynamic resolution:i:1'
        'smart sizing:i:0'
        'use multimon:i:0'
        # LAN profile, no bandwidth probing at connect.
        'connection type:i:6'
        'networkautodetect:i:0'
        'bandwidthautodetect:i:1'
        'autoreconnection enabled:i:1'
        # Clipboard only, matching xrdp-lean.sh (sound and drive redirection are off there).
        'redirectclipboard:i:1'
        'audiomode:i:2'
        'audiocapturemode:i:0'
        'redirectprinters:i:0'
        'redirectcomports:i:0'
        'redirectsmartcards:i:0'
        'redirectwebauthn:i:0'
        'drivestoredirect:s:'
        'camerastoredirect:s:'
        'devicestoredirect:s:'
        # xrdp has a self-signed certificate; the SSH tunnel already checked the server's
        # host key, so skip the certificate warning on every connect.
        'authentication level:i:0'
        'prompt for credentials:i:0'
    )
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    $lines | Set-Content -Encoding Unicode $RdpFile
}

function Open-Rdp {
    if (-not (Test-Path $RdpFile)) { Write-Rdp }
    Start-Process mstsc.exe -ArgumentList "`"$RdpFile`""
}

# Access in front of the hostname answers plain HTTPS with a 302 to the team's login page.
# Network error or Access off: false, so ssh runs as before.
function Test-AccessOn {
    try {
        $req = [Net.HttpWebRequest]::Create("https://$($C.HOST)")
        $req.AllowAutoRedirect = $false
        $req.Timeout = 10000
        $resp = $req.GetResponse()
        $loc = $resp.Headers['Location']
        $resp.Close()
        return ($loc -match '/cdn-cgi/access/login')
    }
    catch {
        $r = $_.Exception.InnerException.Response
        if ($r) { return ($r.Headers['Location'] -match '/cdn-cgi/access/login') }
        return $false
    }
}

# Reuses the cached Access token while it is valid; opens one login page only when it expired.
function Access-Login {
    if ($C.CF -ne '1') { return $true }
    if (-not (Test-AccessOn)) { return $true }
    Write-Host "Cloudflare Access is on for $($C.HOST), checking login..."
    & (Find-Cloudflared) access login --quiet --auto-close "https://$($C.HOST)" | Out-Null
    return ($LASTEXITCODE -eq 0)
}

# Menu 3: log in to Access without connecting, e.g. when the token expired.
function Access-Menu {
    if (-not $C.HOST) { Write-Host 'No hostname yet, set it in Config first.'; return }
    $cf = Find-Cloudflared
    if (-not $cf) { Write-Host 'cloudflared not found. Install it: winget install Cloudflare.cloudflared'; return }
    if (-not (Test-AccessOn)) {
        Write-Host "Cloudflare Access is off for $($C.HOST) (or $($C.HOST) is unreachable). No login needed."
        return
    }
    & $cf access token "-app=https://$($C.HOST)" *> $null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Access token for $($C.HOST) is valid."
        if ((Read-Host 'Log in again anyway? [y/N]') -notmatch '^[yY]$') { return }
        Remove-Item -Force "$env:USERPROFILE\.cloudflared\$($C.HOST)-*-token" -ErrorAction SilentlyContinue
    }
    else {
        Write-Host "No valid Access token for $($C.HOST)."
    }
    Write-Host 'A browser window opens; log in there.'
    & $cf access login --quiet --auto-close "https://$($C.HOST)" | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Host 'Logged in.' } else { Write-Host 'Access login failed.' -ForegroundColor Red }
}

# Keeps Windows from sleeping on idle while the tunnel runs (the twin of termux-wake-lock).
# The display may still turn off, and closing the lid still sleeps as usual.
Add-Type -Namespace XrdpTune -Name Power -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);
'@
$ES_CONTINUOUS = [uint32]2147483648
$ES_SYSTEM_REQUIRED = [uint32]1

function Wait-Listening($port, $seconds) {
    for ($i = 0; $i -lt $seconds * 2; $i++) {
        if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Connect {
    if (-not $C.HOST -or -not $C.SSH_USER) {
        Write-Host 'No config yet.'
        Configure
        if (-not $C.HOST -or -not $C.SSH_USER) { throw 'Hostname and user are required.' }
    }
    Write-SshConfig
    if (-not (Test-Path $RdpFile)) { Write-Rdp }
    $ssh = (Get-Command ssh.exe -ErrorAction SilentlyContinue).Source
    if (-not $ssh) { throw 'ssh.exe not found. Settings > System > Optional features > OpenSSH Client.' }

    [XrdpTune.Power]::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED) | Out-Null
    Write-Host "Tunnel: 127.0.0.1:$($C.LOCAL_PORT) -> $($C.HOST):$($C.TARGET_PORT). Ctrl+C to stop."
    Write-Host "Remote Desktop file: $RdpFile"
    # xrdp keeps the session, so Remote Desktop reconnects to the same desktop.
    $delay = 2
    $rdpOpened = $false
    try {
        while ($true) {
            if (-not (Access-Login)) {
                Write-Host "$(Get-Date -Format T) Access login failed, retrying in 10 s. Ctrl+C to stop."
                Start-Sleep 10
                continue
            }
            $start = Get-Date
            $p = Start-Process -FilePath $ssh -NoNewWindow -PassThru `
                -ArgumentList '-F', "`"$SshConf`"", '-N', 'xrdp-tune'
            if ($C.OPEN_RDP -eq '1' -and -not $rdpOpened -and (Wait-Listening $C.LOCAL_PORT 30)) {
                Open-Rdp
                $rdpOpened = $true
            }
            $p.WaitForExit()
            $rc = $p.ExitCode
            # Exit within 10 s (local port taken, login refused): wait longer each time, up to
            # 60 s, instead of logging in to the VPS every 2 s. A tunnel that ran a while resets.
            if (((Get-Date) - $start).TotalSeconds -lt 10) {
                $delay = [Math]::Min($delay * 2, 60)
            }
            else {
                $delay = 2
            }
            Write-Host "$(Get-Date -Format T) tunnel closed (exit $rc), reconnecting in $delay s. Ctrl+C to stop."
            Start-Sleep $delay
        }
    }
    finally {
        [XrdpTune.Power]::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
    }
}

Load-Config
while ($true) {
    Write-Host ''
    Write-Host "Config file: $Conf"
    Write-Host '1) Connect  2) Config  3) Access login  4) Open Remote Desktop'
    $choice = '1'
    for ($i = 5; $i -ge 1; $i--) {
        Write-Host -NoNewline "`rChoose 1-4, connecting in $i s... "
        $deadline = (Get-Date).AddSeconds(1)
        while ((Get-Date) -lt $deadline -and -not [Console]::KeyAvailable) { Start-Sleep -Milliseconds 50 }
        if ([Console]::KeyAvailable) {
            $choice = [string][Console]::ReadKey($true).KeyChar
            break
        }
    }
    # Drop an Enter typed after the digit, or it answers the next prompt.
    Start-Sleep -Milliseconds 100
    while ([Console]::KeyAvailable) { [Console]::ReadKey($true) | Out-Null }
    Write-Host ''
    try {
        switch ($choice) {
            '2' { Config-Menu }
            '3' { Access-Menu }
            '4' { Open-Rdp }
            default { Connect }
        }
    }
    catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
}
