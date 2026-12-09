@echo off
setlocal
title Gaming Optimizer
:: ============================================================================
::  Gaming Optimizer for Windows 11
::  - Creates a System Restore point first (roll back via rstrui.exe)
::  - Reboot required after running
:: ============================================================================

:: ---- Auto-elevate to Administrator ----
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting administrator rights...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo.
echo ===== [1/12] Creating System Restore point =====
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" /v SystemRestorePointCreationFrequency /t REG_DWORD /d 0 /f >nul
powershell -NoProfile -Command "Enable-ComputerRestore -Drive ($env:SystemDrive + '\') -ErrorAction SilentlyContinue; Checkpoint-Computer -Description 'Before Gaming Optimizer' -RestorePointType MODIFY_SETTINGS"
if %errorlevel% neq 0 (
    echo WARNING: Restore point could not be created.
    choice /c YN /m "Continue anyway"
    if errorlevel 2 exit /b
)

echo.
echo ===== [2/12] Memory Manager (MMAgent) =====
:: Memory compression + page combining cost CPU cycles. Keep enabled if you have 8GB RAM or less.
powershell -NoProfile -Command "Disable-MMAgent -MemoryCompression -ErrorAction SilentlyContinue; Disable-MMAgent -PageCombining -ErrorAction SilentlyContinue"

echo.
echo ===== [3/12] Power plan =====
:: Ultimate Performance (create once, reuse on re-runs). Falls back to High Performance.
powershell -NoProfile -Command ^
  "$l = powercfg /list | Out-String;" ^
  "if ($l -match '([0-9a-f-]{36})\s+\(Ultimate Performance\)') { $g = $matches[1] }" ^
  "else { $o = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 | Out-String; if ($o -match '([0-9a-f-]{36})') { $g = $matches[1] } }" ^
  "if ($g) { powercfg -setactive $g; Write-Host 'Ultimate Performance active' } else { powercfg -setactive SCHEME_MIN; Write-Host 'High Performance active' }"
:: Tune the active plan (AC power): no CPU throttling/core parking, no USB/PCIe power saving
powercfg -setacvalueindex scheme_current sub_processor PROCTHROTTLEMIN 100 >nul 2>&1
powercfg -setacvalueindex scheme_current sub_processor CPMINCORES 100 >nul 2>&1
powercfg -setacvalueindex scheme_current 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0 >nul 2>&1
powercfg -setacvalueindex scheme_current sub_pciexpress ASPM 0 >nul 2>&1
powercfg -setactive scheme_current
:: Global power throttling off (stops Windows from throttling "background" game threads)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" /v PowerThrottlingOff /t REG_DWORD /d 1 /f >nul
:: Hibernation off (frees disk space = RAM size, disables Fast Startup for clean boots)
powercfg -h off

echo.
echo ===== [4/12] Game Mode ON, Game DVR / background recording OFF =====
reg add "HKCU\Software\Microsoft\GameBar" /v AutoGameModeEnabled /t REG_DWORD /d 1 /f >nul
reg add "HKCU\Software\Microsoft\GameBar" /v AllowAutoGameMode /t REG_DWORD /d 1 /f >nul
reg add "HKCU\System\GameConfigStore" /v GameDVR_Enabled /t REG_DWORD /d 0 /f >nul
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f >nul
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /t REG_DWORD /d 0 /f >nul

echo.
echo ===== [5/12] GPU: Hardware-accelerated GPU scheduling =====
reg add "HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" /v HwSchMode /t REG_DWORD /d 2 /f >nul

echo.
echo ===== [6/12] CPU / multimedia scheduler priorities =====
:: Favor foreground app (short, variable quanta, max foreground boost)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl" /v Win32PrioritySeparation /t REG_DWORD /d 38 /f >nul
:: MMCSS: reserve minimum CPU for background tasks, remove network throttling
set "MM=HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
reg add "%MM%" /v SystemResponsiveness /t REG_DWORD /d 10 /f >nul
reg add "%MM%" /v NetworkThrottlingIndex /t REG_DWORD /d 0xffffffff /f >nul
reg add "%MM%\Tasks\Games" /v "GPU Priority" /t REG_DWORD /d 8 /f >nul
reg add "%MM%\Tasks\Games" /v Priority /t REG_DWORD /d 6 /f >nul
reg add "%MM%\Tasks\Games" /v "Scheduling Category" /t REG_SZ /d High /f >nul
reg add "%MM%\Tasks\Games" /v "SFIO Priority" /t REG_SZ /d High /f >nul
:: Let games' high-resolution timer requests apply globally (Win11 change)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v GlobalTimerResolutionRequests /t REG_DWORD /d 1 /f >nul
:: Make sure the slow HPET-forced clock isn't set
bcdedit /deletevalue useplatformclock >nul 2>&1

echo.
echo ===== [7/12] Input: raw mouse, no accessibility hotkey popups =====
reg add "HKCU\Control Panel\Mouse" /v MouseSpeed /t REG_SZ /d 0 /f >nul
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold1 /t REG_SZ /d 0 /f >nul
reg add "HKCU\Control Panel\Mouse" /v MouseThreshold2 /t REG_SZ /d 0 /f >nul
reg add "HKCU\Control Panel\Accessibility\StickyKeys" /v Flags /t REG_SZ /d 506 /f >nul
reg add "HKCU\Control Panel\Accessibility\ToggleKeys" /v Flags /t REG_SZ /d 58 /f >nul
reg add "HKCU\Control Panel\Accessibility\Keyboard Response" /v Flags /t REG_SZ /d 122 /f >nul

echo.
echo ===== [8/12] Network latency =====
:: Disable Nagle's algorithm on all interfaces (helps games using TCP)
for /f "delims=" %%i in ('reg query "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"') do (
    reg add "%%i" /v TcpAckFrequency /t REG_DWORD /d 1 /f >nul
    reg add "%%i" /v TCPNoDelay /t REG_DWORD /d 1 /f >nul
)
netsh int tcp set global autotuninglevel=normal >nul
netsh int tcp set global rss=enabled >nul
netsh int tcp set heuristics disabled >nul
:: Stop NICs from power-saving / sleeping
powershell -NoProfile -Command "Get-NetAdapter -Physical | ForEach-Object { Disable-NetAdapterPowerManagement -Name $_.Name -NoRestart -ErrorAction SilentlyContinue }"
:: No peer-to-peer Windows Update uploads eating bandwidth
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" /v DODownloadMode /t REG_DWORD /d 0 /f >nul

echo.
echo ===== [9/12] Background apps, telemetry, widgets =====
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" /v GlobalUserDisabled /t REG_DWORD /d 1 /f >nul
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Search" /v BackgroundAppGlobalToggle /t REG_DWORD /d 0 /f >nul
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f >nul
reg add "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests /t REG_DWORD /d 0 /f >nul
:: Disable telemetry/scheduled compat-appraiser tasks that spike CPU/disk
schtasks /change /tn "\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser" /disable >nul 2>&1
schtasks /change /tn "\Microsoft\Windows\Application Experience\ProgramDataUpdater" /disable >nul 2>&1
schtasks /change /tn "\Microsoft\Windows\Customer Experience Improvement Program\Consolidator" /disable >nul 2>&1
schtasks /change /tn "\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip" /disable >nul 2>&1

echo.
echo ===== [10/12] Services =====
:: DiagTrack = telemetry, dmwappushservice = WAP push telemetry,
:: SysMain = Superfetch (disk/CPU churn; leave ON if Windows is on a hard drive),
:: MapsBroker = offline maps, RetailDemo, WerSvc = error reporting
for %%s in (DiagTrack dmwappushservice SysMain MapsBroker RetailDemo WerSvc) do (
    sc stop %%s >nul 2>&1
    sc config %%s start= disabled >nul 2>&1
)
:: NOTE: Xbox services are left alone on purpose (Game Pass / Xbox app need them)

echo.
echo ===== [11/12] Visual effects and file system =====
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v EnableTransparency /t REG_DWORD /d 0 /f >nul
reg add "HKCU\Control Panel\Desktop\WindowMetrics" /v MinAnimate /t REG_SZ /d 0 /f >nul
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v TaskbarAnimations /t REG_DWORD /d 0 /f >nul
reg add "HKCU\Control Panel\Desktop" /v MenuShowDelay /t REG_SZ /d 0 /f >nul
:: Don't write "last accessed" timestamps on every file read
fsutil behavior set disablelastaccess 1 >nul
:: Clean temp files
del /f /s /q "%TEMP%\*" >nul 2>&1
del /f /s /q "%SystemRoot%\Temp\*" >nul 2>&1

echo.
echo ===== [12/12] OPTIONAL: Core Isolation / VBS =====
echo Disabling Memory Integrity (HVCI) + VBS typically gives 5-15%% more FPS,
echo but REDUCES SECURITY against kernel-level malware. Some anti-cheats
echo (e.g. certain FACEIT/Vanguard configs) may require it ON.
choice /c YN /m "Disable Memory Integrity and VBS"
if errorlevel 2 goto skipvbs
reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 0 /f >nul
reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /v Enabled /t REG_DWORD /d 0 /f >nul
echo VBS / Memory Integrity disabled.
:skipvbs

echo.
echo ============================================================================
echo  Done. A REBOOT is required for most changes to take effect.
echo  To undo everything: run rstrui.exe and pick "Before Gaming Optimizer".
echo ============================================================================
choice /c YN /m "Reboot now"
if errorlevel 2 exit /b
shutdown /r /t 5
