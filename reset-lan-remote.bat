<# :
@echo off
REM ===== Batch part: ask for Admin, then run the PowerShell part below =====
title LAN Remote - Reset
set "SCRIPT=%~f0"
fltmc >nul 2>&1
if errorlevel 1 (
  echo Requesting administrator rights...
  powershell -NoProfile -Command "Start-Process -FilePath $env:SCRIPT -Verb RunAs"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex (Get-Content -LiteralPath $env:SCRIPT -Raw -Encoding UTF8)"
if errorlevel 1 pause
exit /b
#>

# ================= PowerShell part =================
# คืนสภาพเครื่องให้เหมือนก่อนรัน lan-remote-windows: ปิดรีโมท เอารหัสออก ถอน SSH
# ย้อนเฉพาะสิ่งที่สคริปต์หลักเป็นคนทำ (อ่านจาก HKLM:\SOFTWARE\LanRemote) ของเดิมในเครื่องไม่แตะ
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'Continue'

$RuleSsh    = 'LAN-Remote-SSH'
$RuleRdpTcp = 'LAN-Remote-RDP-TCP'
$RuleRdpUdp = 'LAN-Remote-RDP-UDP'
$TsKey      = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
$MarkKey    = 'HKLM:\SOFTWARE\LanRemote'
$DefaultPassword = 'cmns'   # รหัสที่สคริปต์หลักตั้งให้ ใช้เช็คเวลาร่องรอยหาย

# ลองล็อกอินด้วยรหัสที่ให้ คืน true ถ้าผ่าน (ใช้เดาว่ารหัสปัจจุบันคือ cmns ที่สคริปต์เคยตั้ง)
function Test-Logon([string]$user, [string]$pass) {
    if (-not ('LanRemote.Logon' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace LanRemote {
    public static class Logon {
        [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        static extern bool LogonUser(string user, string domain, string password, int type, int provider, out IntPtr token);
        [DllImport("kernel32.dll")]
        static extern bool CloseHandle(IntPtr handle);
        public static bool Try(string user, string pass) {
            IntPtr token;
            if (LogonUser(user, ".", pass, 2, 0, out token)) { CloseHandle(token); return true; }
            return false;
        }
    }
}
'@
    }
    [LanRemote.Logon]::Try($user, $pass)
}

function Write-Step([string]$t) { Write-Host ""; Write-Host "  [>] " -ForegroundColor Cyan -NoNewline; Write-Host $t -ForegroundColor White }
function Write-Ok([string]$t)   { Write-Host "      [+] $t" -ForegroundColor Green }
function Write-Warn([string]$t) { Write-Host "      [!] $t" -ForegroundColor Yellow }
function Write-Skip([string]$t) { Write-Host "      [-] $t" -ForegroundColor DarkGray }

$editionId = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
$isHome    = $editionId -like 'Core*'
$marks     = Get-ItemProperty -Path $MarkKey -ErrorAction SilentlyContinue

try {
    Clear-Host
    Write-Host ""
    Write-Host "  == LAN REMOTE : RESET ==" -ForegroundColor Cyan
    Write-Host "  คืนสภาพเครื่องให้เหมือนก่อนรัน lan-remote-windows" -ForegroundColor DarkGray

    # ---------- 1. ปิดรีโมท (ลบ firewall, หยุด sshd, ปิด RDP) ----------
    Write-Step "ปิดรีโมท"
    $RuleSsh, $RuleRdpTcp, $RuleRdpUdp | ForEach-Object {
        Get-NetFirewallRule -Name $_ -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    }
    if (Get-Service sshd -ErrorAction SilentlyContinue) {
        Stop-Service sshd -Force -ErrorAction SilentlyContinue
        Set-Service sshd -StartupType Manual
    }
    if (-not $isHome) { Set-ItemProperty -Path $TsKey -Name fDenyTSConnections -Value 1 }
    Write-Ok "ปิด SSH และ Remote Desktop แล้ว"

    # ---------- 2. เอารหัสออก เฉพาะ user ที่สคริปต์เป็นคนตั้งให้ ----------
    Write-Step "คืนรหัสผ่าน"
    $pwUser = $marks.SetPasswordFor
    # ไม่มีร่องรอย (เช่นตั้งรหัสด้วยสคริปต์ตัวเก่า) แต่รหัสปัจจุบันยังเป็น cmns -> เอาออกให้
    if (-not $pwUser -and (Test-Logon $env:USERNAME $DefaultPassword)) {
        $pwUser = $env:USERNAME
        Write-Warn "ไม่เจอร่องรอย แต่รหัสของ '$pwUser' คือ '$DefaultPassword' - จะเอาออกให้"
    }
    if (-not $pwUser) {
        Write-Skip "ไม่พบรหัส '$DefaultPassword' ที่สคริปต์ตั้งไว้ - ไม่แตะรหัสเดิม"
    } else {
        # เอารหัสออกเลยตามที่สั่ง (ไม่ถามยืนยัน) - ลบเฉพาะ user ที่สคริปต์เป็นคนตั้งให้เท่านั้น
        try {
            ([ADSI]"WinNT://$env:COMPUTERNAME/$pwUser,user").SetPassword('')
            Remove-ItemProperty -Path $MarkKey -Name 'SetPasswordFor' -ErrorAction SilentlyContinue
            Write-Ok "เอารหัสออกแล้ว - user '$pwUser' กลับเป็นไม่มีรหัส"
            Write-Host "      (เครื่องนี้ตอนนี้ไม่มีรหัส ใครก็เปิดเครื่องเข้าได้)" -ForegroundColor DarkGray
        } catch {
            Write-Warn "เอารหัสออกไม่สำเร็จ: $($_.Exception.Message)"
        }
    }

    # ---------- 3. ถอน OpenSSH Server เฉพาะเมื่อสคริปต์เป็นคนติดตั้ง ----------
    Write-Step "คืน SSH"
    $sshCap = $marks.InstalledSsh
    if (-not $sshCap) {
        Write-Skip "สคริปต์ไม่ได้ติดตั้ง OpenSSH ให้ (มีอยู่ก่อนแล้ว หรือไม่เคยติดตั้ง) - ไม่ถอน"
    } else {
        Write-Host "      กำลังถอน OpenSSH Server ($sshCap)..." -ForegroundColor DarkGray
        try {
            Remove-WindowsCapability -Online -Name $sshCap -ErrorAction Stop | Out-Null
            Remove-ItemProperty -Path $MarkKey -Name 'InstalledSsh' -ErrorAction SilentlyContinue
            Write-Ok "ถอน OpenSSH Server แล้ว"
        } catch {
            Write-Warn "ถอนไม่สำเร็จ: $($_.Exception.Message)"
        }
    }

    # ---------- 4. ลบร่องรอยถ้าไม่เหลืออะไรแล้ว ----------
    $left = Get-ItemProperty -Path $MarkKey -ErrorAction SilentlyContinue
    $names = if ($left) { $left.PSObject.Properties.Name | Where-Object { $_ -notlike 'PS*' } } else { @() }
    if ($names.Count -eq 0) { Remove-Item -Path $MarkKey -Force -ErrorAction SilentlyContinue }

    Write-Host ""
    Write-Host "  เสร็จแล้ว เครื่องคืนสภาพเหมือนก่อนรันสคริปต์" -ForegroundColor Green
    Write-Host ""
    Read-Host "  กด Enter เพื่อปิดหน้าต่าง" | Out-Null
} catch {
    Write-Host "  ผิดพลาด: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "  กด Enter เพื่อปิดหน้าต่าง" | Out-Null
}
