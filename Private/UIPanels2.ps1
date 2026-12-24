$script:ALPResearchClick = {
    param($s, $e)
    $result = Start-ALPResearch -Game $script:UI.Game -PowerId $script:UI.Game.PlayerId -ProjectId $s.Tag
    Show-ALPStatus $result.Message $(if ($result.Success) { '#8EC5FF' } else { '#F4A6A6' })
    Update-ALPUI -Full
}

$script:ALPPostureClick = {
    param($s, $e)
    $t = $s.Tag
    $ui = $script:UI
    if ($t.Posture) { Set-ALPMilitaryPosture -Game $ui.Game -PowerId $ui.Game.PlayerId -Posture $t.Posture }
    if ($t.Alert) { Set-ALPMilitaryPosture -Game $ui.Game -PowerId $ui.Game.PlayerId -Alert $t.Alert }
    Update-ALPUI -Full
}

$script:ALPSelectCountryClick = {
    param($s, $e)
    Select-ALPCountry $s.Tag
}

function Build-ALPSciencePanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $data = Get-ALPData
    [void]$Panel.Children.Add((New-UIHeader 'Research'))
    [void]$Panel.Children.Add((New-UIRow 'Technology level' ([Math]::Round($p.Tech, 2)).ToString()))
    [void]$Panel.Children.Add((New-UIRow 'Research output' "$([Math]::Round($p.ResearchRate * 30, 1)) points / month" -Tip 'Raised by the Science budget share, total spending, technology and GDP.'))
    if ($p.CurrentResearch) {
        $proj = $data.ResearchById[$p.CurrentResearch]
        $remaining = [double]$proj.cost - $p.ResearchProgress
        $eta = if ($p.ResearchRate -gt 0) { "$([Math]::Ceiling($remaining / $p.ResearchRate)) days" } else { 'never at current funding' }
        [void]$Panel.Children.Add((New-UIBar "Current: $($proj.name)" $p.ResearchProgress -Max ([double]$proj.cost) -Color '#5FB3F9' -Text "ETA $eta"))
    }
    else {
        [void]$Panel.Children.Add((New-UIText 'No research project selected - research output is being wasted.' -Color '#FFA94D' -Bold))
    }
    [void]$Panel.Children.Add((New-UIText 'Switching project halves the progress already made.' -Color '#8A99A8' -Size 11.5))

    [void]$Panel.Children.Add((New-UIHeader 'Available projects'))
    foreach ($r in @(Get-ALPAvailableResearch -Game $Game -PowerId $p.Id | Sort-Object field, cost)) {
        $current = $r.id -eq $p.CurrentResearch
        $card = New-UICard $(if ($current) { '#5FB3F9' } else { '#24364A' })
        $sp = $card.Child
        [void]$sp.Children.Add((New-UIText "$($r.name)  [$($r.field), $($r.cost) pts]" -Bold))
        [void]$sp.Children.Add((New-UIText $r.description -Color '#A9B6C3' -Size 11.5))
        [void]$sp.Children.Add((New-UIText (Format-ALPEffects $r.effects) -Color '#C9B37A' -Size 11.5))
        if (-not $current) {
            $eta = if ($p.ResearchRate -gt 0) { "about $([Math]::Ceiling([double]$r.cost / $p.ResearchRate)) days at current output" } else { 'never at current funding' }
            $tip = "Takes $eta.`nOn completion: $(Format-ALPEffects $r.effects)."
            if ($p.CurrentResearch) { $tip += "`nSwitching halves the $([Math]::Round($p.ResearchProgress)) points already spent on $($data.ResearchById[$p.CurrentResearch].name)." }
            $btn = New-UIButton 'Start research' $r.id $script:ALPResearchClick $tip
            $btn.HorizontalAlignment = 'Left'
            [void]$sp.Children.Add($btn)
        }
        [void]$Panel.Children.Add($card)
    }
    $locked = @($data.Research | Where-Object { $p.CompletedResearch -notcontains $_.id -and ($_.requires | Where-Object { $p.CompletedResearch -notcontains $_ }) })
    if ($locked.Count) {
        [void]$Panel.Children.Add((New-UIHeader 'Locked projects'))
        foreach ($r in $locked) {
            $needs = ($r.requires | ForEach-Object { $data.ResearchById[$_].name }) -join ', '
            [void]$Panel.Children.Add((New-UIText "$($r.name) - needs $needs" -Color '#6F7F8F' -Size 11.5))
        }
    }
    if ($p.CompletedResearch.Count) {
        [void]$Panel.Children.Add((New-UIHeader 'Completed'))
        [void]$Panel.Children.Add((New-UIText (($p.CompletedResearch | ForEach-Object { $data.ResearchById[$_].name }) -join ', ') -Color '#9BE0B0' -Size 11.5))
    }
    [void]$Panel.Children.Add((New-UIHeader 'Scientific operations'))
    $wrap = New-UIWrap
    foreach ($rival in (Get-ALPRivals $Game $p.Id)) {
        [void]$wrap.Children.Add((New-UIActionButton $Game 'Espionage' $rival "Spy on $($Game.Powers[$rival].ShortName)"))
    }
    [void]$Panel.Children.Add($wrap)
    Add-UISpaceOperations $Panel $Game
    Add-UIPolicies $Panel $Game 'Scientific'
}

function Build-ALPMilitaryPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    [void]$Panel.Children.Add((New-UIHeader 'Armed forces'))
    $strengths = @{}
    foreach ($id in ($Game.Powers.Keys | Sort-Object)) { $strengths[$id] = Get-ALPEffectiveStrength $Game $Game.Powers[$id] }
    $max = [Math]::Max(1, ($strengths.Values | Measure-Object -Maximum).Maximum)
    foreach ($id in ($strengths.Keys | Sort-Object { - $strengths[$_] })) {
        $q = $Game.Powers[$id]
        $label = "$($q.ShortName)$(if ($q.Nuclear) { ' (nuclear)' })"
        [void]$Panel.Children.Add((New-UIBar $label $strengths[$id] -Max $max -Color $q.Color -Text ([Math]::Round($strengths[$id])).ToString()))
    }
    [void]$Panel.Children.Add((New-UIBar 'Your readiness' $p.Readiness -Tip 'Readiness follows posture and alert level.'))
    [void]$Panel.Children.Add((New-UIRow 'Military budget' "$([Math]::Round($p.Budget.Military, 1))% of spending ($(Format-ALPMoney ($p.Gdp * (Get-ALPSpendRate $Game $p) * $p.Budget.Military / 100)) / yr)"))
    Add-UIForces $Panel $Game

    [void]$Panel.Children.Add((New-UIHeader "Posture: $($p.Posture)"))
    [void]$Panel.Children.Add((New-UIText 'Defensive is cheap and calm. Forward raises readiness and costs 1% of GDP, but raises world tension.' -Color '#A9B6C3' -Size 11.5))
    $wrap = New-UIWrap
    foreach ($pos in 'Defensive', 'Deterrent', 'Forward') {
        $target = [Math]::Round($script:ALPPostures[$pos] + (4 - $p.Alert) * 8)
        $tip = "Readiness target $target at DEFCON $($p.Alert)."
        if ($pos -eq 'Forward') { $tip += "`nCosts an extra 1% of GDP ($(Format-ALPMoney ($p.Gdp * 0.01))/yr) and adds world tension every day (about +7 a year)." }
        elseif ($pos -eq 'Defensive') { $tip += "`nNo extra cost or tension, but lower readiness weakens you in military confrontations." }
        else { $tip += "`nBalanced: no extra cost or tension." }
        [void]$wrap.Children.Add((New-UIButton $pos @{ Posture = $pos } $script:ALPPostureClick $tip ($p.Posture -ne $pos) $(if ($p.Posture -eq $pos) { '#5FB3F9' })))
    }
    [void]$Panel.Children.Add($wrap)

    [void]$Panel.Children.Add((New-UIHeader "Alert level: DEFCON $($p.Alert)"))
    [void]$Panel.Children.Add((New-UIText 'Lower numbers mean higher alert. High alert boosts readiness but nuclear powers on alert push tension up quickly; DEFCON 1-2 also worries the public.' -Color '#A9B6C3' -Size 11.5))
    $wrap = New-UIWrap
    foreach ($a in 5, 4, 3, 2, 1) {
        $color = @{ 5 = '#4FA36B'; 4 = '#8BC34A'; 3 = '#FFD166'; 2 = '#FFA94D'; 1 = '#FF6B6B' }[$a]
        $levels = 4 - $a
        $lines = @("Readiness target $([Math]::Round($script:ALPPostures[$p.Posture] + $levels * 8)) with $($p.Posture) posture.")
        if ($levels -gt 0) {
            $lines += "Growth -$([Math]::Round($levels * 0.12, 2))%/yr from mobilisation; +$($levels * 4)% odds in military contests."
            if ($p.Nuclear) { $lines += "Nuclear alert: world tension rises about +$([Math]::Round($levels * 0.02 * 365, 1)) a year." }
        }
        elseif ($levels -lt 0) { $lines += 'Stand-down: lower readiness, but no growth penalty.' }
        if ($a -lt $p.Alert -and $p.Nuclear) { $lines += "Raising the alert now adds +$(($p.Alert - $a) * 3) tension immediately." }
        if ($a -le 2) { $lines += 'Approval target -5: the public is frightened.' }
        [void]$wrap.Children.Add((New-UIButton "DEFCON $a" @{ Alert = $a } $script:ALPPostureClick ($lines -join "`n") ($p.Alert -ne $a) $color))
    }
    [void]$Panel.Children.Add($wrap)

    [void]$Panel.Children.Add((New-UIHeader 'Military measures'))
    $wrap = New-UIWrap
    foreach ($a in 'Exercise', 'Procurement', 'NuclearModernise') { [void]$wrap.Children.Add((New-UIActionButton $Game $a)) }
    [void]$Panel.Children.Add($wrap)
    Add-UIActiveMissions $Panel $Game @('Military', 'Peacekeeping')
    $sel = $script:UI.SelectedId
    if ($sel -and $Game.Countries[$sel] -and -not $Game.Countries[$sel].Owner) {
        $wrap = New-UIWrap
        [void]$wrap.Children.Add((New-UIActionButton $Game 'Intervene' $sel "Intervene in $($Game.Countries[$sel].Name)"))
        [void]$Panel.Children.Add($wrap)
        Add-UIConflictOperations $Panel $Game $sel
    }
    else {
        [void]$Panel.Children.Add((New-UIText 'Select an independent country on the map to consider intervention.' -Color '#8A99A8' -Size 11.5))
    }
    Add-UIPolicies $Panel $Game 'Military'
}

function Build-ALPDiplomacyPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $sel = $script:UI.SelectedId
    $c = if ($sel) { $Game.Countries[$sel] } else { $null }
    if (-not $c) {
        [void]$Panel.Children.Add((New-UIHeader 'Select a country'))
        [void]$Panel.Children.Add((New-UIText 'Click any country on the map to see its politics and act there.' -Color '#A9B6C3'))
    }
    else {
        [void]$Panel.Children.Add((New-UIText $c.Name -Size 18 -Bold))
        $status = if ($c.Owner) { "Member state of the $($Game.Powers[$c.Owner].Name)" }
        elseif ($c.AlignedTo) { "Independent, aligned with $($Game.Powers[$c.AlignedTo].ShortName)" }
        else { 'Independent and non-aligned' }
        [void]$Panel.Children.Add((New-UIText "$status - $($c.Continent)" -Color '#A9B6C3'))
        [void]$Panel.Children.Add((New-UIRow 'GDP / population' "$(Format-ALPMoney $c.Gdp) / $([Math]::Round($c.Pop / 1e6, 1))m"))
        [void]$Panel.Children.Add((New-UIBar 'Stability' $c.Stability))
        [void]$Panel.Children.Add((New-UIBar 'Unrest' $c.Unrest -Color (Get-ALPHeatColor (100 - $c.Unrest))))
        if ($c.Owner) {
            if ($c.Owner -eq $p.Id) {
                $wrap = New-UIWrap
                foreach ($a in 'Invest', 'Autonomy', 'Garrison') { [void]$wrap.Children.Add((New-UIActionButton $Game $a $c.Id)) }
                [void]$Panel.Children.Add($wrap)
            }
        }
        else {
            [void]$Panel.Children.Add((New-UIHeader 'Influence (35+ with a 10-point lead aligns the country)'))
            foreach ($k in ($c.Influence.Keys | Sort-Object { - [double]$c.Influence[$_] })) {
                $v = [double]$c.Influence[$k]
                if ($v -lt 1 -and $k -ne $p.Id) { continue }
                [void]$Panel.Children.Add((New-UIBar $Game.Powers[$k].ShortName $v -Color $Game.Powers[$k].Color))
            }
            if ($p.TradeLinks -contains $c.Id) { [void]$Panel.Children.Add((New-UIText 'You have a trade agreement here.' -Color '#9BE0B0' -Size 11.5)) }
            [void]$Panel.Children.Add((New-UIHeader 'Actions'))
            $wrap = New-UIWrap
            foreach ($a in 'Aid', 'Cultural', 'Trade', 'Advisors', 'ArmsSale', 'Covert', 'FundOpposition', 'Sanction', 'Intervene') { [void]$wrap.Children.Add((New-UIActionButton $Game $a $c.Id)) }
            [void]$Panel.Children.Add($wrap)
            Add-UIConflictOperations $Panel $Game $c.Id
        }
    }

    [void]$Panel.Children.Add((New-UIHeader 'Great-power relations'))
    $rivals = Get-ALPRivals $Game $p.Id
    foreach ($id in ($Game.Powers.Keys | Sort-Object)) {
        if ($id -eq $p.Id) { continue }
        $q = $Game.Powers[$id]
        $card = New-UICard $q.Color
        $sp = $card.Child
        $isRival = $rivals -contains $id
        [void]$sp.Children.Add((New-UIText "$($q.Name)$(if ($isRival) { '  - RIVAL' })" -Bold -Color $(if ($isRival) { '#FF9F9F' } else { '#D8E1EA' })))
        [void]$sp.Children.Add((New-UIText "Rank #$($q.Rank), posture $($q.Posture), DEFCON $($q.Alert), stability $([Math]::Round($q.Stability))" -Color '#A9B6C3' -Size 11.5))
        $wrap = New-UIWrap
        foreach ($a in 'Summit', 'ArmsControl', 'ScienceExchange', 'PowerSanctions', 'Espionage') { [void]$wrap.Children.Add((New-UIActionButton $Game $a $id)) }
        [void]$sp.Children.Add($wrap)
        Add-UIRivalOperations $sp $Game $id
        [void]$Panel.Children.Add($card)
    }
    Add-UIPolicies $Panel $Game 'Diplomatic'
}

function Build-ALPWorldPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    [void]$Panel.Children.Add((New-UIHeader 'World tension'))
    [void]$Panel.Children.Add((New-UIBar 'Tension' $Game.Tension -Color (Get-ALPHeatColor (100 - $Game.Tension)) -Tip 'At 100 the long peace ends in nuclear war. Forward postures, high alert and confrontations raise it; summits and detente lower it.'))
    [void]$Panel.Children.Add((New-UIHeader 'Rankings'))
    foreach ($r in $Game.Rankings) {
        $q = $Game.Powers[$r.Id]
        $card = New-UICard $(if ($r.Id -eq $Game.PlayerId) { '#FFD166' } else { $q.Color })
        $sp = $card.Child
        [void]$sp.Children.Add((New-UIText "#$($r.Rank)  $($q.Name)  - score $($r.Score)" -Bold -Color $q.Color))
        $sphere = @($Game.Countries.Values | Where-Object { $_.AlignedTo -eq $r.Id -and -not $_.Owner }).Count
        [void]$sp.Children.Add((New-UIText "GDP $(Format-ALPMoney $r.Gdp), strength $($r.Strength), stability $($r.Stability), tech $([Math]::Round($q.Tech, 1)), sphere $sphere countries" -Color '#A9B6C3' -Size 11.5))
        [void]$Panel.Children.Add($card)
    }
    [void]$Panel.Children.Add((New-UIHeader 'Most unstable countries'))
    foreach ($c in @($Game.Countries.Values | Sort-Object { $_.Unrest } -Descending | Select-Object -First 8)) {
        $b = New-UIButton "$($c.Name) - unrest $([Math]::Round($c.Unrest))" $c.Id $script:ALPSelectCountryClick
        $b.HorizontalAlignment = 'Left'
        $b.Margin = '0,1,0,1'
        [void]$Panel.Children.Add($b)
    }
}
