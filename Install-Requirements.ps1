# Install-Requirements.ps1
# Memasang requirement untuk DebloatTV-GUI.ps1: adb (Android platform-tools) dan Python 3.12.
# - Unduh langsung dari sumber resmi (dl.google.com dan python.org).
# - Semua dipasang per-user, PATH diubah di tingkat User saja (TIDAK perlu admin).
# - Komponen yang sudah terpasang dilewati. PATH tidak diduplikasi.
# Jalankan lewat Install-Requirements.bat.

param(
    [string]$AdbDir = (Join-Path $env:LOCALAPPDATA 'Android\platform-tools'),
    [string]$PythonSeries = '3.12',
    [string]$PythonFallback = '3.12.10',
    [switch]$ForcePython,
    [switch]$ForceAdb
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest jauh lebih cepat tanpa progress bar (PS 5.1)
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

$script:Failed = $false
$script:PathChanged = $false

# ------------------------------------------------------------------ output
function Say([string]$Msg, [string]$Color = 'Gray') { Write-Host $Msg -ForegroundColor $Color }
function Step([string]$Msg) { Write-Host ''; Write-Host ('== ' + $Msg) -ForegroundColor Cyan }
function Ok([string]$Msg)   { Write-Host ('[OK]    ' + $Msg) -ForegroundColor Green }
function Warn([string]$Msg) { Write-Host ('[CATAT] ' + $Msg) -ForegroundColor Yellow }
function Fail([string]$Msg) { Write-Host ('[GAGAL] ' + $Msg) -ForegroundColor Red; $script:Failed = $true }

# Jalankan program native tanpa melempar exception saat ada output stderr (perilaku PS 5.1)
function Run-Native([string]$Exe, [string[]]$A) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return ((& $Exe @A 2>&1) | Out-String).Trim() } catch { return '' } finally { $ErrorActionPreference = $old }
}

# ------------------------------------------------------------------ PATH (User)
Add-Type -Namespace Win32 -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr hWnd, uint Msg, System.UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out System.UIntPtr lpdwResult);
'@

function Normalize-Dir([string]$p) {
    if (-not $p) { return '' }
    return ([Environment]::ExpandEnvironmentVariables($p.Trim())).TrimEnd('\').ToLowerInvariant()
}

function Get-UserPathRaw {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $false)
    try {
        $v = $key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $v) { return '' }
        return [string]$v
    } finally { $key.Close() }
}

function Add-UserPath([string]$Dir) {
    $raw = Get-UserPathRaw
    $want = Normalize-Dir $Dir
    foreach ($e in ($raw -split ';')) {
        if ($e -and (Normalize-Dir $e) -eq $want) { return $false }   # sudah ada
    }
    $new = if ($raw.Trim()) { $raw.TrimEnd(';') + ';' + $Dir } else { $Dir }
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
    try { $key.SetValue('Path', $new, [Microsoft.Win32.RegistryValueKind]::ExpandString) } finally { $key.Close() }

    # beri tahu Explorer dan program baru bahwa environment berubah
    $res = [UIntPtr]::Zero
    [void][Win32.Native]::SendMessageTimeout([IntPtr]0xFFFF, 0x1A, [UIntPtr]::Zero, 'Environment', 0x2, 5000, [ref]$res)
    $script:PathChanged = $true
    return $true
}

function Refresh-SessionPath {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::ExpandEnvironmentVariables((Get-UserPathRaw))
    $env:Path = (($m, $u) | Where-Object { $_ }) -join ';'
}

# ------------------------------------------------------------------ unduh
function Download-File([string]$Url, [string]$Dest) {
    Say ('Mengunduh: ' + $Url)
    Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing
    if (-not (Test-Path $Dest) -or (Get-Item $Dest).Length -lt 1MB) { throw 'File hasil unduhan tidak valid (terlalu kecil).' }
    Say ('Selesai: {0:N1} MB' -f ((Get-Item $Dest).Length / 1MB))
}

function Url-Exists([string]$Url) {
    try {
        $r = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing
        return ($r.StatusCode -eq 200)
    } catch { return $false }
}

# ------------------------------------------------------------------ cek Python
function Find-Python3 {
    # 1) py launcher (cara yang dipakai GUI), 2) python di PATH selain stub Microsoft Store
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) {
        $v = Run-Native $py.Source @('-3', '--version')
        if ($v -match '^Python 3\.\d+') { return [pscustomobject]@{ Cmd = $py.Source; Version = $v } }
    }
    $pt = Get-Command python -ErrorAction SilentlyContinue
    if ($pt -and $pt.Source -notlike '*\WindowsApps\*') {
        $v = Run-Native $pt.Source @('--version')
        if ($v -match '^Python 3\.\d+') { return [pscustomobject]@{ Cmd = $pt.Source; Version = $v } }
    }
    return $null
}

function Invoke-Py($Py, [string[]]$PyArgs) {
    $a = @()
    if ($Py.Cmd -like '*\py.exe') { $a += '-3' }
    $a += $PyArgs
    return (Run-Native $Py.Cmd $a)
}

function Resolve-PythonInstallerUrl {
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'amd64' }
    $versions = @()
    try {
        $html = (Invoke-WebRequest -Uri 'https://www.python.org/ftp/python/' -UseBasicParsing).Content
        $pat = '(?<=href=")' + [regex]::Escape($PythonSeries) + '\.\d+(?=/")'
        $versions = @([regex]::Matches($html, $pat) | ForEach-Object { [version]$_.Value } | Sort-Object -Descending | ForEach-Object { $_.ToString() })
    } catch {
        Warn 'Tidak bisa membaca daftar versi python.org, memakai versi cadangan.'
    }
    if ($versions -notcontains $PythonFallback) { $versions += $PythonFallback }
    # Rilis 3.12.x terbaru hanya source (tanpa installer Windows), jadi cari versi tertinggi yang punya installer.
    foreach ($v in $versions) {
        $u = "https://www.python.org/ftp/python/$v/python-$v-$arch.exe"
        if (Url-Exists $u) { return [pscustomobject]@{ Version = $v; Url = $u } }
    }
    throw "Installer Python $PythonSeries untuk Windows ($arch) tidak ditemukan di python.org."
}

# ------------------------------------------------------------------ ADB
function Install-Adb {
    Step 'adb (Android platform-tools)'
    Refresh-SessionPath
    $existing = Get-Command adb -ErrorAction SilentlyContinue
    if ($existing -and -not $ForceAdb) {
        $v = (Run-Native $existing.Source @('version')).Split("`n")[0].Trim()
        Ok ('adb sudah ada di PATH: ' + $existing.Source + ' (' + $v + ')')
        return
    }

    $adbExe = Join-Path $AdbDir 'adb.exe'
    if ((Test-Path $adbExe) -and -not $ForceAdb) {
        Say ('adb.exe sudah ada di ' + $AdbDir + ', hanya menambahkan ke PATH.')
    } else {
        $tmp = Join-Path $env:TEMP ('platform-tools-' + [guid]::NewGuid().ToString('N') + '.zip')
        $ext = Join-Path $env:TEMP ('platform-tools-' + [guid]::NewGuid().ToString('N'))
        try {
            Download-File 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip' $tmp
            Expand-Archive -Path $tmp -DestinationPath $ext -Force
            $src = Join-Path $ext 'platform-tools'
            if (-not (Test-Path (Join-Path $src 'adb.exe'))) { throw 'adb.exe tidak ditemukan di dalam zip.' }

            # hentikan adb server yang masih berjalan agar file tidak terkunci saat ditimpa
            if (Test-Path $adbExe) { [void](Run-Native $adbExe @('kill-server')) }
            Get-Process adb -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

            if (Test-Path $AdbDir) { Remove-Item $AdbDir -Recurse -Force }
            New-Item -ItemType Directory -Force -Path (Split-Path $AdbDir -Parent) | Out-Null
            Move-Item -Path $src -Destination $AdbDir
            Ok ('platform-tools dipasang di ' + $AdbDir)
        } finally {
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
            Remove-Item $ext -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    if (Add-UserPath $AdbDir) { Ok ('Ditambahkan ke PATH (User): ' + $AdbDir) } else { Say 'Folder adb sudah ada di PATH (User).' }
    Refresh-SessionPath
}

# ------------------------------------------------------------------ Python
function Install-Python {
    Step ("Python $PythonSeries")
    Refresh-SessionPath
    $found = Find-Python3
    if ($found -and -not $ForcePython) {
        Ok ('Python 3 sudah ada: ' + $found.Version + ' (' + $found.Cmd + ')')
        if ($found.Version -notmatch ('^Python ' + [regex]::Escape($PythonSeries))) {
            Warn ("Versi terpasang bukan $PythonSeries. Jika install dependensi CleanYourTV gagal, jalankan ulang dengan -ForcePython.")
        }
        return
    }

    $info = Resolve-PythonInstallerUrl
    $exe = Join-Path $env:TEMP ('python-' + $info.Version + '-setup.exe')
    try {
        Download-File $info.Url $exe

        $sig = Get-AuthenticodeSignature -FilePath $exe
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Python Software Foundation') {
            throw ('Tanda tangan installer tidak valid (' + $sig.Status + '). Dibatalkan demi keamanan.')
        }
        Ok 'Tanda tangan installer valid (Python Software Foundation).'

        Say ('Memasang Python ' + $info.Version + ' untuk akun ini (tanpa admin)... tunggu beberapa menit.')
        $installArgs = @('/quiet', 'InstallAllUsers=0', 'PrependPath=1', 'Include_launcher=1', 'InstallLauncherAllUsers=0',
                  'Include_pip=1', 'Include_test=0', 'Include_doc=0', 'Shortcuts=0', 'AssociateFiles=0')
        $p = Start-Process -FilePath $exe -ArgumentList $installArgs -Wait -PassThru
        if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { throw ('Installer Python keluar dengan kode ' + $p.ExitCode + '.') }
        $script:PathChanged = $true
        Ok ('Python ' + $info.Version + ' terpasang.')
    } finally {
        Remove-Item $exe -Force -ErrorAction SilentlyContinue
    }

    Refresh-SessionPath
    $pyDir = Join-Path $env:LOCALAPPDATA ('Programs\Python\Python' + ($PythonSeries -replace '\.', ''))
    if (Test-Path $pyDir) {
        [void](Add-UserPath $pyDir)                              # jaga-jaga jika PrependPath tidak menulis
        [void](Add-UserPath (Join-Path $pyDir 'Scripts'))
        $launcherDir = Join-Path $env:LOCALAPPDATA 'Programs\Python\Launcher'
        if (Test-Path (Join-Path $launcherDir 'py.exe')) { [void](Add-UserPath $launcherDir) }
        Refresh-SessionPath
    }
}

# ------------------------------------------------------------------ verifikasi
function Verify-All {
    Step 'Verifikasi'
    Refresh-SessionPath

    $a = Get-Command adb -ErrorAction SilentlyContinue
    if ($a) {
        $v = (Run-Native $a.Source @('version')).Split("`n")[0].Trim()
        Ok ('adb     : ' + $v + '  [' + $a.Source + ']')
    } else { Fail 'adb tidak ditemukan di PATH.' }

    $py = Find-Python3
    if ($py) {
        Ok ('python  : ' + $py.Version + '  [' + $py.Cmd + ']')
        $pipV = Invoke-Py $py @('-m', 'pip', '--version')
        if ($pipV -match '^pip ') { Ok ('pip     : ' + $pipV.Split(' ')[1]) } else { Fail 'pip tidak tersedia pada Python ini.' }
        $venvOut = Invoke-Py $py @('-c', 'import venv, ensurepip; print(12345)')
        if ($venvOut -eq '12345') { Ok 'venv    : tersedia' } else { Fail 'modul venv/ensurepip tidak tersedia (dibutuhkan GUI untuk membuat virtualenv).' }
    } else { Fail 'Python 3 tidak ditemukan.' }
}

# ------------------------------------------------------------------ main
Write-Host ''
Write-Host 'Install requirement DebloatTV: adb + Python 3' -ForegroundColor White
Write-Host ('Akun: ' + $env:USERNAME + ' (per-user, tanpa admin)') -ForegroundColor DarkGray

try { Install-Adb }    catch { Fail ('adb: ' + $_.Exception.Message) }
try { Install-Python } catch { Fail ('Python: ' + $_.Exception.Message) }
try { Verify-All }     catch { Fail ('Verifikasi: ' + $_.Exception.Message) }

Write-Host ''
if ($script:Failed) {
    Say 'Ada langkah yang gagal. Baca pesan [GAGAL] di atas, lalu jalankan ulang skrip ini.' 'Red'
    Say 'Cek juga koneksi internet dan apakah antivirus/firewall memblokir unduhan dari dl.google.com atau python.org.' 'Yellow'
} else {
    Say 'Semua requirement siap.' 'Green'
    if ($script:PathChanged) {
        Say 'PATH baru berubah: TUTUP semua jendela GUI/terminal yang sedang terbuka, lalu buka lagi DebloatTV-GUI.bat.' 'Yellow'
    }
}
exit ([int]$script:Failed)
