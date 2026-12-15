$script:ALPDevClick = {
    param($s, $e)
    $t = $s.Tag
    $ui = $script:UI
    $g = $ui.Game
    $id = $g.PlayerId
    $result = switch ($t.Kind) {
        'Build' { Start-ALPProject -Game $g -PowerId $id -ProjectId $t.Id }
        'CancelProject' { Stop-ALPProject -Game $g -PowerId $id -ProjectId $t.Id }
        'Order' { Add-ALPUnitOrder -Game $g -PowerId $id -UnitId $t.Id }
        'Disband' { Remove-ALPUnit -Game $g -PowerId $id -UnitId $t.Id }
        'Conscription' { Set-ALPConscription -Game $g -PowerId $id -Level $t.Id }
        'Deploy' { Set-ALPFleetDeployment -Game $g -PowerId $id -ZoneId $t.Id -Mode Deploy }
        'Recall' { Set-ALPFleetDeployment -Game $g -PowerId $id -ZoneId $t.Id -Mode Recall }
    }
    if ($result) { Show-ALPStatus $result.Message $(if ($result.Success) { '#8EC5FF' } else { '#F4A6A6' }) }
    if ($ui.ContainsKey('MapIconsDirty')) { $ui.MapIconsDirty = $true }
    Update-ALPUI -Full
}

function Add-UIInfrastructure {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $dev = Get-ALPDevelopmentData
    [void]$Panel.Children.Add((New-UIHeader 'National infrastructure'))
    [void]$Panel.Children.Add((New-UIText 'Great projects are paid from the treasury day by day while they are built, and give permanent bonuses once finished. Up to three at a time.' -Color '#A9B6C3' -Size 11.5))
    foreach ($proj in $p.Projects) {
        $def = $dev.InfraById[$proj.Id]
        $done = [int]$proj.Days - [int]$proj.Remaining
        $where = if ($proj.Country -and $Game.Countries[$proj.Country]) { " - $($Game.Countries[$proj.Country].Name)" } else { '' }
        $card = New-UICard '#5FB3F9'
        $sp = $card.Child
        [void]$sp.Children.Add((New-UIBar "$($def.name)$where" $done -Max ([double]$proj.Days) -Color '#5FB3F9' -Text "$($proj.Remaining) d" -Tip "Costs $(Format-ALPMoney ([double]$proj.DailyCost * 365)) a year until finished. Completion: $(Format-ALPEffects $def.effects)"))
        $btn = New-UIButton 'Cancel' @{ Kind = 'CancelProject'; Id = $proj.Id } $script:ALPDevClick 'Stop construction. Money already spent is lost and the public is disappointed (approval -1).'
        $btn.HorizontalAlignment = 'Left'
        [void]$sp.Children.Add($btn)
        [void]$Panel.Children.Add($card)
    }
    $built = @($p.CompletedProjects | ForEach-Object { $_.Id })
    $building = @($p.Projects | ForEach-Object { $_.Id })
    $wrap = New-UIWrap
    foreach ($def in $dev.infrastructure) {
        if ($built -contains $def.id -or $building -contains $def.id) { continue }
        $reason = Test-ALPProject $Game $p $def.id
        $cost = Get-ALPProjectCost $p $def
        $tip = "$($def.description)`n`nCost: $(Format-ALPMoney $cost) over $($def.days) days ($([Math]::Round([double]$def.costPct, 1))% of GDP, about $(Format-ALPMoney ($cost / [double]$def.days * 365)) a year) plus $($def.influencePoints) IP.`nWhen complete: $(Format-ALPEffects $def.effects)"
        if ($reason) { $tip += "`n`nUnavailable: $reason" }
        [void]$wrap.Children.Add((New-UIButton "$($def.name) ($($def.influencePoints) IP)" @{ Kind = 'Build'; Id = $def.id } $script:ALPDevClick $tip (-not $reason)))
    }
    [void]$Panel.Children.Add($wrap)
    if ($built.Count) {
        $names = foreach ($b in $p.CompletedProjects) {
            $n = $dev.InfraById[$b.Id].name
            if ($b.Country -and $Game.Countries[$b.Country]) { "$n ($($Game.Countries[$b.Country].Name))" } else { $n }
        }
        [void]$Panel.Children.Add((New-UIText "Completed: $($names -join ', ')" -Color '#9BE0B0' -Size 11.5))
    }
}

function Add-UIForces {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $dev = Get-ALPDevelopmentData
    $eqFactor = Get-ALPEquipmentFactor $p
    $mpFactor = Get-ALPManpowerFactor $p
    [void]$Panel.Children.Add((New-UIHeader 'Order of battle'))
    [void]$Panel.Children.Add((New-UIBar 'Equipment level' $p.Equipment -Text "$([Math]::Round($p.Equipment)) (x$([Math]::Round($eqFactor, 2)))" -Tip "Quality of weapons and stocks. Drifts towards $([Math]::Round((Get-ALPEquipmentTarget $Game $p))), set by technology and the military budget share. Multiplies base forces by x$([Math]::Round($eqFactor, 2))."))
    [void]$Panel.Children.Add((New-UIRow 'Base forces' "$([Math]::Round($p.Strength)) x equipment $([Math]::Round($eqFactor, 2)) x manpower $([Math]::Round($mpFactor, 2))" -Tip 'Base forces grow slowly with the military budget and technology.'))
    [void]$Panel.Children.Add((New-UIRow 'Formations' "$([Math]::Round([double]$p.UnitStrength, 1)) strength from $((Get-ALPUnitTotal $p) - $p.UnitQueue.Count) units (limit $($script:ALPUnitCap))"))
    $upkeep = Get-ALPUpkeep $p
    if ($upkeep -gt 0) { [void]$Panel.Children.Add((New-UIRow 'Extra upkeep' "$(Format-ALPMoney $upkeep) / year" -Tip 'Formations raised beyond your starting forces cost upkeep from the treasury.')) }

    foreach ($u in $dev.units) {
        $g = [System.Windows.Controls.Grid]::new()
        $g.Margin = '0,1,0,1'
        foreach ($w in '170', '50', '*') { $cd = [System.Windows.Controls.ColumnDefinition]::new(); $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
        $l = New-UIText $u.name -Color '#8A99A8' -NoWrap -Margin '0'
        $l.VerticalAlignment = 'Center'
        $n = New-UIText "$([int]$p.Units[$u.id])" -Bold -NoWrap -Margin '0'
        $n.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($n, 1)
        $wrap = New-UIWrap
        $wrap.Margin = '0'
        $reason = Test-ALPUnitOrder $Game $p $u.id
        $cost = $p.Gdp * [double]$u.costPct / 100
        $tip = "$($u.description)`n`nCost $(Format-ALPMoney $cost) over $($u.days) days. Adds $($u.strength) strength. Upkeep beyond starting forces: $(Format-ALPMoney ($p.Gdp * [double]$u.upkeepPct / 100)) / year."
        if ($u.tension) { $tip += " Raises world tension by $($u.tension) when commissioned." }
        if ($reason) { $tip += "`n`nUnavailable: $reason" }
        [void]$wrap.Children.Add((New-UIButton 'Build' @{ Kind = 'Order'; Id = $u.id } $script:ALPDevClick $tip (-not $reason)))
        [void]$wrap.Children.Add((New-UIButton 'Disband' @{ Kind = 'Disband'; Id = $u.id } $script:ALPDevClick "Disband one $($u.name.ToLower()) to save upkeep. The generals will not like it (elite -1)." ([int]$p.Units[$u.id] -gt 0)))
        [System.Windows.Controls.Grid]::SetColumn($wrap, 2)
        [void]$g.Children.Add($l); [void]$g.Children.Add($n); [void]$g.Children.Add($wrap)
        $g.ToolTip = $u.description
        [void]$Panel.Children.Add($g)
    }
    foreach ($q in $p.UnitQueue) {
        $def = $dev.UnitById[$q.Id]
        [void]$Panel.Children.Add((New-UIBar "Building: $($def.name)" ([int]$q.Days - [int]$q.Remaining) -Max ([double]$q.Days) -Color '#C9B37A' -Text "$($q.Remaining) d"))
    }

    [void]$Panel.Children.Add((New-UIHeader "Manpower: $($dev.ConscriptionById[$p.Conscription].name)"))
    [void]$Panel.Children.Add((New-UIText 'Changing the conscription law costs 5 IP and cannot be repeated for 90 days.' -Color '#A9B6C3' -Size 11.5))
    $wrap = New-UIWrap
    foreach ($c in $dev.conscription) {
        $current = $p.Conscription -eq $c.id
        $tip = "$($c.description)`n`nBase forces x$($c.strength)."
        $fx = Format-ALPEffects $c.effects
        if ($fx) { $tip += " $fx." }
        [void]$wrap.Children.Add((New-UIButton $c.name @{ Kind = 'Conscription'; Id = $c.id } $script:ALPDevClick $tip (-not $current) $(if ($current) { '#5FB3F9' })))
    }
    [void]$Panel.Children.Add($wrap)

    $fleets = Get-ALPFleetCount $p
    $deployed = Get-ALPDeployedFleets $p
    $port = $dev.homePorts[$p.Id]
    [void]$Panel.Children.Add((New-UIHeader "Naval deployments ($deployed of $fleets fleets at sea)"))
    [void]$Panel.Children.Add((New-UIText "Fleets not deployed stay at $($port.name). A deployed fleet costs 2 IP to send and each week raises your influence in the zone's coastal states. Meeting a rival's fleet raises world tension." -Color '#A9B6C3' -Size 11.5))
    foreach ($z in $dev.seaZones) {
        $mine = [int]$p.Deployments[$z.id]
        $others = @(foreach ($id in ($Game.Powers.Keys | Sort-Object)) { if ($id -ne $p.Id -and [int]$Game.Powers[$id].Deployments[$z.id] -gt 0) { "$($Game.Powers[$id].ShortName) $([int]$Game.Powers[$id].Deployments[$z.id])" } })
        $g = [System.Windows.Controls.Grid]::new()
        $g.Margin = '0,1,0,1'
        foreach ($w in '170', '*', 'Auto') { $cd = [System.Windows.Controls.ColumnDefinition]::new(); $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
        $l = New-UIText $z.name -Color '#8A99A8' -NoWrap -Margin '0'
        $l.VerticalAlignment = 'Center'
        $info = "yours $mine$(if ($others.Count) { '; ' + ($others -join ', ') })"
        $t = New-UIText $info -Size 11.5 -Margin '0' -Color $(if ($others.Count -and $mine) { '#FFA94D' } else { '#D8E1EA' })
        $t.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($t, 1)
        $wrap = New-UIWrap
        $wrap.Margin = '0'
        $coast = (@($z.countries | Where-Object { $Game.Countries[$_] } | ForEach-Object { $Game.Countries[$_].Name }) -join ', ')
        [void]$wrap.Children.Add((New-UIButton 'Deploy' @{ Kind = 'Deploy'; Id = $z.id } $script:ALPDevClick "Send a fleet (2 IP). Influence grows in: $coast" ($deployed -lt $fleets -and $p.InfluencePoints -ge 2)))
        [void]$wrap.Children.Add((New-UIButton 'Recall' @{ Kind = 'Recall'; Id = $z.id } $script:ALPDevClick 'Bring a fleet home.' ($mine -gt 0)))
        [System.Windows.Controls.Grid]::SetColumn($wrap, 2)
        [void]$g.Children.Add($l); [void]$g.Children.Add($t); [void]$g.Children.Add($wrap)
        [void]$Panel.Children.Add($g)
    }
}
