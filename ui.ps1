#Requires -Version 5.1
<#
  ui.ps1 - the animated console panel for the session window.

  Pure ASCII on purpose: no box-drawing characters, no emoji, so it renders the
  same in conhost, Windows Terminal, a Spanish codepage or a remote session.
  Redraws in place with SetCursorPosition (no Clear-Host flicker) and falls back
  to a plain text panel when the window is too narrow.

  Test without touching the VPN:
      powershell -File ui.ps1 -Demo 6 -Dump .\frames.txt
#>
param(
    [int]$DemoSeconds = 0,
    [string]$Dump = '',
    [int]$TickMs = 200
)

$script:ArtLeftWidth = 58
$script:ArtPad = '  '

# ---------------------------------------------------------------- art

function Get-JgFace {
    # Nabiki Tendo by Dov Sherman (alt.ascii-art, 1990s). The block is kept
    # verbatim so the signature travels with the art; the blink is a swap on the
    # one line that holds the eyes, so nothing else moves.
    param([ValidateSet('open', 'blink')][string]$Mood = 'open')
    $base = @'
                             _..oooo._
                         _od88888888888bo.
                        d=====88888888=8888b.
                      .d==============8888888b.
                     d888888==8===8888888######b
                    d8888888888888888888########b
                   d88888#####888888##8##########
                   88888#########################b
                   Y88############################
                    Y8#####"Y###`###"'__Y#########
                     Y####b\ /"" `" ,/ .\"#######P
                      "####b. /d     b.|  #######
                         "Y#b "P    ."#" d######P
                          d##'`'(    ~~  #######
                         d##'    _,     d######P
                        m###b.         d######P
                        p#####m_     _.######P
                        '####PY#~---~  ####"P
                         "Y"     |     |
                               _-|     |,_
                             ,'|(' _.-'   `-
                            /  .--~        /
                           | ,'   `.     ,'
                            \       \  ,'
                            '---...__,`
                                       "Nabiki"
                                          --Dov Sherman
'@
    $lines = @($base -split "`r?`n")
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') {
        $lines = @($lines[0..($lines.Count - 2)])
    }
    if ($Mood -eq 'blink') {
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Contains('/d')) {
                $lines[$i] = $lines[$i].Replace('/d', '/-').Replace('b.|', '-|')
            }
        }
    }
    return $lines
}

# sparkle spots, relative to the art block (row, column)
$script:Sparks = @()

# ---------------------------------------------------------------- helpers

function Format-JgUptime {
    param([datetime]$Start)
    $d = (Get-Date) - $Start
    if ($d.TotalHours -ge 1) { return ('{0:00}:{1:00}:{2:00}' -f [int]$d.TotalHours, $d.Minutes, $d.Seconds) }
    return ('{0:00}:{1:00}' -f $d.Minutes, $d.Seconds)
}

function Get-JgPanel {
    <# Returns the text block drawn to the right of the girl. #>
    param([hashtable]$Info, [int]$Tick, [bool]$Connected)

    $spin = @('|', '/', '-', '\')[[int]($Tick / 3) % 4]
    $state = 'CONNECTED'
    if (-not $Connected) { $state = 'DOWN - RECONNECTING' }

    $lines = @(
        @{ Text = '  Japan Gate';                                              Color = 'Cyan' }
        @{ Text = '  free exit node, no install, no admin';                    Color = 'DarkGray' }
        @{ Text = '';                                                          Color = 'Gray' }
        @{ Text = ('  state    {0}  {1}' -f $spin, $state);                    Color = $(if ($Connected) { 'Green' } else { 'Yellow' }) }
        @{ Text = ('  country  {0}' -f $Info.Country);                         Color = 'Gray' }
        @{ Text = ('  server   {0}' -f $Info.Server);                          Color = 'Gray' }
        @{ Text = ('  exit ip  {0}' -f $Info.IP);                              Color = 'Gray' }
        @{ Text = ('  uptime   {0}' -f (Format-JgUptime -Start $Info.Start));   Color = 'Gray' }
        @{ Text = '';                                                          Color = 'Gray' }
        @{ Text = '  Close this window to disconnect.';                        Color = 'Yellow' }
        @{ Text = '  If the node drops, the watchdog reconnects.';             Color = 'DarkGray' }
    )
    return $lines
}

function Write-JgAt {
    param([int]$Row, [string]$Text, [string]$Color = 'Gray')
    [Console]::SetCursorPosition(0, $Row)
    Write-Host $Text -NoNewline -ForegroundColor $Color
}

# ---------------------------------------------------------------- renderer

function Show-JgFrame {
    param([hashtable]$Info, [int]$Tick, [bool]$Connected, [bool]$Compact)

    $w = [Console]::WindowWidth
    $h = [Console]::WindowHeight

    # blinks for ~0.4 s every 9 s
    $mood = 'open'
    if (($Tick % 45) -lt 2) { $mood = 'blink' }

    $art = Get-JgFace -Mood $mood
    $panel = Get-JgPanel -Info $Info -Tick $Tick -Connected $Connected

    if ($Compact) {
        $row = 1
        foreach ($p in $panel) {
            Write-JgAt -Row $row -Text (' ' * [Math]::Max(0, $w - 1)) -Color 'Black'
            Write-JgAt -Row $row -Text $p.Text -Color $p.Color
            $row++
        }
        return
    }

    # sparkle overlay on the art block (only if spots are configured)
    if ($script:Sparks.Count -gt 0) {
    $spark = $script:Sparks[[int]($Tick / 5) % $script:Sparks.Count]
    if ($spark.Row -lt $art.Count) {
        $line = $art[$spark.Row]
        if ($line.Length -gt $spark.Col -and $line[$spark.Col] -eq ' ') {
            $art[$spark.Row] = $line.Remove($spark.Col, 1).Insert($spark.Col, $spark.Char)
        }
    }
    }

    $top = 1
    $pad = ' ' * $script:ArtLeftWidth
    for ($i = 0; $i -lt [Math]::Max($art.Count, $panel.Count); $i++) {
        $left = ''
        if ($i -lt $art.Count) { $left = $script:ArtPad + $art[$i] }
        $left = $left.PadRight($script:ArtLeftWidth)
        $color = 'Magenta'
        if ($i -ge $art.Count) { $left = $pad; $color = 'Black' }

        $right = ''
        $rcolor = 'Gray'
        if ($i -lt $panel.Count) { $right = $panel[$i].Text; $rcolor = $panel[$i].Color }

        $avail = [Math]::Max(0, $w - $script:ArtLeftWidth - 1)
        if ($right.Length -gt $avail) { $right = $right.Substring(0, $avail) }
        [Console]::SetCursorPosition(0, $top + $i)
        Write-Host $left -NoNewline -ForegroundColor $color
        Write-Host ($right.PadRight($avail)) -NoNewline -ForegroundColor $rcolor
    }

    # footer
    $footerRow = $top + [Math]::Max($art.Count, $panel.Count) + 1
    if ($footerRow -lt $h) {
        $msg = '  Japan Gate  ·  public VPN Gate relays  ·  no kill switch'
        $room = [Math]::Max(0, $w - 1)
        if ($msg.Length -gt $room) { $msg = $msg.Substring(0, $room) }
        Write-JgAt -Row $footerRow -Text (' ' * $room) -Color 'Black'
        Write-JgAt -Row $footerRow -Text $msg -Color 'Gray'
    }
}

# ---------------------------------------------------------------- loop

function Start-JgUi {
    param([hashtable]$Info, [int]$Ticks = 0, [string]$DumpPath = '', [switch]$Simulate)

    $compact = $false
    $lastW = 0
    $lastH = 0
    $tick = 0
    $dumped = @()

    try {
        # best effort: a console too small cannot show the panel
        if ($Ticks -eq 0 -and [Console]::WindowWidth -lt 118) {
            [Console]::BufferWidth  = [Math]::Max([Console]::BufferWidth, 118)
            [Console]::WindowWidth  = 118
            [Console]::WindowHeight = 34
        }
    } catch { }

    [Console]::CursorVisible = $false
    try {
        while ($true) {
            $w = [Console]::WindowWidth
            $h = [Console]::WindowHeight
            if ($w -ne $lastW -or $h -ne $lastH) {
                [Console]::Clear()
                $lastW = $w; $lastH = $h
            }
            $compact = ($w -lt ($script:ArtLeftWidth + 40)) -or ($h -lt 26)

            if ($Simulate) {
                $connected = $true
            } elseif (($tick % 5) -eq 0) {
                $st = Get-VpnConnection -Name $Info.Profile -ErrorAction SilentlyContinue
                $connected = $false
                if ($st -and $st.ConnectionStatus -eq 'Connected') { $connected = $true }
            }

            Show-JgFrame -Info $Info -Tick $tick -Connected $connected -Compact $compact

            if ($DumpPath -and ($tick % 15) -eq 0 -and $dumped.Count -lt 6) {
                $art = Get-JgFace -Mood 'open'
                $dumped += (($art -join "`n") + "`n---`n")
            }

            $tick++
            if ($Ticks -gt 0 -and $tick -ge $Ticks) { break }
            Start-Sleep -Milliseconds $TickMs
        }
    } finally {
        [Console]::CursorVisible = $true
        if ($DumpPath -and $dumped.Count -gt 0) {
            Set-Content -LiteralPath $DumpPath -Value ($dumped -join "`n") -Encoding UTF8
        }
    }
}

# ---------------------------------------------------------------- standalone demo

if ($DemoSeconds -gt 0) {
    $info = @{
        Profile = 'VPN Gate JP'
        Country = 'JP'
        Server  = 'public-vpn-201.opengw.net'
        IP      = '219.100.37.246'
        Start   = (Get-Date).AddMinutes(-3)
    }
    Start-JgUi -Info $info -Ticks ($DemoSeconds * 5) -DumpPath $Dump -Simulate
    Write-Host ''
    Write-Host 'demo finished' -ForegroundColor DarkGray
}
