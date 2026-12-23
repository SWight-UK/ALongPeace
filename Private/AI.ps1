function Get-ALPAIBudgetTarget {
    param([hashtable]$Game, [hashtable]$Power)
    $ai = $Power.Ai
    $target = @{
        Economy   = 20 * [double]$ai.economy
        Welfare   = 22 * [double]$ai.domestic
        Science   = 10 * ([double]$ai.economy + [double]$ai.military) / 2
        Military  = 16 * [double]$ai.military
        Security  = 9 * [double]$ai.domestic
        Influence = 9 * [double]$ai.influence
    }
    if ($Power.Approval -lt 42) { $target.Welfare += 6 }
    if ($Power.Elite -lt 42) { $target.Military += 3; $target.Security += 3 }
    if ($Power.Stability -lt 45) { $target.Security += 4 }
    if ($Power.Unemployment -gt 8 -or $Power.Growth -lt 1) { $target.Economy += 5 }
    if ($Game.Tension -gt 65) { $target.Military += 4 * [double]$ai.risk + 1 }
    $rivalStrength = 0.0
    foreach ($r in (Get-ALPRivals $Game $Power.Id)) { $rivalStrength = [Math]::Max($rivalStrength, (Get-ALPEffectiveStrength $Game $Game.Powers[$r])) }
    if ($rivalStrength -gt 0 -and (Get-ALPEffectiveStrength $Game $Power) / $rivalStrength -lt 0.6) { $target.Military += 3 }
    $target
}

function Invoke-ALPAIEconomy {
    param([hashtable]$Game, [hashtable]$Power)
    $target = Get-ALPAIBudgetTarget $Game $Power
    $total = 0.0
    foreach ($k in $script:ALPBudgetKeys) { $total += $target[$k] }
    $budget = @{}
    foreach ($k in $script:ALPBudgetKeys) {
        $desired = $target[$k] / $total * 100
        $current = [double]$Power.Budget[$k]
        $budget[$k] = $current + ([ALPMath]::Clamp(($desired - $current), -1.5, 1.5))
    }
    Set-ALPBudget -Game $Game -PowerId $Power.Id -Budget $budget

    $debt = Get-ALPDebtRatio $Power
    $tax = $Power.TaxRate
    $spend = $Power.SpendRate
    if ($debt -gt 1.0 -or $Power.Inflation -gt 7) {
        if ($Power.Approval -gt 40) { $tax += 0.003 }
        $spend -= 0.003
    }
    elseif ($Power.Approval -lt 38 -and $debt -lt 0.8) { $tax -= 0.003 }
    elseif ($debt -lt 0.4 -and $Power.Growth -lt 1.5) { $spend += 0.002 }
    Set-ALPFiscalPolicy -Game $Game -PowerId $Power.Id -TaxRate $tax -SpendRate $spend

    $r = Get-ALPRandom $Game
    if ($Power.Growth -lt 0.5 -and $debt -lt 0.9 -and $r -lt 0.25) { [void](Invoke-ALPAction $Game $Power.Id 'Stimulus') }
    elseif ($debt -gt 1.2 -and $r -lt 0.2) { [void](Invoke-ALPAction $Game $Power.Id 'Privatisation') }
    elseif ($debt -lt 0.6 -and $r -lt 0.04) { [void](Invoke-ALPAction $Game $Power.Id 'Infrastructure') }
}

function Invoke-ALPAIResearch {
    param([hashtable]$Game, [hashtable]$Power)
    if ($Power.CurrentResearch) { return }
    $options = @(Get-ALPAvailableResearch $Game $Power.Id)
    if ($options.Count -eq 0) { return }
    $best = $null; $bestValue = [double]::MinValue
    foreach ($r in $options) {
        $w = switch ($r.field) { 'Economy' { [double]$Power.Ai.economy } 'Domestic' { [double]$Power.Ai.domestic } 'Military' { [double]$Power.Ai.military } default { 1.0 } }
        $value = $w * 100 / [double]$r.cost + (Get-ALPRandom $Game) * 0.6
        if ($value -gt $bestValue) { $bestValue = $value; $best = $r }
    }
    [void](Start-ALPResearch $Game $Power.Id $best.id)
}

function Invoke-ALPAIPolicies {
    param([hashtable]$Game, [hashtable]$Power)
    if ((Get-ALPRandom $Game) -gt 0.12) { return }
    $data = Get-ALPData
    if ($Power.ActivePolicies.Count -ge 4) {
        # Occasionally drop a policy that is hurting the most pressing problem.
        foreach ($id in @($Power.ActivePolicies)) {
            $fx = $data.PolicyById[$id].effects
            if (($Power.Approval -lt 35 -and [double]$fx.approval -lt 0) -or ($Power.Elite -lt 35 -and [double]$fx.elite -lt 0)) {
                [void](Set-ALPPolicy $Game $Power.Id $id $false)
                return
            }
        }
        return
    }
    $best = $null; $bestValue = 0.5
    foreach ($p in $data.Policies) {
        if ($Power.ActivePolicies -contains $p.id) { continue }
        $cost = [double]$p.enactCost.influencePoints
        if ($Power.InfluencePoints -lt $cost + 15) { continue }
        $fx = Get-ALPEffectsWithTraits $p $Power
        $approvalW = if ($Power.Approval -lt 45) { 1.5 } else { 0.6 }
        $eliteW = if ($Power.Elite -lt 45) { 1.5 } else { 0.5 }
        $value = [double]$fx.growth * 6 * [double]$Power.Ai.economy + [double]$fx.approval * $approvalW + [double]$fx.elite * $eliteW `
            + [double]$fx.stability * $(if ($Power.Stability -lt 50) { 1.5 } else { 0.4 }) + [double]$fx.research * 15 `
            - [double]$fx.unrest * 0.2 - [double]$fx.inflation * $(if ($Power.Inflation -gt 5) { 3 } else { 0.5 }) `
            + [double]$fx.militaryEfficiency * 30 * [double]$Power.Ai.military + [double]$fx.influenceIncome * 25 * [double]$Power.Ai.influence `
            - [double]$fx.tension * 150 * (1.2 - [double]$Power.Ai.risk) - [double]$fx.spendRate * $(if ((Get-ALPDebtRatio $Power) -gt 0.9) { 200 } else { 40 }) `
            + [double]$fx.readiness * 0.1 * [double]$Power.Ai.risk - $cost * 0.2
        if ($p.id -eq 'Austerity' -and (Get-ALPDebtRatio $Power) -gt 1.1) { $value += 6 }
        if ($p.id -eq 'Mobilisation' -and $Game.Tension -lt 70) { continue }
        if ($p.id -eq 'DetenteDoctrine') { if ($Game.Tension -lt 45) { continue } elseif ($Game.Tension -gt 60) { $value += 5 } }
        $value += (Get-ALPRandom $Game) * 2
        if ($value -gt $bestValue) { $bestValue = $value; $best = $p.id }
    }
    if ($best) { [void](Set-ALPPolicy $Game $Power.Id $best $true) }
}

function Invoke-ALPAIMembers {
    param([hashtable]$Game, [hashtable]$Power)
    foreach ($id in @($Power.Members)) {
        $c = $Game.Countries[$id]
        if ($c.Unrest -lt 50) { continue }
        $action = if ($c.Unrest -gt 65 -and $Power.Government -eq 'Democracy') { 'Autonomy' }
        elseif ($c.Stability -lt 40) { 'Garrison' } else { 'Invest' }
        if (-not (Test-ALPAction $Game $Power $action $id)) { [void](Invoke-ALPAction $Game $Power.Id $action $id); return }
    }
}

function Invoke-ALPAIDiplomacy {
    param([hashtable]$Game, [hashtable]$Power)
    $ai = $Power.Ai
    $rivals = @(Get-ALPRivals $Game $Power.Id)

    if ($Game.Tension -gt 68 -and $rivals.Count -gt 0) {
        $rival = Get-ALPRandomItem $Game $rivals
        $action = if ($Game.Tension -gt 80 -and $Power.InfluencePoints -ge 18) { 'ArmsControl' } else { 'Summit' }
        if (-not (Test-ALPAction $Game $Power $action $rival)) { [void](Invoke-ALPAction $Game $Power.Id $action $rival) }
    }

    $actions = [Math]::Min(6, 1 + [int][Math]::Floor($Power.InfluencePoints / 35))
    for ($n = 0; $n -lt $actions; $n++) {
        if ($Power.InfluencePoints -lt 8) { return }
        $best = $null; $bestValue = [double]::MinValue
        foreach ($cid in (Get-ALPCountryOrder $Game)) {
            $c = $Game.Countries[$cid]
            if ($c.Owner) { continue }
            $mine = [double]$c.Influence[$Power.Id]
            $Game.Rng = [ALPMath]::NextState([long]$Game.Rng)
            $value = [double]$c.Baseline[$Power.Id] * 0.8 + [Math]::Sqrt($c.Gdp) * 0.4 + ([double]$Game.Rng / 2147483647.0) * 12
            if ($c.AlignedTo -and $c.AlignedTo -ne $Power.Id -and $rivals -contains $c.AlignedTo) { $value += 8 }
            if ($c.AlignedTo -eq $Power.Id -and $mine -gt 70) { $value -= 25 }
            if ($mine -lt 10) { $value -= 10 }
            if ($value -gt $bestValue) { $bestValue = $value; $best = $c }
        }
        if (-not $best) { return }
        $mine = [double]$best.Influence[$Power.Id]
        $rivalId = Get-ALPTopRivalInCountry $best $Power.Id
        $rivalInf = if ($rivalId) { [double]$best.Influence[$rivalId] } else { 0 }
        $choices = [System.Collections.Generic.List[string]]::new()
        if ($mine -ge 25 -and $Power.TradeLinks -notcontains $best.Id) { $choices.Add('Trade') }
        if ($mine -ge 20 -and (Get-ALPRandom $Game) -lt 0.3) { $choices.Add('ArmsSale') }
        if ($mine -ge 20 -and $best.Unrest -ge 50 -and $Game.Tension -gt 40) { $choices.Add('Peacekeeping') }
        if ($mine -ge 30 -and $best.Stability -lt 50) { $choices.Add('Advisors') }
        if ($rivalInf -gt $mine -and $rivals -contains $rivalId) {
            $choices.Add('Covert')
            if ($best.AlignedTo -eq $rivalId -and [double]$ai.risk -gt 0.4) { $choices.Add('FundOpposition') }
            if ([double]$ai.risk -gt 0.5 -and ($mine -ge 40 -or $best.Unrest -ge 50) -and $Game.Tension -lt 60 -and (Get-ALPRandom $Game) -lt 0.08) { $choices.Add('Intervene') }
        }
        if ($Power.Treasury -gt - $Power.Gdp * 0.9) { $choices.Add('Aid') }
        $choices.Add('Cultural')
        foreach ($action in $choices) {
            if (-not (Test-ALPAction $Game $Power $action $best.Id)) { [void](Invoke-ALPAction $Game $Power.Id $action $best.Id); break }
        }
    }

    if ($rivals.Count -gt 0 -and (Get-ALPRandom $Game) -lt 0.05) {
        $target = Get-ALPRandomItem $Game $rivals
        $action = if ((Get-ALPRandom $Game) -lt 0.6) { 'Espionage' } elseif ($Game.Tension -lt 55 -and [double]$ai.risk -gt 0.4) { 'PowerSanctions' } else { 'Summit' }
        if (-not (Test-ALPAction $Game $Power $action $target)) { [void](Invoke-ALPAction $Game $Power.Id $action $target) }
    }
}

function Invoke-ALPAISurplus {
    <#
    .SYNOPSIS
        Spends accumulated influence on domestic, scientific and prestige measures.
    #>
    param([hashtable]$Game, [hashtable]$Power)
    if ($Power.InfluencePoints -lt 80) { return }
    $debt = Get-ALPDebtRatio $Power
    $options = [System.Collections.Generic.List[object]]::new()
    if ($Power.Approval -lt 60) { $options.Add(@{ Action = 'Propaganda'; Target = $null }) }
    if ($Power.Elite -lt 60) { $options.Add(@{ Action = 'Lobbying'; Target = $null }) }
    if ($debt -lt 1.0) { $options.Add(@{ Action = 'SpaceProgramme'; Target = $null }) }
    $others = @($Game.Powers.Keys | Sort-Object | Where-Object { $_ -ne $Power.Id })
    $partner = Get-ALPRandomItem $Game $others
    if ($partner) { $options.Add(@{ Action = 'ScienceExchange'; Target = $partner }) }
    if ($Game.Tension -gt 50 -and $partner) { $options.Add(@{ Action = 'Summit'; Target = $partner }) }
    foreach ($o in $options) {
        if ($Power.InfluencePoints -lt 60) { break }
        if (-not (Test-ALPAction $Game $Power $o.Action $o.Target)) { [void](Invoke-ALPAction $Game $Power.Id $o.Action $o.Target) }
    }
    if ($Power.InfluencePoints -lt 120) { return }
    $countries = @($Game.Countries.Keys | Sort-Object | Where-Object { -not $Game.Countries[$_].Owner })
    for ($i = 0; $i -lt 6 -and $Power.InfluencePoints -gt 100; $i++) {
        $target = Get-ALPRandomItem $Game $countries
        $action = if ((Get-ALPRandom $Game) -lt 0.5) { 'Aid' } else { 'Cultural' }
        if (-not (Test-ALPAction $Game $Power $action $target)) { [void](Invoke-ALPAction $Game $Power.Id $action $target) }
    }
}

function Invoke-ALPAIMilitary {
    param([hashtable]$Game, [hashtable]$Power)
    $risk = [double]$Power.Ai.risk
    $posture = if ($Game.Tension -gt 75) { 'Defensive' } elseif ($Game.Tension -gt 45 -and $risk -gt 0.5) { 'Deterrent' } elseif ($risk -gt 0.6 -and $Game.Tension -lt 35) { 'Forward' } else { $Power.Posture }
    $alert = if ($Game.Tension -gt 85) { 3 } elseif ($Game.Tension -gt 60) { 4 } else { [Math]::Max([int]$Power.Alert, 4) }
    if ($Power.Alert -eq 5 -and $Game.Tension -lt 60) { $alert = 5 }
    Set-ALPMilitaryPosture -Game $Game -PowerId $Power.Id -Posture $posture -Alert $alert
    $r = Get-ALPRandom $Game
    if ($Power.Readiness -lt 40 -and $Game.Tension -lt 70 -and $r -lt 0.1) { [void](Invoke-ALPAction $Game $Power.Id 'Exercise') }
    elseif ($Game.Tension -gt 60 -and $risk -gt 0.5 -and $r -lt 0.05) { [void](Invoke-ALPAction $Game $Power.Id 'Procurement') }
}

function Invoke-ALPAITurn {
    <#
    .SYNOPSIS
        Weekly decisions for a computer-controlled power.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][hashtable]$Power)
    if ($Game.Over) { return }
    if ($Power.Id -eq $Game.PlayerId) { return }
    $difficulty = if ($Game.Difficulty) { $Game.Difficulty } else { 'Normal' }
    if ($difficulty -eq 'Easy' -and (Get-ALPRandom $Game) -lt 0.25) { return }
    if ($difficulty -eq 'Hard') { $Power.InfluencePoints = [ALPMath]::Clamp(($Power.InfluencePoints + 3), 0, 250) }
    Invoke-ALPAIEconomy $Game $Power
    Invoke-ALPAIResearch $Game $Power
    Invoke-ALPAIPolicies $Game $Power
    Invoke-ALPAIMembers $Game $Power
    Invoke-ALPAIDiplomacy $Game $Power
    Invoke-ALPAIMilitary $Game $Power
    Invoke-ALPAIDevelopment $Game $Power
    Invoke-ALPAISurplus $Game $Power
}
