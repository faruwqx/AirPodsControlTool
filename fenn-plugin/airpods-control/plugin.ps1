# AirPods Control — Fenn plugin (protocol v1: one JSON object per line on stdin/stdout).
# Battery comes from BLE advertisements (`airpodsctl battery`, no Bluetooth interruption);
# modes go through the WSL bridge (`airpodsctl bridge-mode`, ~10 s Bluetooth pause).
$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

# Turkish UI when the Windows display language, regional format or home location is Turkish
$geo = 0; try { $geo = (Get-WinHomeLocation).GeoId } catch { }
$tr = ((Get-UICulture).TwoLetterISOLanguageName -eq 'tr') -or ((Get-Culture).TwoLetterISOLanguageName -eq 'tr') -or ($geo -eq 235)
function T([string]$en, [string]$trText) { if ($tr) { $trText } else { $en } }

# ---- find airpodsctl.exe -------------------------------------------------------------------------------
function Find-Ctl {
    $cands = @()
    if ($env:AIRPODSCTL) { $cands += $env:AIRPODSCTL }
    $pathFile = Join-Path $PSScriptRoot 'airpodsctl.path'
    if (Test-Path $pathFile) { $cands += (Get-Content $pathFile -TotalCount 1).Trim() }
    $cands += (Join-Path $PSScriptRoot 'airpodsctl.exe')
    $cands += (Join-Path $env:USERPROFILE 'AirPodsControl\airpodsctl.exe')
    $cands += (Join-Path $env:LOCALAPPDATA 'Programs\AirPodsControl\airpodsctl.exe')
    foreach ($c in $cands) { if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path } }
    $g = Get-Command airpodsctl.exe -ErrorAction SilentlyContinue
    if ($g) { return $g.Source }
    return $null
}
$ctl = Find-Ctl

# ---- state -----------------------------------------------------------------------------------------------
$state = @{
    L = $null; R = $null; C = $null; LC = $false; RC = $false; CC = $false
    BatteryAt = $null
    Mode = $null          # last mode we sent
    Busy = $null          # mode being switched
    Status = ''
}
$job = $null              # running System.Diagnostics.Process
$jobKind = $null          # 'battery' | 'mode'
$nextBattery = [DateTime]::MinValue
$pageOpen = $false

function Send($obj) {
    [Console]::Out.WriteLine(($obj | ConvertTo-Json -Depth 30 -Compress))
    [Console]::Out.Flush()
}
function Log([string]$msg, [string]$level = 'info') { Send @{ type = 'log'; level = $level; message = $msg } }

function Start-Ctl([string[]]$argList, [string]$kind) {
    $psi = [Diagnostics.ProcessStartInfo]::new($ctl)
    $psi.Arguments = ($argList | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $script:job = $p
    $script:jobKind = $kind
    # read asynchronously so a full pipe never blocks the child
    $script:jobOut = $p.StandardOutput.ReadToEndAsync()
    $script:jobErr = $p.StandardError.ReadToEndAsync()
}

# ---- views -----------------------------------------------------------------------------------------------
$modes = @(
    @{ id = 'anc'; icon = 'ear-slash'; label = (T 'ANC' 'ANC') },
    @{ id = 'transparency'; icon = 'ear'; label = (T 'Transparency' 'Şeffaf') },
    @{ id = 'adaptive'; icon = 'sparkle'; label = (T 'Adaptive' 'Uyarlanabilir') },
    @{ id = 'off'; icon = 'power'; label = (T 'Off' 'Kapalı') }
)

function Pct($v) { if ($null -eq $v) { $null } else { [double]$v / 100.0 } }
function PctLabel($v, $c) { if ($null -eq $v) { '—' } else { "$v%" + $(if ($c) { '⚡' } else { '' }) } }
function BatColor($v) { if ($null -eq $v) { 'faint' } elseif ($v -le 20) { 'red' } elseif ($v -le 40) { 'orange' } else { 'green' } }

function Ring($label, $v, $c, $size) {
    $r = @{ type = 'ring'; value = $(if ($null -eq $v) { 0 } else { Pct $v }); label = (PctLabel $v $c); size = $size; color = (BatColor $v); tooltip = $label }
    return $r
}

function ModeButton($m, [bool]$withLabel) {
    $b = @{ type = 'button'; id = "mode:$($m.id)"; icon = $m.icon; tooltip = $m.label }
    if ($withLabel) { $b.label = $m.label; $b.width = 0 }
    if ($state.Mode -eq $m.id -or $state.Busy -eq $m.id) { $b.primary = $true }
    return $b
}

function StatusText {
    if (-not $ctl) { return (T 'airpodsctl.exe not found - see README' 'airpodsctl.exe bulunamadı - README''ye bakın') }
    if ($state.Busy) { return (T "Switching… (~10 s)" "Değiştiriliyor… (~10 sn)") }
    if ($state.Status) { return $state.Status }
    if ($state.BatteryAt) { return (T "Battery " "Pil ") + $state.BatteryAt.ToString('HH:mm') }
    return (T 'Open the case near the PC' 'Kutuyu bilgisayarın yanında açın')
}

# Tile = Fenn "large" (2x2, same size as the Timer tile), three columns:
#   left bud | right bud | case      (pictures)
#   %60      | %60       | %15       (battery)
#   Canc     | Trans     | Adapt     (one mode button per column)
$tileModes = @(
    @{ id = 'anc'; icon = 'ear-slash'; label = 'ANC'; tip = 'Noise Cancellation' },
    @{ id = 'transparency'; icon = 'ear'; label = 'Trans'; tip = 'Transparency' },
    @{ id = 'adaptive'; icon = 'sparkle'; label = 'Adapt'; tip = 'Adaptive' }
)
$img = Join-Path $PSScriptRoot 'img'

function PctShort($v, $c) {
    if ($null -eq $v) { return '—' }
    $t = if ($tr) { "%$v" } else { "$v%" }       # Turkish writes the percent sign first
    if ($c) { $t += '⚡' }
    return $t
}

function Cell($children) { return @{ type = 'column'; gap = 2; align = 'center'; children = $children } }

function Render {
    $pics = @(
        (Cell @(@{ type = 'image'; path = (Join-Path $img 'left.png'); height = 24; tooltip = (T 'Left' 'Sol') })),
        (Cell @(@{ type = 'image'; path = (Join-Path $img 'right.png'); height = 24; tooltip = (T 'Right' 'Sağ') })),
        (Cell @(@{ type = 'image'; path = (Join-Path $img 'case.png'); height = 18; tooltip = (T 'Case' 'Kutu') }))
    )
    $pcts = @(
        @(@($state.L, $state.LC), @($state.R, $state.RC), @($state.C, $state.CC)) | ForEach-Object {
            Cell @(@{ type = 'text'; text = (PctShort $_[0] $_[1]); size = 'small'; bold = $true
                      color = $(if ($null -eq $_[0]) { 'faint' } else { BatColor $_[0] }) })
        }
    )
    # round icon buttons (no label) like Fenn's own tiles, with a small caption underneath
    $btns = @($tileModes | ForEach-Object {
        $on = ($state.Mode -eq $_.id -or $state.Busy -eq $_.id)
        $b = @{ type = 'button'; id = "mode:$($_.id)"; icon = $_.icon; tooltip = $_.tip }
        if ($on) { $b.primary = $true }
        Cell @($b, @{ type = 'text'; text = $_.label; size = 'small'; color = $(if ($on) { 'accent' } else { 'dim' }) })
    })
    $tile = @{ type = 'column'; justify = 'center'; gap = 0; children = @(
        @{ type = 'grid'; columns = 3; gap = 3; children = @($pics + $pcts + $btns) }
    ) }
    Send @{ type = 'tile'; view = $tile }

    $page = @{
        type = 'column'; gap = 10
        children = @(
            @{ type = 'row'; gap = 16; align = 'center'; children = @(
                @{ type = 'icon'; icon = 'headphones'; size = 28; color = 'accent' },
                (Ring (T 'Left' 'Sol') $state.L $state.LC 44),
                (Ring (T 'Right' 'Sağ') $state.R $state.RC 44),
                (Ring (T 'Case' 'Kutu') $state.C $state.CC 44),
                @{ type = 'spacer' },
                @{ type = 'text'; text = (StatusText); size = 'small'; color = 'dim'; wrap = $true }
            ) },
            @{ type = 'row'; gap = 8; children = @($modes | ForEach-Object { ModeButton $_ $true }) }
        )
    }
    Send @{ type = 'page'; view = $page; actions = @(@{ id = 'refresh'; icon = 'arrows-clockwise'; tooltip = (T 'Refresh battery' 'Pili yenile') }) }

    if ($state.Busy) { Send @{ type = 'badge'; badge = @{ kind = 'pulse' } } }
    else {
        $min = @($state.L, $state.R) | Where-Object { $null -ne $_ } | Measure-Object -Minimum
        if ($min.Count -gt 0) { Send @{ type = 'badge'; badge = @{ kind = 'ring'; progress = ([double]$min.Minimum / 100.0); label = "$($min.Minimum)" } } }
        else { Send @{ type = 'badge'; badge = $null } }
    }
}

# ---- results -----------------------------------------------------------------------------------------------
function Parse-Battery([string]$out) {
    $hits = [regex]::Matches($out, 'L (\S+)\s+R (\S+)\s+Case (\S+)')
    if ($hits.Count -eq 0) { return $false }
    $m = $hits[$hits.Count - 1]
    function V($s) { if ($s -match '^(\d+)%') { [int]$Matches[1] } else { $null } }
    $state.L = V $m.Groups[1].Value; $state.LC = $m.Groups[1].Value.Contains('⚡')
    $state.R = V $m.Groups[2].Value; $state.RC = $m.Groups[2].Value.Contains('⚡')
    $c = V $m.Groups[3].Value
    if ($null -ne $c) { $state.C = $c; $state.CC = $m.Groups[3].Value.Contains('⚡') }   # case reports only while open
    $state.BatteryAt = Get-Date
    return $true
}

function Finish-Job {
    $out = $script:jobOut.Result; $err = $script:jobErr.Result
    $code = $script:job.ExitCode
    if ($script:jobKind -eq 'battery') {
        [void](Parse-Battery $out)
    } else {
        $res = ([regex]::Match($out, 'Result: (.+)')).Groups[1].Value
        if ($code -eq 0) {
            $state.Mode = $state.Busy
            $state.Status = (T 'Sent ' 'Gönderildi ') + (Get-Date).ToString('HH:mm')
        } else {
            $msg = if ($res) { $res } elseif ($out) { ($out -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 1) } else { $err }
            $state.Status = (T 'Failed: ' 'Başarısız: ') + $msg
            Log "bridge-mode exit $code`n$out`n$err" 'warn'
        }
        $state.Busy = $null
        $script:nextBattery = (Get-Date).AddSeconds(5)
    }
    $script:job.Dispose(); $script:job = $null; $script:jobKind = $null
    Render
}

function Request-Mode([string]$id) {
    if (-not $ctl) { Render; return }
    if ($script:job -and $script:jobKind -eq 'mode') { return }        # one switch at a time
    if ($script:job) { try { $script:job.Kill() } catch {} ; $script:job.Dispose(); $script:job = $null }   # cancel a battery scan
    $state.Busy = $id; $state.Status = ''
    Render
    Start-Ctl @('bridge-mode', $id) 'mode'
}

# ---- main loop -----------------------------------------------------------------------------------------------
if (-not $ctl) { Log 'airpodsctl.exe not found (set AIRPODSCTL or create airpodsctl.path next to plugin.ps1)' 'error' }
Render
# [Console]::In.ReadLineAsync() is synchronous in Windows PowerShell 5.1 (SyncTextReader) and would block the loop;
# a StreamReader over the raw stdin stream reads on a pool thread instead.
$stdin = [IO.StreamReader]::new([Console]::OpenStandardInput(), [Text.UTF8Encoding]::new($false))
$read = $stdin.ReadLineAsync()
while ($true) {
    if ($read.Wait(250)) {
        $line = $read.Result
        if ($null -eq $line) { break }                                   # Fenn closed stdin
        $read = $stdin.ReadLineAsync()
        if (-not $line.Trim()) { continue }
        try { $msg = $line | ConvertFrom-Json } catch { continue }
        switch ($msg.type) {
            'hello' { Render }
            'shutdown' { if ($job) { try { if ($jobKind -eq 'battery') { $job.Kill() } } catch {} }; exit 0 }
            'event' {
                if ($msg.id -like 'mode:*') { Request-Mode ($msg.id.Substring(5)) }
                elseif ($msg.id -eq 'refresh') { $nextBattery = [DateTime]::MinValue }
            }
            'page_open' { $pageOpen = $true; if (-not $state.BatteryAt -or ((Get-Date) - $state.BatteryAt).TotalSeconds -gt 30) { $nextBattery = [DateTime]::MinValue } }
            'page_close' { $pageOpen = $false }
            'hotkey' { Send @{ type = 'show' } }
        }
    }
    if ($job -and $job.HasExited) { Finish-Job }
    if ($ctl -and -not $job -and (Get-Date) -ge $nextBattery) {
        Start-Ctl @('battery', '6') 'battery'
        $nextBattery = (Get-Date).AddSeconds($(if ($pageOpen) { 20 } else { 60 }))
    }
}
