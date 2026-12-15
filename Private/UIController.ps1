function Set-ALPSpeed {
    param([int]$Index)
    $ui = $script:UI
    $ui.SpeedIndex = $Index
    $buttons = @($ui.BtnPause, $ui.BtnSpeed1, $ui.BtnSpeed2, $ui.BtnSpeed3)
    for ($i = 0; $i -lt 4; $i++) {
        $buttons[$i].BorderBrush = Get-ALPBrush $(if ($i -eq $Index) { '#FFD166' } else { '#2E4A66' })
        $buttons[$i].BorderThickness = $(if ($i -eq $Index) { 2 } else { 1 })
    }
    $ui.BtnPause.Content = if ($Index -eq 0) { 'Paused' } else { 'Pause' }
}

function Select-ALPCountry {
    param([string]$CountryId)
    $ui = $script:UI
    $ui.SelectedId = $CountryId
    Set-ALPMapSelection $CountryId
    if ($CountryId -and $ui.Game.Countries[$CountryId] -and $ui.Tabs.SelectedIndex -notin 4, 5) { $ui.Tabs.SelectedIndex = 5 }
    Update-ALPUI -Full
}

function Get-ALPHoverText {
    param([string]$CountryId)
    $game = $script:UI.Game
    if (-not $CountryId -or -not $game) { return 'Drag to rotate, wheel to zoom, click a country.' }
    $c = $game.Countries[$CountryId]
    if (-not $c) { return '' }
    $who = if ($c.Owner) { "member of $($game.Powers[$c.Owner].ShortName)" } elseif ($c.AlignedTo) { "aligned: $($game.Powers[$c.AlignedTo].ShortName)" } else { 'non-aligned' }
    $mine = if (-not $c.Owner) { ", your influence $([Math]::Round([double]$c.Influence[$game.PlayerId]))" } else { '' }
    "$($c.Name) - $who - stability $([Math]::Round($c.Stability)), unrest $([Math]::Round($c.Unrest))$mine"
}

function Update-ALPTopBar {
    $ui = $script:UI
    $g = $ui.Game
    $p = $g.Powers[$g.PlayerId]
    $ui.TxtDate.Text = (Get-ALPDate $g).ToString('d MMM yyyy')
    $ui.PlayerSwatch.Background = Get-ALPBrush $p.Color
    $ui.TxtPlayer.Text = $p.Name
    $ui.TxtStats.Text = "GDP $(Format-ALPMoney $p.Gdp) ($([Math]::Round($p.Growth, 1))%)   Approval $([Math]::Round($p.Approval))   Elite $([Math]::Round($p.Elite))   Stability $([Math]::Round($p.Stability))   IP $([Math]::Floor($p.InfluencePoints))   Rank #$($p.Rank)"
    $ui.TensionBar.Value = $g.Tension
    $ui.TensionBar.Foreground = Get-ALPBrush (Get-ALPHeatColor (100 - $g.Tension))
    $ui.TxtTension.Text = [Math]::Round($g.Tension).ToString()
    if ($ui.StatusUntil -and [DateTime]::UtcNow -gt $ui.StatusUntil) { $ui.TxtStatus.Text = ''; $ui.StatusUntil = $null }
}

function Test-ALPLogVisible {
    param([hashtable]$Entry)
    $ui = $script:UI
    if ($ui.ChkWorldNews.IsChecked) { return $true }
    if (-not $Entry.PowerId -or $Entry.PowerId -eq $ui.Game.PlayerId) { return $true }
    $Entry.Kind -in 'Critical', 'Major', 'Crisis'
}

function New-ALPLogItem {
    param([hashtable]$Entry)
    $color = $script:ALPKindColors[[string]$Entry.Kind]
    if (-not $color) { $color = '#D8E1EA' }
    New-UIText "$($Entry.Date)  $($Entry.Text)" -Size 12 -Color $color -Margin '0,1,0,1'
}

function Update-ALPLog {
    param([switch]$Rebuild)
    $ui = $script:UI
    $log = $ui.Game.Log
    $list = $ui.LstLog
    if ($Rebuild) {
        $list.Items.Clear()
        $ui.LastLogEntry = $null
    }
    $start = 0
    if ($ui.LastLogEntry) {
        $start = $log.Count
        for ($i = $log.Count - 1; $i -ge 0; $i--) {
            if ([object]::ReferenceEquals($log[$i], $ui.LastLogEntry)) { $start = $i + 1; break }
        }
        if ($start -eq $log.Count -and -not [object]::ReferenceEquals($log[$log.Count - 1], $ui.LastLogEntry)) { $start = 0 }
    }
    for ($i = $start; $i -lt $log.Count; $i++) {
        $entry = $log[$i]
        if (Test-ALPLogVisible $entry) { $list.Items.Insert(0, (New-ALPLogItem $entry)) }
    }
    if ($log.Count) { $ui.LastLogEntry = $log[$log.Count - 1] }
    while ($list.Items.Count -gt 250) { $list.Items.RemoveAt($list.Items.Count - 1) }
}

$script:ALPCrisisClick = {
    param($s, $e)
    $ui = $script:UI
    $t = $s.Tag
    $result = Resolve-ALPCrisis -Game $ui.Game -CrisisId $t.CrisisId -Option $t.Option
    Show-ALPStatus $result.Message $(if ($result.Outcome -eq 'failed') { '#F4A6A6' } else { '#8EC5FF' })
    Update-ALPUI -Full
}

function Update-ALPCrisisPanel {
    param([switch]$Force)
    $ui = $script:UI
    $g = $ui.Game
    $crises = @($g.ActiveCrises | Where-Object { $_.PowerId -eq $g.PlayerId })
    $key = ($crises | ForEach-Object { $_.Id }) -join ','
    if (-not $Force -and $key -eq $ui.CrisisKey) {
        foreach ($d in $ui.CrisisDeadlines) {
            $left = [int]$d.Crisis.Deadline - $g.Day
            $d.Text.Text = "Deadline: $left day$(if ($left -ne 1) { 's' })"
        }
        return $false
    }
    $isNew = $crises.Count -gt 0 -and $key -ne $ui.CrisisKey -and @($crises | Where-Object { $ui.SeenCrises -notcontains $_.Id }).Count -gt 0
    foreach ($c in $crises) { if ($ui.SeenCrises -notcontains $c.Id) { [void]$ui.SeenCrises.Add($c.Id) } }
    $ui.CrisisKey = $key
    $panel = $ui.CrisisPanel
    $panel.Children.Clear()
    $ui.CrisisDeadlines = [System.Collections.Generic.List[object]]::new()
    if (-not $crises.Count) {
        [void]$panel.Children.Add((New-UIText 'Crisis desk' -Size 14 -Bold -Color '#FFA94D'))
        [void]$panel.Children.Add((New-UIText 'No crises need your decision. Use the quiet to plan ahead.' -Color '#8A99A8'))
        return $false
    }
    foreach ($c in $crises) {
        $header = [System.Windows.Controls.DockPanel]::new()
        $dl = New-UIText '' -Bold -Color '#FF8A8A' -NoWrap -Margin '12,0,0,0'
        [System.Windows.Controls.DockPanel]::SetDock($dl, 'Right')
        [void]$header.Children.Add($dl)
        [void]$header.Children.Add((New-UIText $c.Title -Size 15 -Bold -Color '#FFA94D'))
        [void]$panel.Children.Add($header)
        $ui.CrisisDeadlines.Add(@{ Crisis = $c; Text = $dl })
        $left = [int]$c.Deadline - $g.Day
        $dl.Text = "Deadline: $left days"
        [void]$panel.Children.Add((New-UIText $c.Text -Color '#D8E1EA'))
        $advice = Select-ALPCrisisOption -Game $g -Crisis $c -NoNoise
        $wrap = New-UIWrap
        foreach ($o in (Get-ALPCrisisOptions -Game $g -Crisis $c)) {
            $label = $o.Label
            if ($o.IsRisky) { $label += if ($null -ne $o.Chance) { " ($([Math]::Round($o.Chance * 100))%)" } else { ' (risky)' } }
            if ($o.IsDefault) { $label += ' [default]' }
            $tip = $o.Description
            if ($o.Index -eq $advice) { $tip += "`n`nYour advisers recommend this option." }
            if ($o.IsDefault) { $tip += "`n`nHappens automatically if the deadline passes." }
            $btn = New-UIButton $label @{ CrisisId = $c.Id; Option = $o.Index } $script:ALPCrisisClick $tip $true $(if ($o.Index -eq $advice) { '#4FA36B' })
            [void]$wrap.Children.Add($btn)
        }
        [void]$panel.Children.Add($wrap)
        [void]$panel.Children.Add((New-UIText 'Hover an option for details. Green border = advisers'' pick.' -Size 11 -Color '#6F7F8F' -Margin '0,0,0,8'))
    }
    $isNew
}

function Update-ALPPanels {
    param([switch]$All)
    $ui = $script:UI
    $ui.Building = $true
    try {
        $selected = $ui.Tabs.SelectedIndex
        $i = 0
        foreach ($name in $script:ALPPanelBuilders.Keys) {
            if ($All -or $i -eq $selected) {
                $panel = $ui[$name]
                $panel.Children.Clear()
                & $script:ALPPanelBuilders[$name] $panel $ui.Game
            }
            $i++
        }
    }
    finally { $ui.Building = $false }
    $ui.LastPanelBuild = [DateTime]::UtcNow
}

function Update-ALPUI {
    param([switch]$Full)
    $ui = $script:UI
    if (-not $ui -or -not $ui.Game) { return }
    Update-ALPTopBar
    Update-ALPMapColors $ui.Game
    Update-ALPMapIcons $ui.Game -Force:([bool]$ui.MapIconsDirty)
    $ui.MapIconsDirty = $false
    Update-ALPLog
    $newCrisis = Update-ALPCrisisPanel -Force:$Full
    if ($newCrisis -and $ui.SpeedIndex -gt 1) { Set-ALPSpeed 1; Show-ALPStatus 'A new crisis demands your attention - speed reduced.' '#FFA94D' }
    $stale = -not $ui.LastPanelBuild -or ([DateTime]::UtcNow - $ui.LastPanelBuild).TotalSeconds -ge 1.5
    if ($Full -or ($stale -and -not $ui.Tabs.IsMouseOver)) { Update-ALPPanels }
    if ($ui.Game.Over -and -not $ui.GameOverShown) {
        $ui.GameOverShown = $true
        Set-ALPSpeed 0
        Show-ALPMessage 'The long peace is over' "$($ui.Game.EndReason). $(Get-ALPDate $ui.Game | ForEach-Object { $_.ToString('d MMMM yyyy') }). Your final rank: #$($ui.Game.Powers[$ui.Game.PlayerId].Rank)."
    }
}

function Show-ALPMessage {
    param([string]$Title, [string]$Body, [switch]$Info)
    $ui = $script:UI
    $ui.TxtMessageTitle.Text = $Title
    $ui.TxtMessageTitle.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($(if ($Info) { '#FFD166' } else { '#FF8A8A' }))
    $ui.BtnMessageNew.Visibility = if ($Info) { 'Collapsed' } else { 'Visible' }
    $ui.TxtMessageBody.Text = $Body
    $ui.MessageOverlay.Visibility = 'Visible'
}

function Invoke-ALPTick {
    $ui = $script:UI
    try {
        if ($ui.Game -and -not $ui.Game.Over -and $ui.SpeedIndex -gt 0 -and $ui.StartOverlay.Visibility -ne 'Visible') {
            $ui.DayAccumulator += $script:ALPSpeeds[$ui.SpeedIndex] * $ui.Timer.Interval.TotalSeconds
            $days = [Math]::Floor($ui.DayAccumulator)
            $ui.DayAccumulator -= $days
            $autosave = $false
            for ($i = 0; $i -lt $days -and -not $ui.Game.Over; $i++) {
                Invoke-ALPDay $ui.Game
                if ((Get-ALPDate $ui.Game).Day -eq 1) { $autosave = $true }
                if ($ui.Game.YearReport) { break }
                if (@($ui.Game.ActiveCrises | Where-Object { $_.PowerId -eq $ui.Game.PlayerId -and $ui.SeenCrises -notcontains $_.Id }).Count) { break }
            }
            if ($days -gt 0) { Update-ALPUI }
            if ($autosave) { Invoke-ALPAutosave }
            if ($ui.Game.YearReport) {
                $report = $ui.Game.YearReport
                $ui.Game.YearReport = $null
                Set-ALPSpeed 0
                Show-ALPMessage $report.Title $report.Text -Info
            }
        }
        elseif ($ui.Game) { Update-ALPTopBar }
    }
    catch {
        $ui.Errors.Add($_)
        Set-ALPSpeed 0
        Show-ALPStatus "Error: $($_.Exception.Message)" '#FF6B6B'
    }
}

function Start-ALPGameSession {
    param([hashtable]$Game)
    $ui = $script:UI
    $ui.Game = $Game
    $ui.SelectedId = $null
    $ui.PendingBudget = @{}
    $ui.CrisisKey = $null
    $ui.SeenCrises = [System.Collections.Generic.List[object]]::new()
    $ui.GameOverShown = $false
    $ui.DayAccumulator = 0.0
    $ui.StartOverlay.Visibility = 'Collapsed'
    $ui.MessageOverlay.Visibility = 'Collapsed'
    Set-ALPMapMarkers $Game
    Set-ALPMapSelection $null
    $cap = $Game.Powers[$Game.PlayerId].Capital
    Set-ALPMapCenter ([double]$cap.lat) ([double]$cap.lon)
    Update-ALPLog -Rebuild
    Update-ALPUI -Full
    Set-ALPSpeed 0
    Show-ALPStatus 'Paused. Review your nation, then press 1x (or Space) to begin.' '#FFD166'
}
