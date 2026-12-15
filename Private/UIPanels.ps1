function Build-ALPOverviewPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $data = Get-ALPData
    [void]$Panel.Children.Add((New-UIText $p.Name -Size 18 -Bold -Color $p.Color))
    [void]$Panel.Children.Add((New-UIText "$($p.LeaderTitle) - $(if ($p.Government -eq 'Democracy') { 'democratic government' } else { 'one-party state' })" -Color '#A9B6C3'))
    [void]$Panel.Children.Add((New-UIText $data.PowerById[$p.Id].description -Color '#A9B6C3' -Size 11.5))
    [void]$Panel.Children.Add((New-UIHeader 'State of the nation'))
    [void]$Panel.Children.Add((New-UIRow 'World ranking' "#$($p.Rank) of $($Game.Powers.Count)  (score $([Math]::Round($p.Score, 1)))"))
    [void]$Panel.Children.Add((New-UIRow 'Economy' "$(Format-ALPMoney $p.Gdp) GDP, growth $([Math]::Round($p.Growth, 1))%"))
    [void]$Panel.Children.Add((New-UIRow 'Inflation / unemployment' "$([Math]::Round($p.Inflation, 1))% / $([Math]::Round($p.Unemployment, 1))%"))
    $debt = Get-ALPDebtRatio $p
    [void]$Panel.Children.Add((New-UIRow 'Public finances' $(if ($p.Treasury -ge 0) { "Reserves $(Format-ALPMoney $p.Treasury)" } else { "Debt $([Math]::Round($debt * 100))% of GDP" }) $(if ($debt -gt 1.1) { '#FF8A8A' } else { '#D8E1EA' })))
    [void]$Panel.Children.Add((New-UIBar 'Public approval' $p.Approval -Tip 'Driven by welfare, taxes, inflation, jobs and growth. Low approval loses elections and fuels strikes.'))
    [void]$Panel.Children.Add((New-UIBar 'Elite support' $p.Elite -Tip 'Generals, officials and business. Very low elite support invites coups.'))
    [void]$Panel.Children.Add((New-UIBar 'Regime stability' $p.Stability -Tip 'Overall grip on power. Affects growth and crisis outcomes.'))
    [void]$Panel.Children.Add((New-UIRow 'Technology level' ([Math]::Round($p.Tech, 2)).ToString()))
    [void]$Panel.Children.Add((New-UIRow 'Influence points' "$([Math]::Floor($p.InfluencePoints))  (spend on actions and policies)" '#FFD166'))
    if ($p.NextElectionDay) {
        $date = (Get-ALPDate $Game).AddDays($p.NextElectionDay - $Game.Day).ToString('d MMM yyyy')
        [void]$Panel.Children.Add((New-UIRow 'Next election' "$date (win chance rises with approval)"))
    }
    $sphere = @($Game.Countries.Values | Where-Object { $_.AlignedTo -eq $p.Id -and -not $_.Owner }).Count
    [void]$Panel.Children.Add((New-UIRow 'Members / sphere' "$($p.Members.Count) member states, $sphere aligned countries"))

    $mods = @($Game.Modifiers | Where-Object { $_.PowerId -eq $p.Id })
    if ($mods.Count) {
        [void]$Panel.Children.Add((New-UIHeader 'Temporary effects'))
        foreach ($m in $mods) {
            [void]$Panel.Children.Add((New-UIText "$($m.Source): $(Format-ALPEffects @{ $m.Key = $m.Value }) ($([int]($m.UntilDay - $Game.Day)) days left)" -Size 11.5 -Color '#C9B37A'))
        }
    }
    [void]$Panel.Children.Add((New-UIHeader 'How to play'))
    foreach ($line in @(
            'Time runs continuously: pause with Space or the pause button; 1/2/3 set speed.',
            'Economy: set taxes, spending and the budget split. Deficits cause debt and inflation.',
            'Domestic: keep approval, elites and member states content or face strikes, coups and secession.',
            'Science: pick research projects; they unlock lasting bonuses.',
            'Military: strength deters rivals and wins confrontations. Raising alert levels raises world tension.',
            'Diplomacy: click a country on the map to aid, trade, advise, subvert or intervene.',
            'Crises appear at the bottom left and have deadlines. If you do nothing, the default happens.',
            'If world tension reaches 100 the long peace ends in nuclear war.')) {
        [void]$Panel.Children.Add((New-UIText "- $line" -Size 11.5 -Color '#A9B6C3'))
    }
}

$script:ALPSliderChanged = {
    param($s, $e)
    $t = $s.Tag
    $ui = $script:UI
    if ($ui.Building) { return }
    $value = [Math]::Round($s.Value, 3)
    switch ($t.Kind) {
        'Tax' { Set-ALPFiscalPolicy -Game $ui.Game -PowerId $ui.Game.PlayerId -TaxRate $value }
        'Spend' { Set-ALPFiscalPolicy -Game $ui.Game -PowerId $ui.Game.PlayerId -SpendRate $value }
        'Budget' { $ui.PendingBudget[$t.Key] = [Math]::Round($s.Value, 1) }
    }
    if ($t.Label) {
        $t.Label.Text = if ($t.Kind -eq 'Budget') { "$([Math]::Round($s.Value))" } else { "$([Math]::Round($s.Value * 100, 1))%" }
    }
}

function New-UISlider {
    param([string]$Label, [double]$Min, [double]$Max, [double]$Value, [hashtable]$Tag, [string]$Tip, [double]$Step = 0.005)
    $g = [System.Windows.Controls.Grid]::new()
    $g.Margin = '0,2,0,2'
    foreach ($w in '170', '*', '60') { $cd = [System.Windows.Controls.ColumnDefinition]::new(); $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
    $l = New-UIText $Label -Color '#8A99A8' -NoWrap -Margin '0'
    $slider = [System.Windows.Controls.Slider]::new()
    $slider.Minimum = $Min; $slider.Maximum = $Max; $slider.Value = $Value
    $slider.SmallChange = $Step; $slider.LargeChange = $Step * 4
    $slider.TickFrequency = $Step; $slider.IsSnapToTickEnabled = $true
    $slider.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($slider, 1)
    $text = if ($Tag.Kind -eq 'Budget') { "$([Math]::Round($Value))" } else { "$([Math]::Round($Value * 100, 1))%" }
    $v = New-UIText $text -NoWrap -Margin '6,0,0,0'
    [System.Windows.Controls.Grid]::SetColumn($v, 2)
    $Tag.Label = $v
    $slider.Tag = $Tag
    $slider.Add_ValueChanged($script:ALPSliderChanged)
    [void]$g.Children.Add($l); [void]$g.Children.Add($slider); [void]$g.Children.Add($v)
    if ($Tip) { $g.ToolTip = $Tip }
    $g
}

$script:ALPApplyBudget = {
    param($s, $e)
    $ui = $script:UI
    $p = $ui.Game.Powers[$ui.Game.PlayerId]
    $budget = @{}
    foreach ($k in $script:ALPBudgetKeys) { $budget[$k] = if ($ui.PendingBudget.ContainsKey($k)) { $ui.PendingBudget[$k] } else { $p.Budget[$k] } }
    Set-ALPBudget -Game $ui.Game -PowerId $p.Id -Budget $budget
    $ui.PendingBudget.Clear()
    Show-ALPStatus 'New budget allocation approved.' '#8EC5FF'
    Update-ALPUI -Full
}

function Get-ALPBudgetTip {
    <#
    .SYNOPSIS
        Explains what one more point of a budget share (or fiscal rate) does, using the live simulation formulas.
    #>
    param([hashtable]$Game, [hashtable]$Power, [string]$Key)
    $spendRate = Get-ALPSpendRate $Game $Power
    $perPoint = Format-ALPMoney ($Power.Gdp * $spendRate / 100)
    $research = $spendRate * 10 * (0.5 + $Power.Tech / 10) * [Math]::Pow([Math]::Max(50, $Power.Gdp) / 2000, 0.25) * 0.01 * 30
    $ip = $spendRate * [Math]::Sqrt([Math]::Max(1, $Power.Gdp)) * 0.1 * (1 + (Get-ALPMod $Game $Power 'influenceIncome')) * 0.01 * 30
    $stab = if ($Power.Government -eq 'OneParty') { 0.8 } else { 0.4 }
    $body = switch ($Key) {
        'Economy' { "Infrastructure and industry.`nEach point: growth +0.06%/yr, elite support +0.2." }
        'Welfare' { "Pensions, health and subsidies.`nEach point: approval +0.8 (target)." }
        'Science' { "Research institutes and universities.`nEach point: about +$([Math]::Round($research, 2)) research points a month." }
        'Military' { "Long-term force building and equipment.`nEach point: elite support +0.6; raises base forces and the equipment target (+1.5)." }
        'Security' { "Police and intelligence services.`nEach point: elite support +0.6, stability +$stab (target), lower unrest in member states." }
        'Influence' { "Diplomats, media and aid.`nEach point: about +$([Math]::Round($ip, 2)) influence points a month." }
        'Tax' {
            $over = if ($Power.TaxRate -gt 0.32) { "`nAbove 32%, each point also cuts growth by 0.06%/yr (now -$([Math]::Round(($Power.TaxRate - 0.32) * 6, 2))%)." } else { "`nAbove 32% taxes start to cut growth." }
            "Each point of GDP: revenue +$(Format-ALPMoney ($Power.Gdp / 100))/yr, approval -0.6 (target).$over"
        }
        'Spend' {
            $deficit = ($Power.Gdp * ($spendRate - $Power.TaxRate)) / [Math]::Max(1, $Power.Gdp) * 100
            "Each point of GDP funds every budget area proportionally ($(Format-ALPMoney ($Power.Gdp / 100))/yr).`nDeficits push inflation up by 0.35 per point of GDP. Current primary balance: $([Math]::Round(-$deficit, 1))% of GDP."
        }
    }
    if ($Key -in $script:ALPBudgetKeys) { "$body`nOne point of the budget is $perPoint a year.`nChanges take effect when you press Apply budget." } else { $body }
}

function Build-ALPEconomyPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    $spendRate = Get-ALPSpendRate $Game $p
    $revenue = $p.Gdp * $p.TaxRate
    $spending = $p.Gdp * $spendRate
    $debtRatio = Get-ALPDebtRatio $p
    $interestRate = 0.03 + [Math]::Max(0, $debtRatio - 0.6) * 0.04 + [Math]::Max(0, $p.Inflation) * 0.003
    $interest = [Math]::Max(0, - $p.Treasury) * $interestRate
    [void]$Panel.Children.Add((New-UIHeader 'National accounts'))
    [void]$Panel.Children.Add((New-UIRow 'GDP' "$(Format-ALPMoney $p.Gdp)  (growth $([Math]::Round($p.Growth, 2))%)"))
    [void]$Panel.Children.Add((New-UIRow 'Inflation' "$([Math]::Round($p.Inflation, 1))%" $(if ($p.Inflation -gt 8) { '#FF8A8A' } else { '#D8E1EA' })))
    [void]$Panel.Children.Add((New-UIRow 'Unemployment' "$([Math]::Round($p.Unemployment, 1))%"))
    [void]$Panel.Children.Add((New-UIRow 'Revenue / year' (Format-ALPMoney $revenue)))
    [void]$Panel.Children.Add((New-UIRow 'Spending / year' (Format-ALPMoney $spending)))
    [void]$Panel.Children.Add((New-UIRow 'Debt interest / year' "$(Format-ALPMoney $interest) at $([Math]::Round($interestRate * 100, 1))%"))
    $balance = $revenue - $spending - $interest
    [void]$Panel.Children.Add((New-UIRow 'Budget balance' "$(Format-ALPMoney $balance) ($([Math]::Round($balance / $p.Gdp * 100, 1))% of GDP)" $(if ($balance -lt 0) { '#F4A6A6' } else { '#9BE0B0' })))
    [void]$Panel.Children.Add((New-UIRow 'Treasury' $(if ($p.Treasury -ge 0) { "Reserves $(Format-ALPMoney $p.Treasury)" } else { "Debt $(Format-ALPMoney (-$p.Treasury)) ($([Math]::Round($debtRatio * 100))% of GDP)" })))
    [void]$Panel.Children.Add((New-UIRow 'Trade agreements' "$($p.TradeLinks.Count) (each adds growth)"))

    [void]$Panel.Children.Add((New-UIHeader 'Fiscal policy'))
    [void]$Panel.Children.Add((New-UISlider 'Tax rate (% of GDP)' 0.1 0.6 $p.TaxRate @{ Kind = 'Tax' } (Get-ALPBudgetTip $Game $p 'Tax')))
    [void]$Panel.Children.Add((New-UISlider 'Spending (% of GDP)' 0.12 0.65 $p.SpendRate @{ Kind = 'Spend' } (Get-ALPBudgetTip $Game $p 'Spend')))

    [void]$Panel.Children.Add((New-UIHeader 'Budget allocation (shares are normalised to 100)'))
    foreach ($k in $script:ALPBudgetKeys) {
        $value = if ($script:UI.PendingBudget.ContainsKey($k)) { $script:UI.PendingBudget[$k] } else { [double]$p.Budget[$k] }
        [void]$Panel.Children.Add((New-UISlider $k 1 60 $value @{ Kind = 'Budget'; Key = $k } (Get-ALPBudgetTip $Game $p $k) 1))
    }
    $apply = New-UIButton 'Apply budget' $null $script:ALPApplyBudget 'Approve the new allocation.' $true '#4FA36B'
    $apply.HorizontalAlignment = 'Left'
    [void]$Panel.Children.Add($apply)

    [void]$Panel.Children.Add((New-UIHeader 'Economic measures'))
    $wrap = New-UIWrap
    foreach ($a in 'Stimulus', 'Infrastructure', 'MoneyPrinting', 'Privatisation') { [void]$wrap.Children.Add((New-UIActionButton $Game $a)) }
    [void]$Panel.Children.Add($wrap)
    Add-UIInfrastructure $Panel $Game
    Add-UIPolicies $Panel $Game 'Economic'
}

function Build-ALPDomesticPanel {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    $p = $Game.Powers[$Game.PlayerId]
    [void]$Panel.Children.Add((New-UIHeader 'Home front'))
    [void]$Panel.Children.Add((New-UIBar 'Public approval' $p.Approval))
    [void]$Panel.Children.Add((New-UIBar 'Elite support' $p.Elite))
    [void]$Panel.Children.Add((New-UIBar 'Regime stability' $p.Stability))
    $note = if ($p.Government -eq 'Democracy') { 'Democracy: approval decides elections every four years.' } else { 'One-party state: elites and security matter more than votes; low elite support risks a coup.' }
    [void]$Panel.Children.Add((New-UIText $note -Color '#A9B6C3' -Size 11.5))

    [void]$Panel.Children.Add((New-UIHeader 'Domestic measures'))
    $wrap = New-UIWrap
    foreach ($a in 'Propaganda', 'Lobbying') { [void]$wrap.Children.Add((New-UIActionButton $Game $a)) }
    [void]$Panel.Children.Add($wrap)

    [void]$Panel.Children.Add((New-UIHeader "Member states ($($p.Members.Count))"))
    [void]$Panel.Children.Add((New-UIText 'Unrest above 45 can trigger independence movements. Click a member on the map for details.' -Color '#A9B6C3' -Size 11.5))
    $members = @($p.Members | ForEach-Object { $Game.Countries[$_] } | Sort-Object Unrest -Descending)
    foreach ($c in $members) {
        $card = New-UICard $(if ($c.Unrest -ge 45) { '#B85C38' } else { '#24364A' })
        $sp = $card.Child
        [void]$sp.Children.Add((New-UIText $c.Name -Bold))
        [void]$sp.Children.Add((New-UIBar 'Unrest' $c.Unrest -Color (Get-ALPHeatColor (100 - $c.Unrest))))
        [void]$sp.Children.Add((New-UIBar 'Stability' $c.Stability))
        $wrap = New-UIWrap
        foreach ($a in 'Invest', 'Autonomy', 'Garrison') { [void]$wrap.Children.Add((New-UIActionButton $Game $a $c.Id)) }
        [void]$sp.Children.Add($wrap)
        [void]$Panel.Children.Add($card)
    }
    Add-UIPolicies $Panel $Game 'Domestic'
}
