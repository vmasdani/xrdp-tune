<# : batch part first, PowerShell part below
@echo off
rem Tunes a small Windows 11 laptop (entry level: 4 to 8 GB RAM, eMMC, Celeron/N-series)
rem used as a dedicated work thin client: Remote Desktop to the VPS, a browser, Office.
rem Squeezes out background load, redraws and storage writes, but keeps battery life:
rem the Balanced power plan stays, and the power tweaks only apply on the charger.
rem Not for gaming; see windows-gaming.bat for a gaming machine.
rem Creates a System Restore point first. Run as administrator, then restart Windows.
net session >nul 2>&1
if errorlevel 1 (
    echo Asking for administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText('%~f0'))"
echo.
pause
exit /b
#>

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

# Windows Search indexing: rereads files on the slow eMMC and wakes the disk on battery.
# Start menu search still finds apps and settings without it. $false keeps it.
$DisableWindowsSearch = $true

# Reserved storage: Windows keeps about 7 GB back for updates. On a 64 GB eMMC that is
# a tenth of the disk. Updates still install; they just use free space like any file.
$DisableReservedStorage = $true

# Hibernation: frees disk space the size of RAM (4 to 8 GB), but a laptop then cannot
# hibernate at critical battery and may lose open work. Default keeps it on.
$DisableHibernation = $false

# Wi-Fi power saving on battery: 0 = max performance, 1 = low saving, 2 = medium (Windows
# default), 3 = max saving. Power saving makes the Wi-Fi card doze between beacons, which
# adds delay to every RDP frame and keypress. 1 costs little battery. On the charger: 0.
$WifiPowerSavingOnBattery = 1

# Wi-Fi Direct and the cross-device features (cross-device resume, sharing across devices,
# Nearby sharing, and the Connected Devices Platform service under them, CDPSvc and
# CDPUserSvc, disabled for good) pull the Wi-Fi card off its channel now and then, which
# freezes RDP for 2 to 3 s. Turning them off loses casting to a TV or wireless display
# (Miracast, Win+K), Nearby sharing, Mobile hotspot, Phone Link and clipboard sync across
# devices. $false keeps them.
$DisableWifiDirect = $true

# Realtek Wi-Fi power saving (Leisure Power Save, bLeisurePs; PCIe ASPM, PciASPM) in the
# adapter's driver key, which the power plan does not reach. The radio dozes between bursts
# of traffic and wakes late, which also freezes RDP for 1 to 3 s. Needed together with the
# Wi-Fi Direct setting above: either one alone still let freezes through. Costs some battery
# on battery too. Skipped on cards whose driver has no such values. $false keeps it.
$DisableRealtekWifiPowerSave = $true

# Memory Integrity (HVCI) and Virtualization-based Security: turning them off is the
# biggest single speed-up on a low-end CPU, but it REDUCES SECURITY against kernel-level
# malware. This is a work machine, so the default keeps them on.
$DisableVbs = $false

# ---------------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
$restartNeeded = $false

function Step($name, [scriptblock]$action) {
    try {
        $result = & $action
        if ($result -is [string]) {
            Write-Host "[SKIP] ${name}: $result" -ForegroundColor Yellow
        }
        else {
            Write-Host "[ OK ] $name" -ForegroundColor Green
        }
    }
    catch {
        Write-Host "[FAIL] ${name}: $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Set-Dword($path, $name, $value) {
    if (-not (Test-Path $path)) {
        New-Item -Path $path -Force | Out-Null
    }
    New-ItemProperty -Path $path -Name $name -Value $value -PropertyType DWord -Force | Out-Null
}

function Set-String($path, $name, $value) {
    if (-not (Test-Path $path)) {
        New-Item -Path $path -Force | Out-Null
    }
    New-ItemProperty -Path $path -Name $name -Value $value -PropertyType String -Force | Out-Null
}

# powercfg value on the charger (AC) and, when given, on battery (DC).
function Set-PowerValue($subgroup, $setting, $ac, $dc = $null) {
    cmd /c "powercfg /setacvalueindex scheme_current $subgroup $setting $ac >nul 2>&1"
    if ($LASTEXITCODE) { throw "powercfg could not set $setting" }
    if ($null -ne $dc) {
        cmd /c "powercfg /setdcvalueindex scheme_current $subgroup $setting $dc >nul 2>&1"
    }
}

Write-Host "Tuning this laptop as a work thin client"
Write-Host ""

Step "System Restore point 'Before thin client tuning'" {
    Enable-ComputerRestore -Drive "$env:SystemDrive\"
    # Windows allows one restore point per 24 h unless this is 0.
    Set-Dword 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' SystemRestorePointCreationFrequency 0
    Checkpoint-Computer -Description 'Before thin client tuning' -RestorePointType MODIFY_SETTINGS
}

# On 4 to 8 GB the alternative to compressing a page is paging it out to eMMC, which is far
# slower than decompressing. SysMain hosts memory compression, so it stays on too.
Step "Memory compression on (SysMain kept, it runs compression)" {
    Set-Service SysMain -StartupType Automatic
    Start-Service SysMain -ErrorAction SilentlyContinue
    if ((Get-MMAgent).MemoryCompression) {
        return 'already on'
    }
    Enable-MMAgent -MemoryCompression
    $global:restartNeeded = $true
}

# Battery first: Balanced, not High/Ultimate Performance. Only the charger (AC) values
# change below, except Wi-Fi, which gets a mild battery value (see settings at the top).
Step "Balanced power plan (battery life kept)" {
    cmd /c "powercfg /setactive SCHEME_BALANCED >nul 2>&1"
    if ($LASTEXITCODE) { throw 'powercfg could not switch the plan' }
}

Step "On the charger: Wi-Fi max performance; on battery: Wi-Fi saving $WifiPowerSavingOnBattery" {
    Set-PowerValue 19cbb8fa-5279-450e-9fac-8a3d5fedd0c1 12bbebe6-58d6-4636-95bb-3217ef867c1a 0 $WifiPowerSavingOnBattery
}

Step "On the charger: no USB selective suspend, no PCIe link power saving" {
    Set-PowerValue 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0
    Set-PowerValue sub_pciexpress ASPM 0
    cmd /c "powercfg /setactive scheme_current >nul 2>&1"
}

# Wi-Fi Direct shares the one Wi-Fi radio. When cross-device resume or sharing across
# devices uses it for discovery, the card leaves the access point's channel for a moment
# and RDP freezes for 2 to 3 s, then catches up: no packet loss, irregular bursts.
# The normal Wi-Fi connection is not touched.
Step "Wi-Fi Direct, cross-device features and Connected Devices Platform off" {
    if (-not $DisableWifiDirect) {
        return 'kept on (see settings at the top)'
    }
    Get-PnpDevice -FriendlyName 'Microsoft Wi-Fi Direct Virtual Adapter*' -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object Status -eq 'OK' | Disable-PnpDevice -Confirm:$false
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP' RomeSdkChannelUserAuthzPolicy 0
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CDP' NearShareChannelUserAuthzPolicy 0
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration' IsResumeAllowed 0
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CrossDeviceResume\Configuration' IsOneDriveResumeAllowed 0
    Stop-Process -Name CrossDeviceResume -Force -ErrorAction SilentlyContinue
    # Connected Devices Platform, the service under all cross-device features. Policy
    # "Continue experiences on this device" off, the system service disabled, and the
    # per-user service's template disabled (Set-Service refuses per-user services; every
    # user's CDPUserSvc_xxxxx copy is made from the template at sign-in).
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' EnableCdp 0
    Get-Service CDPUserSvc_* -ErrorAction SilentlyContinue | Stop-Service -Force -ErrorAction SilentlyContinue
    Stop-Service CDPSvc -Force -ErrorAction SilentlyContinue
    Set-Service CDPSvc -StartupType Disabled
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\CDPUserSvc' -Name Start -Value 4 -Type DWord
}

# Takes effect at the restart this script asks for (or Restart-NetAdapter).
Step "Realtek Wi-Fi power saving off (bLeisurePs, PciASPM in the driver key)" {
    if (-not $DisableRealtekWifiPowerSave) {
        return 'kept on (see settings at the top)'
    }
    $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
    $changed = @()
    foreach ($nic in Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object NdisPhysicalMedium -eq 9) {
        $key = Get-ChildItem $class -ErrorAction SilentlyContinue | Where-Object {
            (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).NetCfgInstanceId -eq $nic.InterfaceGuid
        } | Select-Object -First 1
        if (-not $key) { continue }
        $props = Get-ItemProperty $key.PSPath
        if ($null -eq $props.bLeisurePs) { continue }
        Write-Host "       $($nic.InterfaceDescription): bLeisurePs $($props.bLeisurePs) -> 0, PciASPM $($props.PciASPM) -> 0"
        Set-ItemProperty $key.PSPath -Name bLeisurePs -Value '0'
        if ($null -ne $props.PciASPM) { Set-ItemProperty $key.PSPath -Name PciASPM -Value '0' }
        $changed += $nic.Name
    }
    if (-not $changed) {
        return 'no Wi-Fi adapter with a Realtek bLeisurePs value'
    }
}

# 0x26: short, variable quanta with the biggest boost for the window in front. The
# Remote Desktop window is in front nearly all the time, so it gets the CPU first.
Step "CPU priority to the window in front (Remote Desktop)" {
    Set-Dword 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' Win32PrioritySeparation 38
}

Step "Background apps off (also saves battery)" {
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' LetAppsRunInBackground 2
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' GlobalUserDisabled 1
}

Step "Telemetry minimum, compatibility and CEIP tasks off" {
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' AllowTelemetry 0
    foreach ($t in '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
                   '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
                   '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
                   '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip') {
        cmd /c "schtasks /change /tn `"$t`" /disable >nul 2>&1"
    }
}

# Printing, Bluetooth, sound, webcam and Windows Update keep working: none of these.
Step "Services off: telemetry, WAP push, error reporting, maps, retail demo, fax" {
    foreach ($s in 'DiagTrack', 'dmwappushservice', 'WerSvc', 'MapsBroker', 'RetailDemo', 'Fax') {
        $svc = Get-Service $s -ErrorAction SilentlyContinue
        if ($svc) {
            Stop-Service $s -Force -ErrorAction SilentlyContinue
            Set-Service $s -StartupType Disabled
        }
    }
}

Step "Windows Search indexing off" {
    if (-not $DisableWindowsSearch) {
        return 'kept on (see settings at the top)'
    }
    Stop-Service WSearch -Force -ErrorAction SilentlyContinue
    Set-Service WSearch -StartupType Disabled
}

Step "Widgets, Copilot, Recall, Start menu web search off" {
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' AllowNewsAndInterests 0
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' TurnOffWindowsCopilot 1
    Set-Dword 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' TurnOffWindowsCopilot 1
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' DisableAIDataAnalysis 1
    Set-Dword 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' DisableSearchBoxSuggestions 1
}

Step "Tips, suggestions and silently installed apps off" {
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach ($v in 'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled',
                   'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled',
                   'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled') {
        Set-Dword $cdm $v 0
    }
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' DisableWindowsConsumerFeatures 1
}

Step "Game Bar and background game recording off (work machine)" {
    Set-Dword 'HKCU:\System\GameConfigStore' GameDVR_Enabled 0
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' AppCaptureEnabled 0
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' AllowGameDVR 0
    Set-Dword 'HKCU:\Software\Microsoft\GameBar' UseNexusForGameBarEnabled 0
}

Add-Type -Namespace ThinClient -Name Spi -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true)]
public static extern bool SystemParametersInfo(uint action, uint param, IntPtr vparam, uint winini);
'@

Step "Animations and transparency off" {
    # SPI_SETCLIENTAREAANIMATION = 0x1043 (Settings > Accessibility > Animation effects),
    # SPIF_UPDATEINIFILE | SPIF_SENDCHANGE = 3: saved and applied now.
    [ThinClient.Spi]::SystemParametersInfo(0x1043, 0, [IntPtr]::Zero, 3) | Out-Null
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' EnableTransparency 0
    Set-String 'HKCU:\Control Panel\Desktop\WindowMetrics' MinAnimate '0'
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' TaskbarAnimations 0
    Set-String 'HKCU:\Control Panel\Desktop' MenuShowDelay '0'
}

Step "No last-access timestamp writes (fewer eMMC writes)" {
    cmd /c "fsutil behavior set disablelastaccess 1 >nul 2>&1"
}

Step "Storage Sense on (cleans temp files and the recycle bin when space runs low)" {
    Set-Dword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy' '01' 1
}

Step "Reserved storage off" {
    if (-not $DisableReservedStorage) {
        return 'kept on (see settings at the top)'
    }
    cmd /c "DISM /Online /Set-ReservedStorageState /State:Disabled /Quiet >nul 2>&1"
    if ($LASTEXITCODE) { return 'Windows refused (an update is pending); run again after updating' }
}

Step "Hibernation off" {
    if (-not $DisableHibernation) {
        return 'kept on (a laptop hibernates at critical battery; see settings at the top)'
    }
    cmd /c "powercfg /hibernate off >nul 2>&1"
}

Step "Windows Update does not upload to other PCs" {
    Set-Dword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization' DODownloadMode 0
}

Step "Defender: scans at low priority, at most 20% CPU" {
    if (-not (Get-Command Set-MpPreference -ErrorAction SilentlyContinue)) {
        return 'Defender is not installed'
    }
    Set-MpPreference -ScanAvgCPULoadFactor 20
    if ((Get-Command Set-MpPreference).Parameters.ContainsKey('EnableLowCpuPriority')) {
        Set-MpPreference -EnableLowCpuPriority $true
    }
}

# Hardware acceleration stays on: unlike a VM, this laptop has a real GPU.
Step "Edge: sleeping tabs after 5 min, no startup boost, no background running" {
    $edge = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    Set-Dword $edge SleepingTabsEnabled 1
    Set-Dword $edge SleepingTabsTimeout 300
    Set-Dword $edge StartupBoostEnabled 0
    Set-Dword $edge BackgroundModeEnabled 0
}

Step "Chrome: Memory Saver, no background running" {
    $chrome = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    Set-Dword $chrome HighEfficiencyModeEnabled 1
    Set-Dword $chrome BackgroundModeEnabled 0
}

Step "Memory Integrity and VBS off" {
    if (-not $DisableVbs) {
        return 'kept on (security; see settings at the top)'
    }
    Set-Dword 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard' EnableVirtualizationBasedSecurity 0
    Set-Dword 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' Enabled 0
    $global:restartNeeded = $true
}

Step "Temp files cleaned" {
    foreach ($d in $env:TEMP, "$env:SystemRoot\Temp") {
        Get-ChildItem $d -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host ""
$os = Get-CimInstance Win32_OperatingSystem
$sys = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
Write-Host ("RAM {0:N1} GB, free disk on {1} {2:N1} GB" -f `
    ($os.TotalVisibleMemorySize / 1MB), $env:SystemDrive, ($sys.FreeSpace / 1GB))
Write-Host "Largest processes now:"
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 |
    Format-Table Name, @{ n = 'MB'; e = { [int]($_.WorkingSet64 / 1MB) } } -AutoSize | Out-Host

Write-Host "Restart Windows to apply everything." -ForegroundColor Cyan
Write-Host "Undo: rstrui.exe, pick 'Before thin client tuning'."
