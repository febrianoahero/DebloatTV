# DebloatTV-GUI.ps1
# GUI WPF untuk debloat Android TV (CleanYourTV), restore, install APK, dan uninstall aplikasi.
# Letakkan di C:\DebloatTV\ bersama folder repo cleanyourtv.
# APK launcher ditaruh di folder Launcher\, APK aplikasi lain di folder App\. Jalankan lewat DebloatTV-GUI.bat.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Continue'

$script:Root = $PSScriptRoot
$script:ConfigPath = Join-Path $script:Root 'config.json'
$script:LogPath = Join-Path $script:Root 'gui-log.txt'
$script:LauncherDir = Join-Path $script:Root 'Launcher'
$script:AppDir = Join-Path $script:Root 'App'
$script:Target = ''
$script:TvHost = ''
$script:Repo = $null
$script:Info = $null
$script:Busy = $false
$script:AdbExe = $null
$script:ListDirs = New-Object System.Collections.ArrayList
$script:DbPaths = New-Object System.Collections.ArrayList
$script:InPaths = New-Object System.Collections.ArrayList
$script:PkgList = New-Object System.Collections.ArrayList
$script:Pkg3 = @{}
$script:LockedPkg = $null
$script:CheckedDb = @{}
$script:CheckedIn = @{}
$script:PkgNames = @{}
$script:SavedLauncher = 'ArsyanTV'
$script:SavedIp = ''

# ------------------------------------------------------------------ config
function Load-Config {
    if (-not (Test-Path $script:ConfigPath)) { return }
    try {
        $j = Get-Content $script:ConfigPath -Raw | ConvertFrom-Json
        if ($j.ip) { $script:SavedIp = [string]$j.ip }
        if ($j.launcher) { $script:SavedLauncher = [string]$j.launcher }
        if ($j.checkedDb) { foreach ($pr in $j.checkedDb.PSObject.Properties) { $script:CheckedDb[$pr.Name] = [bool]$pr.Value } }
        if ($j.checkedIn) { foreach ($pr in $j.checkedIn.PSObject.Properties) { $script:CheckedIn[$pr.Name] = [bool]$pr.Value } }
        if ($j.pkgNames) { foreach ($pr in $j.pkgNames.PSObject.Properties) { $script:PkgNames[$pr.Name] = [string]$pr.Value } }
    } catch { }
}

function Save-Config {
    try {
        Capture-Checks
        $cfg = [ordered]@{
            ip        = $script:txtIp.Text.Trim()
            launcher  = [string]$script:cbLauncher.SelectedItem
            checkedDb = $script:CheckedDb
            checkedIn = $script:CheckedIn
            pkgNames  = $script:PkgNames
        }
        ($cfg | ConvertTo-Json -Depth 4) | Set-Content -Path $script:ConfigPath -Encoding UTF8
    } catch { }
}

# ------------------------------------------------------------------ util UI
function Pump {
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Background)
}

function Write-Log([string]$Msg, [string]$Level = 'info') {
    $color = @{ info = '#4B5563'; ok = '#15803D'; err = '#B91C1C'; warn = '#A16207' }[$Level]
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Msg
    try { Add-Content -Path $script:LogPath -Value $line -ErrorAction SilentlyContinue } catch { }
    if ($script:rtb) {
        $par = New-Object System.Windows.Documents.Paragraph (New-Object System.Windows.Documents.Run $line)
        $par.Margin = '0'
        $par.Foreground = $color
        $script:rtb.Document.Blocks.Add($par)
        $script:rtb.ScrollToEnd()
    }
    Pump
}

function Msg([string]$Text, [string]$Title = 'Debloat Android TV', [string]$Buttons = 'OK', [string]$Icon = 'Information') {
    return [string][System.Windows.MessageBox]::Show($script:form, $Text, $Title, $Buttons, $Icon)
}

function Add-Check($List, [string]$Text, [bool]$Checked, [bool]$Enabled = $true) {
    # TextBlock dipakai agar garis bawah (_) pada nama tidak hilang
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = $Text
    $cb = New-Object System.Windows.Controls.CheckBox
    $cb.Content = $tb
    $cb.IsChecked = $Checked
    $cb.IsEnabled = $Enabled
    [void]$List.Items.Add($cb)
}

function Wait-UI([int]$Ms) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $Ms) {
        Pump
        Start-Sleep -Milliseconds 30
    }
}

function Set-Busy([bool]$On) {
    $script:Busy = $On
    foreach ($c in @($script:tabs, $script:btnConn, $script:txtIp)) { $c.IsEnabled = -not $On }
    $script:progress.IsIndeterminate = $On
    $script:progress.Visibility = if ($On) { 'Visible' } else { 'Hidden' }
    Pump
}

function Run-Safe([scriptblock]$Block) {
    if ($script:Busy) { return }
    Set-Busy $true
    try { & $Block }
    catch {
        Write-Log ("ERROR: " + $_.Exception.Message) 'err'
        [void](Msg ("Terjadi error:`r`n" + $_.Exception.Message) 'Error' 'OK' 'Error')
    }
    finally { Set-Busy $false }
}

function Show-TextDialog([string]$Title, [string]$Text, [string]$OkText) {
    $x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Width="700" Height="580"
        WindowStartupLocation="CenterOwner" ShowInTaskbar="False" Background="#F6F7F9" FontFamily="Segoe UI" FontSize="13">
  <DockPanel Margin="18">
    <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0"/>
    <TextBox IsReadOnly="True" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" FontFamily="Consolas" Padding="10" BorderBrush="#E5E7EB"/>
  </DockPanel>
</Window>
"@
    $f = [System.Windows.Markup.XamlReader]::Parse($x)
    $f.Resources = $script:form.Resources
    $f.Owner = $script:form
    $f.Title = $Title
    $bar = $f.Content.Children[0]
    $f.Content.Children[1].Text = $Text
    $cn = New-Object System.Windows.Controls.Button
    $cn.Content = 'Batal'; $cn.IsCancel = $true; $cn.Margin = '0,0,8,0'
    $ok = New-Object System.Windows.Controls.Button
    $ok.Content = $OkText; $ok.IsDefault = $true
    $ok.Style = $script:form.FindResource('Primary')
    $ok.Add_Click({ param($s, $e) [System.Windows.Window]::GetWindow($s).DialogResult = $true })
    [void]$bar.Children.Add($cn)
    [void]$bar.Children.Add($ok)
    return ($f.ShowDialog() -eq $true)
}

# ------------------------------------------------------------------ native / adb
function Quote-Arg([string]$a) {
    if ($a -match '[\s"]') { return '"' + ($a -replace '"', '\"') + '"' }
    return $a
}

function Invoke-Native([string]$Exe, [string[]]$ArgList) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = (($ArgList | ForEach-Object { Quote-Arg $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $tOut = $p.StandardOutput.ReadToEndAsync()
    $tErr = $p.StandardError.ReadToEndAsync()
    while (-not $p.HasExited) {
        Pump
        Start-Sleep -Milliseconds 40
    }
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = ($tOut.Result + $tErr.Result) }
}

function Invoke-Adb([string[]]$A) {
    return (Invoke-Native $script:AdbExe (@('-s', $script:Target) + $A))
}

function Get-Prop([string]$Name) {
    return ((Invoke-Adb @('shell', 'getprop', $Name)).Out).Trim()
}

function Read-Ip {
    $ip = $script:txtIp.Text.Trim()
    if ($ip -notmatch '^\d{1,3}(\.\d{1,3}){3}(:\d+)?$') {
        [void](Msg 'Format IP tidak valid. Contoh: 192.168.1.50' 'IP' 'OK' 'Warning')
        return $false
    }
    if ($ip -notmatch ':') { $ip = "${ip}:5555" }
    $script:Target = $ip
    $script:TvHost = $ip.Split(':')[0]
    return $true
}

function Test-Connect {
    $c = Invoke-Native $script:AdbExe @('connect', $script:Target)
    Write-Log ($c.Out.Trim())
    Wait-UI 1500
    $s = Invoke-Native $script:AdbExe @('-s', $script:Target, 'get-state')
    return ($s.Out.Trim() -eq 'device')
}

function Ensure-Connected {
    if (-not (Read-Ip)) { return $false }
    $s = Invoke-Native $script:AdbExe @('-s', $script:Target, 'get-state')
    if ($s.Out.Trim() -eq 'device') { return $true }
    while ($true) {
        if (Test-Connect) { return $true }
        $a = Msg ("Tidak bisa terhubung ke $($script:Target).`r`n`r`nCek di TV: Opsi Pengembang > ADB debugging aktif, lalu setujui prompt 'Allow USB debugging?' (centang Always allow).`r`n`r`nCoba lagi?") 'Koneksi ADB' 'YesNo' 'Warning'
        if ($a -ne 'Yes') { return $false }
    }
}

function Get-TvInfo {
    return [ordered]@{
        Manufacturer = Get-Prop 'ro.product.manufacturer'
        Brand        = Get-Prop 'ro.product.brand'
        Model        = Get-Prop 'ro.product.model'
        Device       = Get-Prop 'ro.product.device'
        Name         = Get-Prop 'ro.product.name'
        VendorModel  = Get-Prop 'ro.product.vendor.model'
        VendorDevice = Get-Prop 'ro.product.vendor.device'
        BuildProduct = Get-Prop 'ro.build.product'
        Android      = Get-Prop 'ro.build.version.release'
    }
}

function Show-Info {
    if ($script:Info) {
        $script:lblInfo.Text = ("{0} {1} ({2}), Android {3}" -f $script:Info.Manufacturer, $script:Info.Model, $script:Info.Device, $script:Info.Android)
        $script:lblState.Text = 'Terhubung'
        $script:dot.Fill = '#16A34A'
    } else {
        $script:lblInfo.Text = 'Aktifkan ADB debugging di TV, lalu masukkan alamat IP-nya.'
        $script:lblState.Text = 'Belum terhubung'
        $script:dot.Fill = '#C4C9D2'
    }
}

function Get-Packages([string]$Flag) {
    $a = @('shell', 'pm', 'list', 'packages')
    if ($Flag) { $a += $Flag }
    $r = Invoke-Adb $a
    return @($r.Out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -like 'package:*' } | ForEach-Object { $_.Substring(8) } | Sort-Object)
}

function Get-HomeLine {
    $r = Invoke-Adb @('shell', 'cmd', 'package', 'resolve-activity', '--brief', '-a', 'android.intent.action.MAIN', '-c', 'android.intent.category.HOME')
    $lines = @($r.Out -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($lines.Count -eq 0) { return '' }
    return $lines[$lines.Count - 1]
}

function Get-HomePkg {
    $l = Get-HomeLine
    if ($l -match '^([A-Za-z0-9_.]+)/') {
        $p = $Matches[1]
        if ($p -ne 'android') { return $p }
    }
    return $null
}

# ------------------------------------------------------------------ repo / list / python
function Ensure-Repo {
    $r = Get-ChildItem -Path $script:Root -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName 'tools\disable.ps1') } |
        Select-Object -First 1
    if (-not $r) {
        [void](Msg ("Repo cleanyourtv tidak ditemukan di " + $script:Root + " (harus ada tools\disable.ps1 di dalamnya).") 'Repo tidak ada' 'OK' 'Error')
        return $false
    }
    $script:Repo = $r.FullName
    return $true
}

function Normalize([string]$s) { return ($s.ToLower() -replace '[^a-z0-9]', '') }

function Find-ListCandidates($Info) {
    $ex = Join-Path $script:Repo 'examples'
    $generic = '^(generic|android|unknown|tv|atv|google)$'
    $tokens = @($Info.Model, $Info.Device, $Info.Name, $Info.VendorModel, $Info.VendorDevice, $Info.BuildProduct) |
        Where-Object { $_ -and $_.Length -ge 4 -and $_ -notmatch $generic } |
        ForEach-Object { $_.Trim() } | Select-Object -Unique
    $brands = @($Info.Manufacturer, $Info.Brand) |
        Where-Object { $_ -and $_.Length -ge 3 } |
        ForEach-Object { Normalize $_ } | Select-Object -Unique
    $rows = @()
    foreach ($d in Get-ChildItem $ex -Directory) {
        if (-not (Test-Path (Join-Path $d.FullName 'debloat.txt'))) { continue }
        $text = ''
        foreach ($f in Get-ChildItem -Path (Join-Path $d.FullName '*') -Include *.txt, *.md -File -ErrorAction SilentlyContinue) {
            $text += (Get-Content $f.FullName -Raw -ErrorAction SilentlyContinue) + "`n"
        }
        $dirNorm = Normalize $d.Name
        $score = 0
        foreach ($t in $tokens) {
            $pat = '(?i)(?<![A-Za-z0-9])' + [regex]::Escape($t) + '(?![A-Za-z0-9])'
            if ([regex]::IsMatch($text, $pat)) { $score += 3 }
            $tn = Normalize $t
            if ($tn.Length -ge 4 -and $dirNorm.Contains($tn)) { $score += 2 }
        }
        if ($score -gt 0) {
            foreach ($b in $brands) { if ($dirNorm.Contains($b)) { $score += 1; break } }
            $rows += [pscustomobject]@{ Dir = $d; Score = $score }
        }
    }
    return @($rows | Sort-Object Score -Descending)
}

function Fill-ListCombos {
    if (-not (Ensure-Repo)) { return }
    $ex = Join-Path $script:Repo 'examples'
    if (-not (Test-Path $ex)) { return }
    $all = @(Get-ChildItem $ex -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'debloat.txt') } | Sort-Object Name)
    $cands = @()
    if ($script:Info) { $cands = @(Find-ListCandidates $script:Info | Where-Object { $_.Score -ge 3 }) }
    $script:ListDirs.Clear()
    [void]$script:ListDirs.Add($null)
    $texts = New-Object System.Collections.ArrayList
    [void]$texts.Add('-- pilih list debloat --')
    $used = @{}
    foreach ($c in $cands) {
        [void]$script:ListDirs.Add($c.Dir)
        [void]$texts.Add(("Cocok (skor {0}): {1}" -f $c.Score, $c.Dir.Name))
        $used[$c.Dir.FullName] = $true
    }
    foreach ($d in $all) {
        if ($used.ContainsKey($d.FullName)) { continue }
        [void]$script:ListDirs.Add($d)
        [void]$texts.Add($d.Name)
    }
    foreach ($cb in @($script:cbList, $script:cbListR)) {
        $cb.Items.Clear()
        foreach ($t in $texts) { [void]$cb.Items.Add($t) }
        if ($cands.Count -ge 1 -and ($cands.Count -eq 1 -or $cands[0].Score -gt $cands[1].Score)) { $cb.SelectedIndex = 1 } else { $cb.SelectedIndex = 0 }
    }
    if ($cands.Count -eq 0 -and $script:Info) {
        Write-Log 'Tidak ada list di examples\ yang cocok otomatis dengan TV ini, pilih manual.' 'warn'
    } elseif ($cands.Count -gt 1 -and $cands[0].Score -eq $cands[1].Score) {
        Write-Log 'Beberapa list punya skor sama, pilih salah satu secara manual.' 'warn'
    } elseif ($cands.Count -ge 1) {
        Write-Log ("List otomatis dipilih: " + $cands[0].Dir.Name) 'ok'
    }
}

function Get-SelectedDir($Combo) {
    $i = $Combo.SelectedIndex
    if ($i -le 0) { return $null }
    return $script:ListDirs[$i]
}

function View-List($Combo) {
    $d = Get-SelectedDir $Combo
    if (-not $d) { [void](Msg 'Pilih list debloat dulu.' 'List' 'OK' 'Warning'); return }
    $lp = Join-Path $d.FullName 'debloat.txt'
    [void](Show-TextDialog ("Isi list: " + $d.Name) ((Get-Content $lp -Raw)) 'Tutup')
}

function Get-Python {
    foreach ($c in @('py', 'python')) {
        if (Get-Command $c -ErrorAction SilentlyContinue) {
            $v = ((& $c --version 2>&1) | Out-String)
            if ($v -match 'Python 3') { return $c }
        }
    }
    return $null
}

function Ensure-Venv {
    $venvPy = Join-Path $script:Repo 'tools\venv\Scripts\python.exe'
    if (Test-Path $venvPy) { return $true }
    $py = Get-Python
    if (-not $py) {
        [void](Msg 'Python 3 tidak ditemukan. Install dari python.org (centang "Add to PATH"), lalu jalankan ulang.' 'Python' 'OK' 'Error')
        return $false
    }
    Write-Log 'Menyiapkan Python virtualenv untuk tools CleanYourTV (sekali saja)...' 'warn'
    $pyExe = (Get-Command $py).Source
    $r = Invoke-Native $pyExe @('-m', 'venv', (Join-Path $script:Repo 'tools\venv'))
    if ($r.Code -ne 0) { Write-Log $r.Out 'err'; return $false }
    $r = Invoke-Native $venvPy @('-m', 'pip', 'install', '-r', (Join-Path $script:Repo 'tools\requirements.txt'))
    if ($r.Code -ne 0) { Write-Log $r.Out 'err'; [void](Msg 'Gagal install dependensi Python (cek koneksi internet).' 'Python' 'OK' 'Error'); return $false }
    Write-Log 'Python siap.' 'ok'
    return $true
}

# Jalankan script repo di jendela konsol terpisah (agar prompt/output terlihat), tunggu sampai selesai.
function Run-ConsoleScript([string]$ScriptPath, [string]$ListPath) {
    $tpl = "& '{0}' -TvHost '{1}' '{2}'; `$c = `$LASTEXITCODE; Write-Host ''; Read-Host 'Selesai. Tekan Enter untuk menutup jendela ini' | Out-Null; exit `$c"
    $cmd = $tpl -f ($ScriptPath -replace "'", "''"), $script:TvHost, ($ListPath -replace "'", "''")
    $argStr = '-NoProfile -ExecutionPolicy Bypass -Command "' + $cmd + '"'
    $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argStr -WorkingDirectory $script:Repo -PassThru
    while (-not $p.HasExited) {
        Pump
        Start-Sleep -Milliseconds 150
    }
    $p.WaitForExit()
    return $p.ExitCode
}

# ------------------------------------------------------------------ daftar APK
# Launcher : folder Launcher\  (semua .apk di sana jadi pilihan launcher)
# Aplikasi : folder App\       (APK lain yang akan diinstall)
function Ensure-ApkFolders {
    foreach ($d in @($script:LauncherDir, $script:AppDir)) {
        if (-not (Test-Path $d)) {
            try {
                New-Item -ItemType Directory -Force -Path $d | Out-Null
                Write-Log ("Folder dibuat: " + $d) 'warn'
            } catch { Write-Log ("Gagal membuat folder " + $d + ": " + $_.Exception.Message) 'err' }
        }
    }
}

function Get-LauncherApks { return @(Get-ChildItem -Path $script:LauncherDir -Filter *.apk -File -ErrorAction SilentlyContinue | Sort-Object Name) }
function Get-AppApks { return @(Get-ChildItem -Path $script:AppDir -Filter *.apk -File -ErrorAction SilentlyContinue | Sort-Object Name) }

function Capture-Checks {
    if ($null -eq $script:clbApps) { return }
    for ($i = 0; $i -lt $script:DbPaths.Count; $i++) { $script:CheckedDb[$script:DbPaths[$i]] = [bool]$script:clbApps.Items[$i].IsChecked }
    for ($i = 0; $i -lt $script:InPaths.Count; $i++) { $script:CheckedIn[$script:InPaths[$i]] = $script:clbIn.Items[$i].IsChecked }
}

# Isi dropdown launcher dari folder Launcher\, pertahankan pilihan saat ini (atau yang tersimpan di config).
function Refresh-Launchers {
    $cur = [string]$script:cbLauncher.SelectedItem
    if (-not $cur) { $cur = $script:SavedLauncher }
    $script:cbLauncher.Items.Clear()
    foreach ($f in Get-LauncherApks) { [void]$script:cbLauncher.Items.Add([System.IO.Path]::GetFileNameWithoutExtension($f.Name)) }
    if ($script:cbLauncher.Items.Count -eq 0) { return }
    $idx = $script:cbLauncher.Items.IndexOf($cur)
    if ($idx -lt 0) { $idx = 0 }
    $script:cbLauncher.SelectedIndex = $idx
}

function Refresh-ApkLists {
    Capture-Checks
    Refresh-Launchers
    $entries = @()
    foreach ($f in Get-LauncherApks) { $entries += [pscustomobject]@{ Path = $f.FullName; Kind = 'Launcher'; Size = $f.Length } }
    foreach ($f in Get-AppApks) { $entries += [pscustomobject]@{ Path = $f.FullName; Kind = 'App'; Size = $f.Length } }
    $script:clbApps.Items.Clear(); $script:DbPaths.Clear()
    $script:clbIn.Items.Clear(); $script:InPaths.Clear()
    foreach ($en in $entries) {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($en.Path)
        $text = ("{0}   ({1:N1} MB)" -f $name, ($en.Size / 1MB))
        $chkIn = $false
        if ($script:CheckedIn.ContainsKey($en.Path)) { $chkIn = [bool]$script:CheckedIn[$en.Path] }
        Add-Check $script:clbIn ($text + "   [" + $en.Kind + "]") $chkIn
        [void]$script:InPaths.Add($en.Path)
        if ($en.Kind -eq 'App') {
            $chkDb = $true
            if ($script:CheckedDb.ContainsKey($en.Path)) { $chkDb = [bool]$script:CheckedDb[$en.Path] }
            Add-Check $script:clbApps $text $chkDb
            [void]$script:DbPaths.Add($en.Path)
        }
    }
    $nl = @($entries | Where-Object { $_.Kind -eq 'Launcher' }).Count
    $script:lblInHint.Text = ("{0} launcher di {1}, {2} aplikasi di {3}" -f $nl, $script:LauncherDir, $script:DbPaths.Count, $script:AppDir)
}

# APK dari luar folder Launcher\ dan App\ disalin ke App\, lalu dicentang di tab asalnya.
function Import-Apks([string[]]$Files, [string]$FromTab) {
    Ensure-ApkFolders
    foreach ($f in $Files) {
        if (-not $f -or $f -notmatch '\.apk$') { continue }
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { continue }
        $dir = (Split-Path $f -Parent).TrimEnd('\')
        $target = $f
        if (($dir -ine $script:LauncherDir.TrimEnd('\')) -and ($dir -ine $script:AppDir.TrimEnd('\'))) {
            $leaf = Split-Path $f -Leaf
            $target = Join-Path $script:AppDir $leaf
            try {
                Write-Log ("Menyalin " + $leaf + " ke folder App ...")
                Copy-Item -LiteralPath $f -Destination $target -Force
                Write-Log '  selesai' 'ok'
            } catch {
                Write-Log ("  GAGAL menyalin: " + $_.Exception.Message) 'err'
                continue
            }
        }
        if ($FromTab -eq 'db') { $script:CheckedDb[$target] = $true } else { $script:CheckedIn[$target] = $true }
    }
    Refresh-ApkLists
}

function Pick-Apks([string]$FromTab) {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'APK (*.apk)|*.apk'
    $dlg.Multiselect = $true
    $dlg.Title = 'Pilih file APK (akan disalin ke folder App)'
    if ($dlg.ShowDialog($script:form) -eq $true) {
        Import-Apks $dlg.FileNames $FromTab
    }
}

# ------------------------------------------------------------------ install satu APK
function Install-One([string]$Path) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    Write-Log ("Menginstall " + $name + " ...")
    $before = Get-Packages '-3'
    $r = Invoke-Adb @('install', '-r', '-g', $Path)
    if ($r.Out -match 'Success') {
        $after = Get-Packages '-3'
        $new = @($after | Where-Object { $before -notcontains $_ })
        if ($new.Count -eq 1) { $script:PkgNames[$new[0]] = $name }
        Write-Log ("  $name berhasil") 'ok'
        return $true
    }
    Write-Log ("  $name GAGAL: " + $r.Out.Trim()) 'err'
    return $false
}

# ------------------------------------------------------------------ aksi: debloat
function Do-Debloat {
    if (-not (Ensure-Repo)) { return }
    if (-not (Ensure-Connected)) { return }
    $script:Info = Get-TvInfo
    Show-Info
    $dir = Get-SelectedDir $script:cbList
    if (-not $dir) { [void](Msg 'Pilih list debloat dulu.' 'Debloat' 'OK' 'Warning'); return }
    $list = Join-Path $dir.FullName 'debloat.txt'
    $launcher = [string]$script:cbLauncher.SelectedItem
    if (-not $launcher) {
        [void](Msg ("Belum ada launcher. Taruh file APK launcher di folder:`r`n" + $script:LauncherDir + "`r`n`r`nlalu klik 'Muat ulang' di tab Install APK.") 'Launcher' 'OK' 'Warning')
        return
    }
    $launcherPath = Join-Path $script:LauncherDir ($launcher + '.apk')
    if (-not (Test-Path $launcherPath)) { [void](Msg ("File $launcher.apk tidak ada di " + $script:LauncherDir) 'Launcher' 'OK' 'Error'); return }

    $apps = @()
    for ($i = 0; $i -lt $script:DbPaths.Count; $i++) { if ($script:clbApps.Items[$i].IsChecked) { $apps += $script:DbPaths[$i] } }

    $summary = "TV     : {0} {1} ({2}), Android {3}`r`nList   : {4}`r`nLauncher: {5}`r`nAplikasi: {6}`r`n`r`n---- isi list debloat ----`r`n" -f $script:Info.Manufacturer, $script:Info.Model, $script:Info.Device, $script:Info.Android, $dir.Name, $launcher, (($apps | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) }) -join ', ')
    if (-not (Show-TextDialog 'Periksa sebelum mulai' ($summary + (Get-Content $list -Raw)) 'Setuju, mulai')) { return }

    # backup
    $bk = Join-Path $script:Root ("backup\" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Force -Path $bk | Out-Null
    $script:Info.GetEnumerator() | ForEach-Object { "{0}={1}" -f $_.Key, $_.Value } | Out-File (Join-Path $bk 'tv-info.txt') -Encoding ascii
    (Invoke-Adb @('shell', 'pm', 'list', 'packages', '-s')).Out | Out-File (Join-Path $bk 'packages-system.txt') -Encoding ascii
    (Invoke-Adb @('shell', 'pm', 'list', 'packages', '-3')).Out | Out-File (Join-Path $bk 'packages-3rdparty.txt') -Encoding ascii
    (Invoke-Adb @('shell', 'pm', 'list', 'packages', '-d')).Out | Out-File (Join-Path $bk 'disabled-before.txt') -Encoding ascii
    Write-Log ("Backup daftar paket: " + $bk)

    # install: launcher dulu
    Write-Log '[1/3] Install aplikasi' 'ok'
    if (-not (Install-One $launcherPath)) {
        [void](Msg "$launcher gagal terpasang. Debloat dibatalkan supaya TV tidak kehilangan launcher." 'Debloat dibatalkan' 'OK' 'Error')
        return
    }
    $ok = @($launcher); $fail = @()
    foreach ($a in $apps) {
        $n = [System.IO.Path]::GetFileNameWithoutExtension($a)
        if (Install-One $a) { $ok += $n } else { $fail += $n }
    }

    # launcher default
    Write-Log "[2/3] Jadikan $launcher launcher default" 'ok'
    while ($true) {
        $m = ("Di TV: tekan tombol HOME di remote, pilih {0}, lalu pilih 'Always' / 'Selalu'.`r`nJika pilihan tidak muncul, buka {0} dari Settings > Apps lalu tekan HOME lagi.`r`n`r`nKlik OK setelah selesai." -f $launcher)
        if ((Msg $m 'Jadikan launcher default' 'OKCancel' 'Information') -eq 'Cancel') {
            Write-Log 'Debloat dibatalkan sebelum tahap disable. Aplikasi sudah terpasang.' 'warn'
            return
        }
        $hl = Get-HomeLine
        $ans = Msg ("Launcher Home saat ini:`r`n{0}`r`n`r`nApakah Home sudah mengarah ke {1}?" -f $hl, $launcher) 'Konfirmasi Home' 'YesNo' 'Question'
        if ($ans -eq 'Yes') { break }
    }

    # debloat
    Write-Log '[3/3] Debloat dengan CleanYourTV' 'ok'
    if ((Msg 'Mulai debloat sekarang? Jendela konsol akan terbuka, dan TV akan meminta persetujuan "Allow USB debugging?" lagi untuk tool Python (centang Always allow).' 'Mulai debloat' 'YesNo' 'Question') -ne 'Yes') {
        Write-Log 'Dibatalkan. Aplikasi sudah terpasang.' 'warn'
        return
    }
    if (-not (Ensure-Venv)) { return }
    [void](Invoke-Native $script:AdbExe @('disconnect', $script:Target))
    $code = Run-ConsoleScript (Join-Path $script:Repo 'tools\disable.ps1') $list
    if ($code -eq 0) { Write-Log 'Debloat selesai.' 'ok' } else { Write-Log ("disable.ps1 selesai dengan kode $code - cek jendela konsol tadi.") 'warn' }
    Write-Log ("Terpasang: " + ($ok -join ', '))
    if ($fail.Count -gt 0) { Write-Log ("Gagal: " + ($fail -join ', ')) 'err' }
    Save-Config
    if ((Msg 'Reboot TV sekarang?' 'Selesai' 'YesNo' 'Question') -eq 'Yes') {
        [void](Invoke-Native $script:AdbExe @('connect', $script:Target))
        Wait-UI 1500
        [void](Invoke-Adb @('reboot'))
        Write-Log 'Perintah reboot dikirim.'
    }
}

# ------------------------------------------------------------------ aksi: restore
function Do-Restore {
    if (-not (Ensure-Repo)) { return }
    if (-not (Read-Ip)) { return }
    $dir = Get-SelectedDir $script:cbListR
    if (-not $dir) { [void](Msg 'Pilih list debloat dulu.' 'Restore' 'OK' 'Warning'); return }
    $list = Join-Path $dir.FullName 'debloat.txt'
    if ((Msg ("Restore memakai list:`r`n{0}`r`n`r`nPaket yang dimatikan saat debloat akan diaktifkan kembali (memakai record dari disable.ps1 di laptop ini). TV akan meminta persetujuan debugging lagi untuk tool Python.`r`n`r`nLanjutkan?" -f $dir.Name) 'Restore' 'YesNo' 'Question') -ne 'Yes') { return }
    if (-not (Ensure-Venv)) { return }
    [void](Invoke-Native $script:AdbExe @('disconnect', $script:Target))
    $code = Run-ConsoleScript (Join-Path $script:Repo 'tools\restore.ps1') $list
    if ($code -eq 0) { Write-Log 'Restore selesai. Disarankan reboot TV.' 'ok' } else { Write-Log ("restore.ps1 selesai dengan kode $code - cek jendela konsol tadi.") 'warn' }
}

# ------------------------------------------------------------------ aksi: install
function Do-Install {
    if (-not (Ensure-Connected)) { return }
    $sel = @()
    for ($i = 0; $i -lt $script:InPaths.Count; $i++) { if ($script:clbIn.Items[$i].IsChecked) { $sel += $script:InPaths[$i] } }
    if ($sel.Count -eq 0) { [void](Msg 'Centang minimal satu APK.' 'Install APK' 'OK' 'Warning'); return }
    $ok = @(); $fail = @()
    foreach ($p in $sel) {
        $n = [System.IO.Path]::GetFileNameWithoutExtension($p)
        if (Install-One $p) { $ok += $n } else { $fail += $n }
    }
    Save-Config
    $m = "Berhasil: " + ($(if ($ok.Count) { $ok -join ', ' } else { '-' }))
    if ($fail.Count -gt 0) { $m += "`r`nGagal: " + ($fail -join ', ') + "`r`n(lihat detail di log)" }
    [void](Msg $m 'Hasil install' 'OK' $(if ($fail.Count) { 'Warning' } else { 'Information' }))
}

# ------------------------------------------------------------------ aksi: uninstall
function Load-Packages {
    if (-not (Ensure-Connected)) { return }
    $script:Pkg3 = @{}
    foreach ($p in (Get-Packages '-3')) { $script:Pkg3[$p] = $true }
    if ($script:chkSys.IsChecked) { $all = @(Get-Packages '') } else { $all = @($script:Pkg3.Keys | Sort-Object) }
    $script:LockedPkg = Get-HomePkg
    $script:PkgList.Clear()
    $script:clbPk.Items.Clear()
    foreach ($p in $all) {
        $text = $p
        if ($script:PkgNames.ContainsKey($p)) { $text = ("{0}   ({1})" -f $script:PkgNames[$p], $p) }
        if ($p -eq $script:LockedPkg) { $text += '   [launcher aktif, dikunci]' }
        elseif (-not $script:Pkg3.ContainsKey($p)) { $text += '   [sistem]' }
        [void]$script:PkgList.Add($p)
        Add-Check $script:clbPk $text $false ($p -ne $script:LockedPkg)
    }
    Write-Log ("{0} paket dimuat." -f $script:PkgList.Count)
}

function Do-Uninstall {
    if (-not (Ensure-Connected)) { return }
    $sel = @()
    for ($i = 0; $i -lt $script:PkgList.Count; $i++) {
        if ($script:clbPk.Items[$i].IsChecked -and $script:PkgList[$i] -ne $script:LockedPkg) { $sel += $script:PkgList[$i] }
    }
    if ($sel.Count -eq 0) { [void](Msg 'Centang minimal satu aplikasi.' 'Uninstall' 'OK' 'Warning'); return }
    $hasSys = @($sel | Where-Object { -not $script:Pkg3.ContainsKey($_) }).Count -gt 0
    $names = ($sel | Select-Object -First 15) -join "`r`n"
    $m = "Uninstall {0} aplikasi:`r`n`r`n{1}" -f $sel.Count, $names
    if ($sel.Count -gt 15) { $m += "`r`n..." }
    if ($hasSys) { $m += "`r`n`r`nPERINGATAN: ada paket sistem. Mencopot paket sistem dapat membuat TV tidak stabil. Paket sistem hanya dicopot untuk user 0 dan bisa dipulihkan dengan restore/install-existing." }
    $icon = 'Question'; if ($hasSys) { $icon = 'Warning' }
    if ((Msg ($m + "`r`n`r`nLanjutkan?") 'Konfirmasi uninstall' 'YesNo' $icon) -ne 'Yes') { return }
    foreach ($p in $sel) {
        if ($script:Pkg3.ContainsKey($p)) { $a = @('shell', 'pm', 'uninstall', $p) } else { $a = @('shell', 'pm', 'uninstall', '--user', '0', $p) }
        $r = Invoke-Adb $a
        if ($r.Out -match 'Success') { Write-Log ("  $p dihapus") 'ok'; if ($script:PkgNames.ContainsKey($p)) { $script:PkgNames.Remove($p) } }
        else { Write-Log ("  $p GAGAL: " + $r.Out.Trim()) 'err' }
    }
    Save-Config
    Load-Packages
}

# ------------------------------------------------------------------ UI
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  Title="Debloat Android TV" Width="900" Height="760" MinWidth="780" MinHeight="660" WindowStartupLocation="CenterScreen"
  Background="#F6F7F9" Foreground="#16181D" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" AllowDrop="True" UseLayoutRounding="True">
<Window.Resources>
  <Style TargetType="Button">
    <Setter Property="Background" Value="White"/><Setter Property="Foreground" Value="#16181D"/>
    <Setter Property="BorderBrush" Value="#DCDFE5"/><Setter Property="Padding" Value="16,8"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
      <Border x:Name="b" CornerRadius="8" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}">
        <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.82"/></Trigger>
        <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#16181D"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.45"/></Trigger>
      </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
    <Setter Property="Background" Value="#2F5BEA"/><Setter Property="BorderBrush" Value="#2F5BEA"/><Setter Property="Foreground" Value="White"/>
  </Style>
  <Style TargetType="TabItem">
    <Setter Property="Foreground" Value="#6B7280"/><Setter Property="Cursor" Value="Hand"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem">
      <Border x:Name="b" CornerRadius="8" Padding="14,10" Margin="0,0,0,4" Background="Transparent">
        <ContentPresenter ContentSource="Header"/></Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#ECEEF2"/></Trigger>
        <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#E6ECFD"/><Setter Property="Foreground" Value="#2F5BEA"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
        <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="#DCE4FC"/></Trigger>
      </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="CheckBox"><Setter Property="Margin" Value="4,5"/><Setter Property="VerticalContentAlignment" Value="Center"/></Style>
  <Style TargetType="ComboBox"><Setter Property="Height" Value="36"/><Setter Property="Padding" Value="10,8"/></Style>
  <Style x:Key="H" TargetType="TextBlock"><Setter Property="FontSize" Value="20"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style x:Key="Sub" TargetType="TextBlock"><Setter Property="Foreground" Value="#6B7280"/><Setter Property="Margin" Value="0,3,0,14"/><Setter Property="TextWrapping" Value="Wrap"/></Style>
  <Style x:Key="Box" TargetType="Border"><Setter Property="BorderBrush" Value="#E5E7EB"/><Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="8"/><Setter Property="Padding" Value="8,4"/></Style>
</Window.Resources>
<Grid Margin="20">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="10"/><RowDefinition Height="*"/><RowDefinition Height="130"/></Grid.RowDefinitions>
  <Border Background="White" CornerRadius="12" Padding="18,14">
    <DockPanel>
      <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
        <TextBox x:Name="txtIp" Width="180" Height="36" Padding="8,0" VerticalContentAlignment="Center" BorderBrush="#DCDFE5" ToolTip="Alamat IP TV, contoh 192.168.1.50"/>
        <Button x:Name="btnConn" Content="Hubungkan" Margin="8,0,0,0" Style="{StaticResource Primary}"/>
      </StackPanel>
      <StackPanel>
        <StackPanel Orientation="Horizontal">
          <Ellipse x:Name="dot" Width="9" Height="9" Margin="0,2,8,0" Fill="#C4C9D2"/>
          <TextBlock x:Name="lblState" FontSize="16" FontWeight="SemiBold"/>
        </StackPanel>
        <TextBlock x:Name="lblInfo" Foreground="#6B7280" Margin="0,4,12,0" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
    </DockPanel>
  </Border>
  <ProgressBar x:Name="progress" Grid.Row="1" Height="3" VerticalAlignment="Center" Foreground="#2F5BEA" Background="Transparent" BorderThickness="0" Visibility="Hidden"/>
  <TabControl x:Name="tabs" Grid.Row="2" Background="Transparent" BorderThickness="0">
    <TabControl.Template><ControlTemplate TargetType="TabControl">
      <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="140"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <StackPanel IsItemsHost="True" Margin="0,0,12,0"/>
        <Border Grid.Column="1" Background="White" CornerRadius="12" Padding="20"><ContentPresenter ContentSource="SelectedContent"/></Border>
      </Grid></ControlTemplate></TabControl.Template>

    <TabItem Header="Debloat"><DockPanel>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource H}" Text="Debloat TV"/>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" Text="List dipilih otomatis setelah TV terhubung. Launcher (folder Launcher) dipasang pertama dan dijadikan Home; aplikasi dari folder App."/>
      <DockPanel DockPanel.Dock="Top"><Button x:Name="btnView" DockPanel.Dock="Right" Content="Lihat isi" Margin="8,0,0,0"/><ComboBox x:Name="cbList"/></DockPanel>
      <DockPanel DockPanel.Dock="Top" Margin="0,10"><TextBlock Text="Launcher" Width="70" VerticalAlignment="Center"/><ComboBox x:Name="cbLauncher" Width="220" HorizontalAlignment="Left"/></DockPanel>
      <DockPanel DockPanel.Dock="Bottom" Margin="0,14,0,0" LastChildFill="False">
        <Button x:Name="btnAdd1" Content="Tambah APK"/><Button x:Name="btnStart" DockPanel.Dock="Right" Content="Mulai debloat" Style="{StaticResource Primary}"/></DockPanel>
      <Border Style="{StaticResource Box}"><ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsControl x:Name="clbApps"/></ScrollViewer></Border>
    </DockPanel></TabItem>

    <TabItem Header="Restore"><StackPanel>
      <TextBlock Style="{StaticResource H}" Text="Pulihkan paket"/>
      <TextBlock Style="{StaticResource Sub}" Text="Mengaktifkan kembali paket yang dimatikan saat debloat, memakai record yang disimpan CleanYourTV di laptop ini. Proses berjalan di jendela konsol terpisah."/>
      <DockPanel><Button x:Name="btnViewR" DockPanel.Dock="Right" Content="Lihat isi" Margin="8,0,0,0"/><ComboBox x:Name="cbListR"/></DockPanel>
      <Button x:Name="btnRestore" Content="Restore" HorizontalAlignment="Right" Margin="0,16,0,0" Style="{StaticResource Primary}"/>
    </StackPanel></TabItem>

    <TabItem Header="Install APK"><DockPanel>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource H}" Text="Install APK"/>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" Text="Centang APK yang mau dipasang, atau seret file .apk ke jendela ini (akan disalin ke folder App)."/>
      <TextBlock x:Name="lblInHint" DockPanel.Dock="Bottom" Foreground="#6B7280" FontSize="11" Margin="0,8,0,0" TextTrimming="CharacterEllipsis"/>
      <DockPanel DockPanel.Dock="Bottom" Margin="0,14,0,0" LastChildFill="False">
        <Button x:Name="btnAdd2" Content="Tambah APK"/><Button x:Name="btnRefIn" Content="Muat ulang" Margin="8,0,0,0"/>
        <Button x:Name="btnInstall" DockPanel.Dock="Right" Content="Install terpilih" Style="{StaticResource Primary}"/></DockPanel>
      <Border Style="{StaticResource Box}"><ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsControl x:Name="clbIn"/></ScrollViewer></Border>
    </DockPanel></TabItem>

    <TabItem Header="Uninstall"><DockPanel>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource H}" Text="Uninstall aplikasi"/>
      <TextBlock DockPanel.Dock="Top" Style="{StaticResource Sub}" Text="Muat daftar dari TV, lalu centang aplikasi yang mau dihapus."/>
      <DockPanel DockPanel.Dock="Top" Margin="0,0,0,10"><Button x:Name="btnLoad" Content="Muat daftar"/><CheckBox x:Name="chkSys" Margin="14,0" Content="Tampilkan app sistem (hati-hati)"/></DockPanel>
      <Button x:Name="btnUn" DockPanel.Dock="Bottom" Content="Uninstall terpilih" HorizontalAlignment="Right" Margin="0,14,0,0" Background="#B91C1C" BorderBrush="#B91C1C" Foreground="White"/>
      <Border Style="{StaticResource Box}"><ScrollViewer VerticalScrollBarVisibility="Auto"><ItemsControl x:Name="clbPk"/></ScrollViewer></Border>
    </DockPanel></TabItem>
  </TabControl>
  <RichTextBox x:Name="rtb" Grid.Row="3" Margin="0,12,0,0" IsReadOnly="True" VerticalScrollBarVisibility="Auto" Background="Transparent" BorderThickness="0" FontFamily="Cascadia Mono, Consolas" FontSize="11"/>
</Grid>
</Window>
'@
$script:form = [System.Windows.Markup.XamlReader]::Parse($xaml)
foreach ($n in 'txtIp','btnConn','dot','lblState','lblInfo','progress','tabs','cbList','cbLauncher','clbApps','cbListR','clbIn','lblInHint','chkSys','clbPk','rtb') {
    Set-Variable -Scope Script -Name $n -Value $script:form.FindName($n)
}
foreach ($n in 'btnView','btnViewR','btnAdd1','btnAdd2','btnRefIn','btnStart','btnRestore','btnInstall','btnLoad','btnUn') {
    Set-Variable -Name $n -Value $script:form.FindName($n)
}
$script:rtb.Document.Blocks.Clear()

# ------------------------------------------------------------------ event
$script:btnConn.Add_Click({
    Run-Safe {
        if (-not (Read-Ip)) { return }
        if (Test-Connect) {
            $script:Info = Get-TvInfo
            Show-Info
            Write-Log ("TV terdeteksi: {0} {1} ({2}), Android {3}" -f $script:Info.Manufacturer, $script:Info.Model, $script:Info.Device, $script:Info.Android) 'ok'
            Fill-ListCombos
            Save-Config
        } else {
            $script:Info = $null
            Show-Info
            Write-Log 'Gagal terhubung. Aktifkan ADB debugging di TV dan setujui prompt di layar.' 'err'
            [void](Msg "Gagal terhubung ke $($script:Target).`r`nAktifkan ADB debugging di TV dan setujui prompt 'Allow USB debugging?'." 'Koneksi' 'OK' 'Warning')
        }
    }
})
$btnView.Add_Click({ try { View-List $script:cbList } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') } })
$btnViewR.Add_Click({ try { View-List $script:cbListR } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') } })
$btnAdd1.Add_Click({ try { Pick-Apks 'db' } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') } })
$btnAdd2.Add_Click({ try { Pick-Apks 'in' } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') } })
$btnRefIn.Add_Click({ try { Refresh-ApkLists } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') } })
$btnStart.Add_Click({ Run-Safe { Do-Debloat } })
$btnRestore.Add_Click({ Run-Safe { Do-Restore } })
$btnInstall.Add_Click({ Run-Safe { Do-Install } })
$btnLoad.Add_Click({ Run-Safe { Load-Packages } })
$script:chkSys.Add_Click({ if ($script:clbPk.Items.Count -gt 0) { Run-Safe { Load-Packages } } })
$btnUn.Add_Click({ Run-Safe { Do-Uninstall } })

$script:form.Add_PreviewDragOver({
    param($s, $e)
    if (-not $script:Busy -and $e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) {
        $e.Effects = [System.Windows.DragDropEffects]::Copy
        $e.Handled = $true
    }
})
$script:form.Add_PreviewDrop({
    param($s, $e)
    if ($script:Busy -or -not $e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { return }
    $e.Handled = $true
    try {
        Import-Apks @($e.Data.GetData([System.Windows.DataFormats]::FileDrop)) 'in'
        $script:tabs.SelectedIndex = 2
    } catch { [void](Msg $_.Exception.Message 'Error' 'OK' 'Error') }
})

$script:form.Add_Closing({
    param($s, $e)
    if ($script:Busy) {
        [void](Msg 'Proses masih berjalan. Tunggu sampai selesai sebelum menutup.' 'Sibuk' 'OK' 'Warning')
        $e.Cancel = $true
        return
    }
    Save-Config
})

$script:form.Add_ContentRendered({
    try {
        Load-Config
        $script:txtIp.Text = $script:SavedIp
        Ensure-ApkFolders
        Refresh-ApkLists
        Show-Info
        $a = Get-Command adb -ErrorAction SilentlyContinue
        if (-not $a) {
            Write-Log 'adb tidak ditemukan di PATH.' 'err'
            [void](Msg 'adb tidak ditemukan di PATH. Pasang platform-tools dan tambahkan ke PATH.' 'adb' 'OK' 'Error')
            return
        }
        $script:AdbExe = $a.Source
        Write-Log ('adb: ' + $script:AdbExe)
        if (Ensure-Repo) { Write-Log ('Repo CleanYourTV: ' + $script:Repo); Fill-ListCombos } else { Write-Log 'Repo cleanyourtv tidak ditemukan.' 'err' }
        if ($script:cbLauncher.Items.Count -eq 0) { Write-Log ("Catatan: folder Launcher kosong. Taruh APK launcher (mis. ArsyanTV.apk) di " + $script:LauncherDir) 'warn' }
        if ($script:DbPaths.Count -eq 0) { Write-Log ("Catatan: folder App kosong. Taruh APK aplikasi di " + $script:AppDir) 'warn' }
        Write-Log 'Masukkan IP TV lalu klik Hubungkan.'
    } catch { Write-Log ('Init error: ' + $_.Exception.Message) 'err' }
})

try {
    [void]$script:form.ShowDialog()
} catch {
    [void][System.Windows.MessageBox]::Show($_.Exception.Message, 'Error fatal', 'OK', 'Error')
}
