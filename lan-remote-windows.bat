<# :
@echo off
REM ===== Batch part: ask for Admin, then run the PowerShell part below =====
title LAN Remote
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
# เปิดรีโมทเข้าเครื่องนี้ (SSH + Remote Desktop) เฉพาะเครื่องในวงแลนเดียวกัน
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'Continue'

$RuleSsh    = 'LAN-Remote-SSH'
$RuleRdpTcp = 'LAN-Remote-RDP-TCP'
$RuleRdpUdp = 'LAN-Remote-RDP-UDP'
$TsKey      = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
$MarkKey    = 'HKLM:\SOFTWARE\LanRemote'   # จดว่าสคริปต์เปลี่ยนอะไรไป ให้ตัว reset ย้อนเฉพาะของตัวเอง
$Width      = 48
$DefaultPassword = 'cmns'   # รหัสที่ตั้งให้ เมื่อ user ยังไม่มีรหัส
$Fx         = $true         # เอฟเฟกต์หน้าจอแบบแฮกเกอร์ ($false = ปิด ขึ้นผลทันที)

# ---------- ตัวช่วยจัดหน้าจอ ----------
# ความกว้างที่เห็นจริง: สระบน/ล่างและวรรณยุกต์ไทยไม่กินช่อง จึงต้องตัดออกก่อนนับ
function Get-Width([string]$s) { ($s -replace '[ัิ-ฺ็-๎]', '').Length }
function Get-Padded([string]$s, [int]$w) { $s + (' ' * [Math]::Max(0, $w - (Get-Width $s))) }

# ---------- เอฟเฟกต์หน้าจอ (ของประดับล้วนๆ ไม่กระทบการทำงาน ปิดได้ที่ $Fx ด้านบน) ----------
# พิมพ์ทีละตัวเหมือนมีคนกำลังพิมพ์
function Write-Type([string]$text, [string]$color = 'Green', [int]$ms = 6) {
    if (-not $Fx) { Write-Host $text -ForegroundColor $color; return }
    foreach ($ch in $text.ToCharArray()) {
        Write-Host $ch -ForegroundColor $color -NoNewline
        Start-Sleep -Milliseconds $ms
    }
    Write-Host ""
}

# ฝนตัวเลขไหลลงจอ
function Show-Rain([int]$rows = 16) {
    if (-not $Fx) { return }
    $cols = 72
    try { $cols = [Math]::Max(20, [Math]::Min(72, [Console]::WindowWidth - 2)) } catch { }
    $glyphs = '01010101ABCDEF#$%&*+<>'
    $rand   = New-Object Random
    for ($r = 0; $r -lt $rows; $r++) {
        $sb = New-Object Text.StringBuilder
        for ($c = 0; $c -lt $cols; $c++) {
            if ($rand.Next(100) -lt 42) { [void]$sb.Append($glyphs[$rand.Next($glyphs.Length)]) } else { [void]$sb.Append(' ') }
        }
        $color = if ($rand.Next(4) -eq 0) { 'Green' } else { 'DarkGreen' }
        Write-Host $sb.ToString() -ForegroundColor $color
        Start-Sleep -Milliseconds 35
    }
    Start-Sleep -Milliseconds 150
    Clear-Host
}

# แถบวิ่งจาก 0 ถึง 100%
function Write-Bar([string]$label) {
    if (-not $Fx) { return }
    $w = 24
    for ($i = 0; $i -le $w; $i += 2) {
        $bar = ('█' * $i) + ('░' * ($w - $i))
        $pct = '{0,3}' -f [int]($i * 100 / $w)
        Write-Host ("`r    " + (Get-Padded $label 22) + "[$bar] $pct%") -ForegroundColor DarkGreen -NoNewline
        Start-Sleep -Milliseconds 25
    }
    Write-Host ""
}

# ป้ายผลลัพธ์กะพริบตอนจบ: เขียวถ้ารีโมทเปิดได้จริง แดงถ้าเปิดไม่ได้
function Show-Verdict([bool]$ok) {
    $text  = if ($ok) { '>>>   ACCESS GRANTED   <<<' } else { '>>>   LINK FAILED   <<<' }
    $color = if ($ok) { 'Green' } else { 'Red' }
    $pad   = ' ' * [Math]::Max(2, [int](($Width + 4 - $text.Length) / 2))
    Write-Host ""
    if ($Fx) {
        for ($i = 0; $i -lt 3; $i++) {
            Write-Host ("`r" + $pad + $text) -ForegroundColor $color -NoNewline
            Start-Sleep -Milliseconds 130
            Write-Host ("`r" + $pad + (' ' * $text.Length)) -NoNewline
            Start-Sleep -Milliseconds 90
        }
        if ($ok) { try { [Console]::Beep(880, 70); [Console]::Beep(1320, 110) } catch { } }
    }
    Write-Host ("`r" + $pad + $text) -ForegroundColor $color
}

function Write-Banner {
    $logo = @'
   _      _   _  _   ___ ___ __  __  ___ _____ ___
  | |    /_\ | \| | | _ \ __|  \/  |/ _ \_   _| __|
  | |__ / _ \| .` | |   / _|| |\/| | (_) || | | _|
  |____/_/ \_\_|\_| |_|_\___|_|  |_|\___/ |_| |___|
'@ -split "`r?`n"
    Write-Host ""
    foreach ($line in $logo) { Write-Host $line -ForegroundColor Green; if ($Fx) { Start-Sleep -Milliseconds 60 } }
    Write-Host ("  " + ('═' * ($Width + 2))) -ForegroundColor DarkGreen
    Write-Host "   รีโมทเข้าเครื่องนี้ เฉพาะเครื่องในวงแลนเดียวกัน" -ForegroundColor DarkGray
    # ลายเซ็นคนทำ
    $sig = @'
 _  __    __________ _   _  ____ ___   ___  _
| |/ /   |__  / ____| \ | |/ ___/ _ \ / _ \| |
| ' /_____ / /|  _| |  \| | |  | | | | | | | |
| . \_____/ /_| |___| |\  | |__| |_| | |_| | |___
|_|\_\   /____|_____|_| \_|\____\___/ \___/|_____|
'@ -split "`r?`n"
    Write-Host ""
    Write-Host "   ─── สคริปต์โดย ───" -ForegroundColor DarkGray
    foreach ($line in $sig) { Write-Host ("  " + $line) -ForegroundColor DarkGreen }
}

# ฉากเปิด: ฝนตัวเลข โลโก้ แล้วบรรทัดสถานะ (ชื่อเครื่องกับ user เป็นค่าจริง)
function Start-Intro {
    try { $Host.UI.RawUI.WindowTitle = 'LAN REMOTE :: LINK' } catch { }
    try { $Host.UI.RawUI.BackgroundColor = 'Black' } catch { }
    Clear-Host
    Show-Rain
    Write-Banner
    Write-Host ""
    Write-Type "  [*] BOOTING LAN-REMOTE ..............  OK"
    Write-Type "  [*] TARGET    : $env:COMPUTERNAME"
    Write-Type "  [*] OPERATOR  : $env:USERNAME"
    Write-Type "  [*] PRIVILEGE : ADMINISTRATOR"
    Write-Bar  'SCANNING INTERFACES'
    Write-Bar  'OPENING SECURE LINK'
}

function Write-Section([string]$t) {
    $n = [Math]::Max(3, $Width - 3 - (Get-Width $t))
    Write-Host ""
    Write-Host "  ── " -ForegroundColor DarkGreen -NoNewline
    Write-Host $t -ForegroundColor Green -NoNewline
    Write-Host (" " + ('─' * $n)) -ForegroundColor DarkGreen
}
function Write-Row([string]$label, [string]$value, [string]$color = 'Gray') {
    Write-Host ("     " + (Get-Padded $label 16)) -ForegroundColor DarkGray -NoNewline
    Write-Host $value -ForegroundColor $color
}
function Write-Step([string]$t) { Write-Host ""; Write-Host "  [>] " -ForegroundColor Green -NoNewline; Write-Type $t 'White' 4 }
function Write-Ok([string]$t)   { Write-Host "      [+] $t" -ForegroundColor Green }
function Write-Warn([string]$t) { Write-Host "      [!] $t" -ForegroundColor Yellow }
function Write-Status([string]$name, [string]$port, [string]$state, [string]$color) {
    Write-Host "     ■ " -ForegroundColor $color -NoNewline
    Write-Host (Get-Padded $name 16) -NoNewline
    Write-Host ("พอร์ต " + (Get-Padded $port 6)) -ForegroundColor DarkGray -NoNewline
    Write-Host $state -ForegroundColor $color
}
function Write-Cmd([string]$how, [string]$command) {
    Write-Host "     $how" -ForegroundColor DarkGray
    # ไฮไลต์พื้นเหลืองตัวดำ เหมือนปากกาเน้นข้อความ ลากคลุมได้ตัวอักษรล้วน copy ง่าย
    Write-Host "       " -NoNewline
    Write-Host " $command " -ForegroundColor Black -BackgroundColor Yellow
}

# ---------- ตัวช่วยระบบ ----------
# จดร่องรอยว่าสคริปต์เปลี่ยนอะไร เพื่อให้ reset ย้อนเฉพาะสิ่งที่ตัวเองทำ ไม่แตะของเดิมในเครื่อง
function Set-Mark([string]$name, $value) {
    if (-not (Test-Path $MarkKey)) { New-Item -Path $MarkKey -Force | Out-Null }
    Set-ItemProperty -Path $MarkKey -Name $name -Value $value
}

function Test-Listening($port) {
    [bool](Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
}

# กฎ Firewall: รับเฉพาะเครื่องในวงแลนเดียวกัน (LocalSubnet) เท่านั้น
function Set-LanRule($name, $display, $proto, $port) {
    Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -Name $name -DisplayName $display -Direction Inbound -Action Allow `
        -Protocol $proto -LocalPort $port -RemoteAddress LocalSubnet -Profile Any -Enabled True | Out-Null
}

# Windows รุ่น Home ไม่มีตัวรับ Remote Desktop (EditionID ขึ้นต้นด้วย Core)
$editionId = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
$isHome    = $editionId -like 'Core*'

# ---------- รหัสผ่านเครื่อง ----------
# SSH และ Remote Desktop ไม่รับ user ที่ไม่มีรหัส จึงต้องตั้งให้ก่อนเปิดรีโมท
# set = ตั้งให้รอบนี้, has = มีรหัสอยู่แล้ว, ms = บัญชี Microsoft, other = ไม่ใช่บัญชีในเครื่อง, failed = ตั้งไม่สำเร็จ
$PasswordState = 'has'

# ลองล็อกอินด้วยรหัสว่าง คืนค่า 0 = ผ่าน ไม่งั้นคืนรหัส error ของ Windows
function Get-BlankLogonError([string]$user) {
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
        public static int TryBlank(string user) {
            IntPtr token;
            if (LogonUser(user, ".", "", 2, 0, out token)) { CloseHandle(token); return 0; }
            return Marshal.GetLastWin32Error();
        }
    }
}
'@
    }
    [LanRemote.Logon]::TryBlank($user)
}

function Set-PasswordIfBlank {
    Write-Step "เช็ครหัสผ่านเครื่อง"
    $user  = $env:USERNAME
    $local = Get-LocalUser -Name $user -ErrorAction SilentlyContinue
    if (-not $local) {
        $script:PasswordState = 'other'
        Write-Ok "user นี้ไม่ใช่บัญชีในเครื่อง - ไม่แตะรหัส"
        return
    }
    if ($local.PrincipalSource -eq 'MicrosoftAccount') {
        $script:PasswordState = 'ms'
        Write-Ok "บัญชี Microsoft มีรหัสอยู่แล้ว"
        return
    }
    # 0 = รหัสว่างล็อกอินผ่าน, 1327 = รหัสว่างถูกต้องแต่ Windows ห้ามใช้รหัสว่างช่องทางนี้
    # อย่างอื่น (เช่น 1326 รหัสผิด) = มีรหัสอยู่แล้ว
    $err = Get-BlankLogonError $user
    if ($err -ne 0 -and $err -ne 1327) {
        Write-Ok "มีรหัสอยู่แล้ว - ไม่แตะ"
        return
    }
    # ใช้ "เปลี่ยนรหัส" (ใส่รหัสเดิม = ว่าง) ไม่ใช่ "รีเซ็ตรหัส"
    # เพราะรีเซ็ตจะทำให้รหัสที่เบราว์เซอร์และ Windows จำไว้ของ user นี้เปิดไม่ได้อีก
    try {
        ([ADSI]"WinNT://$env:COMPUTERNAME/$user,user").ChangePassword('', $DefaultPassword)
        $script:PasswordState = 'set'
        Set-Mark 'SetPasswordFor' $user   # reset จะเอารหัสออกเฉพาะ user นี้ ที่สคริปต์เป็นคนตั้ง
        Write-Ok "เครื่องไม่มีรหัส - ตั้งให้เป็น $DefaultPassword แล้ว"
    } catch {
        $script:PasswordState = 'failed'
        $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
        Write-Warn "เครื่องไม่มีรหัส แต่ตั้งรหัสไม่สำเร็จ: $msg"
    }
}

# ---------- เปิด / ปิด ----------
function Enable-Remote {
    Write-Step "เปิด SSH (พอร์ต 22)"
    if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
        Write-Host "    กำลังติดตั้ง OpenSSH Server (ต้องต่อเน็ต อาจใช้เวลาหลายนาที)..." -ForegroundColor DarkGray
        $cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
        if ($cap -and $cap.State -ne 'Installed') {
            Add-WindowsCapability -Online -Name $cap.Name | Out-Null
            Set-Mark 'InstalledSsh' $cap.Name   # reset จะถอน ssh เฉพาะเมื่อสคริปต์เป็นคนติดตั้งเอง
        }
    }
    if (Get-Service sshd -ErrorAction SilentlyContinue) {
        Set-Service sshd -StartupType Automatic
        Start-Service sshd
        Set-LanRule $RuleSsh 'LAN Remote - SSH (22)' TCP 22
        # กฎเดิมของ Windows รับจากทุกที่ -> บีบให้เหลือแค่วงแลน
        Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue |
            Set-NetFirewallRule -RemoteAddress LocalSubnet
        if (Test-Listening 22) { Write-Ok "พร้อมใช้" } else { Write-Warn "ยังไม่เปิดพอร์ต 22" }
    } else {
        Write-Warn "ติดตั้ง OpenSSH Server ไม่สำเร็จ (เช็คว่าเครื่องต่อเน็ตอยู่ แล้วรันใหม่)"
    }

    Write-Step "เปิด Remote Desktop (พอร์ต 3389)"
    if ($isHome) {
        Write-Warn "Windows รุ่น Home ($editionId) รับ Remote Desktop ไม่ได้ - ใช้ได้แค่ SSH"
    } else {
        Set-ItemProperty -Path $TsKey -Name fDenyTSConnections -Value 0
        Set-ItemProperty -Path "$TsKey\WinStations\RDP-Tcp" -Name UserAuthentication -Value 1
        Set-LanRule $RuleRdpTcp 'LAN Remote - RDP (3389 TCP)' TCP 3389
        Set-LanRule $RuleRdpUdp 'LAN Remote - RDP (3389 UDP)' UDP 3389
        Start-Service TermService -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        if (Test-Listening 3389) { Write-Ok "พร้อมใช้" } else { Write-Warn "ยังไม่เปิดพอร์ต 3389 (ลองรีสตาร์ทเครื่อง)" }
    }
}

function Disable-Remote {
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
}

# ---------- หน้าสรุปข้อมูล ----------
function Show-Info {
    $user = $env:USERNAME
    $isMs = (Get-LocalUser -Name $user -ErrorAction SilentlyContinue).PrincipalSource -eq 'MicrosoftAccount'
    $ssh  = Test-Listening 22
    $rdp  = (-not $isHome) -and (Test-Listening 3389)
    $nets = @(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' })
    $os   = Get-CimInstance Win32_OperatingSystem

    Write-Section "เครื่องนี้"
    Write-Row "ชื่อเครื่อง" $env:COMPUTERNAME
    Write-Row "Windows"   "$($os.Caption) ($editionId)"
    Write-Row "User"      $user 'White'
    if ($isMs) { Write-Row "รหัสผ่าน" "รหัสบัญชี Microsoft (ใช้ PIN ไม่ได้)" }
    elseif ($PasswordState -eq 'set')    { Write-Row "รหัสผ่าน" "$DefaultPassword (เพิ่งตั้งให้ เพราะเครื่องไม่มีรหัส)" 'Yellow' }
    elseif ($PasswordState -eq 'failed') { Write-Row "รหัสผ่าน" "ยังไม่มีรหัส - รีโมทเข้าไม่ได้จนกว่าจะตั้ง" 'Red' }
    else       { Write-Row "รหัสผ่าน" "รหัส Windows ของ user นี้" }

    Write-Section "เครือข่าย"
    if ($nets.Count -eq 0) { Write-Warn "ไม่เจอการ์ดแลน/ไวไฟที่ต่ออยู่ - เช็คว่าเครื่องต่อวงแลนแล้ว" }
    foreach ($n in $nets) {
        $ip  = $n.IPv4Address | Select-Object -First 1
        $cat = (Get-NetConnectionProfile -InterfaceIndex $n.InterfaceIndex -ErrorAction SilentlyContinue).NetworkCategory
        Write-Row "IP"       "$($ip.IPAddress)" 'Yellow'
        Write-Row "การ์ด"     "$($n.InterfaceAlias) ($cat)"
        Write-Row "Subnet"   "/$($ip.PrefixLength)"
        Write-Row "Gateway"  "$($n.IPv4DefaultGateway.NextHop)"
        Write-Row "MAC"      "$($n.NetAdapter.MacAddress)"
    }

    Write-Section "สถานะ"
    if ($ssh) { Write-Status 'SSH' '22' 'เปิด' 'Green' } else { Write-Status 'SSH' '22' 'ปิด' 'Red' }
    if ($rdp)        { Write-Status 'Remote Desktop' '3389' 'เปิด' 'Green' }
    elseif ($isHome) { Write-Status 'Remote Desktop' '3389' 'ใช้ไม่ได้ (Windows Home)' 'DarkGray' }
    else             { Write-Status 'Remote Desktop' '3389' 'ปิด' 'Red' }
    Write-Row "Firewall" "รับเฉพาะเครื่องในวงแลนเดียวกัน"

    $ipMain = if ($nets.Count -gt 0) { ($nets[0].IPv4Address | Select-Object -First 1).IPAddress } else { '<IP>' }
    Write-Section "วิธีเข้าจากเครื่องอื่น"
    if (-not $ssh -and -not $rdp) { Write-Host "     รีโมทปิดอยู่ - รันไฟล์นี้อีกครั้งเพื่อเปิด" -ForegroundColor DarkGray }
    # คำสั่งแรกที่ใช้ได้ จะถูกคัดลอกเข้า clipboard ให้อัตโนมัติ (ssh มาก่อนเพราะใช้ได้ทั้ง Mac/Windows)
    $copyCmd = $null
    if ($ssh) {
        $sshCmd = "ssh $user@$ipMain"
        Write-Cmd "SSH - พิมพ์ใน Terminal (Mac/Windows)" $sshCmd
        if (-not $copyCmd) { $copyCmd = $sshCmd }
    }
    if ($rdp) {
        $rdpCmd = "mstsc /v:$ipMain"
        Write-Cmd "จอ - จาก Windows: กด Win+R แล้ววาง" $rdpCmd
        Write-Cmd "จอ - จาก Mac: แอป Windows App > Add PC > ใส่" "$ipMain"
        if (-not $copyCmd) { $copyCmd = $rdpCmd }
    }
    if ($copyCmd) {
        try {
            Set-Clipboard -Value $copyCmd -ErrorAction Stop
            Write-Host ""
            Write-Host "     [คัดลอกแล้ว] " -ForegroundColor Green -NoNewline
            Write-Host "$copyCmd" -ForegroundColor White -NoNewline
            Write-Host "  - ไปวางที่เครื่องอื่นได้เลย (Ctrl+V / Cmd+V)" -ForegroundColor DarkGray
        } catch { }
    }

    Write-Host ""
    Write-Host ("  " + ('─' * ($Width + 2))) -ForegroundColor DarkGreen
    Write-Host "   ถ้าเครื่องนี้หลับ (Sleep) จะรีโมทเข้าไม่ได้" -ForegroundColor DarkGray
}

# ---------- เริ่มทำงาน ----------
try {
    Start-Intro
    Set-PasswordIfBlank
    Enable-Remote
    # ป้ายเขียวขึ้นเฉพาะเมื่อมีช่องทางรีโมทเปิดอยู่จริง
    Show-Verdict ((Test-Listening 22) -or ((-not $isHome) -and (Test-Listening 3389)))
    Show-Info
    Write-Host ""
    Write-Host "   Enter = ปิดหน้าต่าง (รีโมทยังเปิดอยู่)    OFF = ปิดรีโมท" -ForegroundColor White
    Write-Host "   root@lan-remote:~# " -ForegroundColor Green -NoNewline
    $ans = Read-Host
    if ("$ans".Trim() -ieq 'off') {
        Disable-Remote
        Write-Type "  [*] LINK TERMINATED" 'Red'
        Show-Info
        Write-Host ""
        Read-Host "   กด Enter เพื่อปิดหน้าต่าง" | Out-Null
    }
} catch {
    Write-Host "  ผิดพลาด: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "  กด Enter เพื่อปิดหน้าต่าง" | Out-Null
}
