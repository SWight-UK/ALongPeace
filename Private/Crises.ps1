$script:ALPCrisisDailyChance = 1.0 / 45
$script:ALPMaxPlayerCrises = 2

function Get-ALPCrisisDefaultIndex {
    param([hashtable]$Template)
    if ($null -ne $Template.defaultOption) { return [int]$Template.defaultOption }
    for ($i = 0; $i -lt $Template.options.Count; $i++) { if ($Template.options[$i].isDefault) { return $i } }
    $Template.options.Count - 1
}

function Format-ALPCrisisText {
    param([string]$Text, [hashtable]$Game, [hashtable]$Crisis)
    $power = $Game.Powers[$Crisis.PowerId]
    $Text = $Text.Replace('{Power}', $power.Name).Replace('{Capital}', [string]$power.Capital.name)
    if ($Crisis.CountryId) { $Text = $Text.Replace('{Country}', $Game.Countries[$Crisis.CountryId].Name) }
    if ($Crisis.RivalId) { $Text = $Text.Replace('{Rival}', $Game.Powers[$Crisis.RivalId].Name) }
    $Text
}

function Get-ALPCrisisCandidates {
    <#
    .SYNOPSIS
        Returns possible (CountryId, RivalId) bindings for a crisis template, or nothing if conditions fail.
    #>
    param([hashtable]$Game, [hashtable]$Power, [hashtable]$Template)
    $cond = if ($Template.conditions) { $Template.conditions } else { @{} }
    if ($null -ne $cond.maxApproval -and $Power.Approval -gt $cond.maxApproval) { return }
    if ($null -ne $cond.maxElite -and $Power.Elite -gt $cond.maxElite) { return }
    if ($cond.government -and $Power.Government -ne $cond.government) { return }
    if ($null -ne $cond.minScience -and $Power.Budget.Science -lt $cond.minScience) { return }
    if ($null -ne $cond.minTension -and $Game.Tension -lt $cond.minTension) { return }
    if ($cond.trait -and $Power.Traits -notcontains $cond.trait) { return }
    if ($cond.minInflationOrDebt -and $Power.Inflation -lt 8 -and (Get-ALPDebtRatio $Power) -lt 1.1) { return }
    if ($null -ne $cond.memberCountMin -and $Power.Members.Count -lt $cond.memberCountMin) { return }
    if ($null -ne $cond.maxStability -and $Power.Stability -gt $cond.maxStability) { return }
    if ($null -ne $cond.minDeployedFleets -and ($null -eq $Power.Deployments -or (Get-ALPDeployedFleets $Power) -lt $cond.minDeployedFleets)) { return }

    switch ($Template.scope) {
        'Domestic' { @{ CountryId = $null; RivalId = $null } }
        'Member' {
            for ($i = 1; $i -lt $Power.Members.Count; $i++) {
                $c = $Game.Countries[$Power.Members[$i]]
                if ($null -ne $cond.minUnrest -and $c.Unrest -lt $cond.minUnrest) { continue }
                @{ CountryId = $c.Id; RivalId = $null }
            }
        }
        'Country' {
            foreach ($id in @($Game.Countries.Keys | Sort-Object)) {
                $c = $Game.Countries[$id]
                if ($c.Owner) { continue }
                if ($null -ne $cond.minInfluence -and [double]$c.Influence[$Power.Id] -lt $cond.minInfluence) { continue }
                if ($null -ne $cond.maxCountryStability -and $c.Stability -gt $cond.maxCountryStability) { continue }
                @{ CountryId = $id; RivalId = (Get-ALPTopRivalInCountry $c $Power.Id) }
            }
        }
        'Rival' {
            foreach ($rivalId in (Get-ALPRivals $Game $Power.Id)) {
                $rival = $Game.Powers[$rivalId]
                if ($cond.rivalNuclear -and -not $rival.Nuclear) { continue }
                $contested = @(foreach ($id in @($Game.Countries.Keys | Sort-Object)) {
                        $c = $Game.Countries[$id]
                        if (-not $c.Owner -and [double]$c.Influence[$Power.Id] -ge 20 -and [double]$c.Influence[$rivalId] -ge 20) { $id }
                    })
                if ($contested.Count -gt 0) {
                    @{ CountryId = (Get-ALPRandomItem $Game $contested); RivalId = $rivalId }
                }
                elseif (-not $cond.contestedCountry) {
                    @{ CountryId = $null; RivalId = $rivalId }
                }
            }
        }
    }
}

function New-ALPCrisis {
    <#
    .SYNOPSIS
        Tries to start a random crisis for a power. Returns the crisis or $null.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][hashtable]$Power, [string]$TemplateId)
    $data = Get-ALPData
    $templates = [System.Collections.Generic.List[object]]::new()
    foreach ($t in $(if ($TemplateId) { @($data.CrisisById[$TemplateId]) } else { @($data.Crises) })) {
        if (-not $TemplateId) {
            if ($t.special) { continue }
            $duplicate = $false
            foreach ($a in $Game.ActiveCrises) { if ($a.PowerId -eq $Power.Id -and $a.TemplateId -eq $t.id) { $duplicate = $true } }
            if ($duplicate) { continue }
        }
        $templates.Add($t)
    }
    $t = $null; $bindings = @()
    while ($templates.Count -gt 0) {
        $totalWeight = 0.0
        foreach ($c in $templates) { $totalWeight += $(if ($c.weight) { [double]$c.weight } else { 1.0 }) }
        $roll = (Get-ALPRandom $Game) * $totalWeight
        $candidate = $templates[$templates.Count - 1]
        foreach ($c in $templates) {
            $roll -= $(if ($c.weight) { [double]$c.weight } else { 1.0 })
            if ($roll -le 0) { $candidate = $c; break }
        }
        $bindings = @(Get-ALPCrisisCandidates $Game $Power $candidate)
        if ($bindings.Count -gt 0) { $t = $candidate; break }
        [void]$templates.Remove($candidate)
    }
    if (-not $t) { return $null }
    $binding = Get-ALPRandomItem $Game $bindings
    $crisis = @{
        Id         = $Game.NextCrisisId
        TemplateId = $t.id
        PowerId    = $Power.Id
        CountryId  = $binding.CountryId
        RivalId    = $binding.RivalId
        StartDay   = $Game.Day
        Deadline   = $Game.Day + $(if ($t.deadlineDays) { [int]$t.deadlineDays } else { 14 })
    }
    $Game.NextCrisisId++
    $crisis.Title = Format-ALPCrisisText $t.title $Game $crisis
    $crisis.Text = Format-ALPCrisisText $t.text $Game $crisis
    $crisis
}

function Get-ALPCrisisOptions {
    <#
    .SYNOPSIS
        Describes the options of an active crisis, including odds when the power has crisis intelligence.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][hashtable]$Crisis)
    $template = (Get-ALPData).CrisisById[$Crisis.TemplateId]
    $power = $Game.Powers[$Crisis.PowerId]
    $showOdds = (Get-ALPMod $Game $power 'crisisIntel') -gt 0
    $default = Get-ALPCrisisDefaultIndex $template
    for ($i = 0; $i -lt $template.options.Count; $i++) {
        $o = $template.options[$i]
        $chance = $null
        if ($null -ne $o.chance) { $chance = Get-ALPCrisisOptionChance $Game $Crisis $o }
        [pscustomobject]@{
            Index       = $i
            Label       = $o.label
            Description = Format-ALPCrisisText ([string]$o.description) $Game $Crisis
            IsRisky     = ($null -ne $o.chance)
            Chance      = if ($showOdds) { $chance } else { $null }
            IsDefault   = ($i -eq $default)
        }
    }
}

function Get-ALPCrisisOptionChance {
    param([hashtable]$Game, [hashtable]$Crisis, $Option)
    $power = $Game.Powers[$Crisis.PowerId]
    $country = if ($Crisis.CountryId) { $Game.Countries[$Crisis.CountryId] } else { $null }
    if ($Option.contest) {
        Get-ALPContestChance $Game $power $Option.contest ([double]$Option.chance) $Crisis.RivalId $country
    }
    else { [ALPMath]::Clamp(([double]$Option.chance), 0.05, 0.95) }
}

function Invoke-ALPCrisisEffects {
    param([hashtable]$Game, [hashtable]$Crisis, $Effects)
    if (-not $Effects) { return }
    $power = $Game.Powers[$Crisis.PowerId]
    $country = if ($Crisis.CountryId) { $Game.Countries[$Crisis.CountryId] } else { $null }
    $rival = if ($Crisis.RivalId) { $Game.Powers[$Crisis.RivalId] } else { $null }
    foreach ($key in @($Effects.Keys)) {
        $v = $Effects[$key]
        switch ($key) {
            'approval' { $power.Approval = [ALPMath]::Clamp(($power.Approval + $v), 0, 100) }
            'stability' { $power.Stability = [ALPMath]::Clamp(($power.Stability + $v), 0, 100) }
            'elite' { $power.Elite = [ALPMath]::Clamp(($power.Elite + $v), 0, 100) }
            'readiness' { $power.Readiness = [ALPMath]::Clamp(($power.Readiness + $v), 0, 100) }
            'equipment' { if ($null -ne $power.Equipment) { $power.Equipment = [ALPMath]::Clamp(($power.Equipment + $v), 0, 100) } }
            'influencePoints' { $power.InfluencePoints = [ALPMath]::Clamp(($power.InfluencePoints + $v), 0, 250) }
            'treasuryPct' { $power.Treasury += $power.Gdp * [double]$v / 100 }
            'inflationTemp' { Add-ALPTemporaryModifier $Game $power.Id 'inflationTemp' ([double]$v) 365 $Crisis.Title }
            'growthTemp' { Add-ALPTemporaryModifier $Game $power.Id 'growth' ([double]$v) 365 $Crisis.Title }
            'tension' { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + $v), 0, 100) }
            'research' {
                if ($power.CurrentResearch) { $power.ResearchProgress += [double]$v } else { Add-ALPTechBonus $power ([double]$v / 400) }
            }
            'influence' { if ($country) { Add-ALPInfluence $country $power.Id $v } }
            'rivalInfluence' { if ($country -and $rival) { Add-ALPInfluence $country $rival.Id $v } }
            'rivalInfluencePoints' { if ($rival) { $rival.InfluencePoints = [ALPMath]::Clamp(($rival.InfluencePoints + $v), 0, 250) } }
            'countryStability' { if ($country) { $country.Stability = [ALPMath]::Clamp(($country.Stability + $v), 0, 100) } }
            'unrest' { if ($country) { $country.Unrest = [ALPMath]::Clamp(($country.Unrest + $v), 0, 100) } }
            'secede' { if ($v -and $country -and $country.Owner -eq $power.Id) { Invoke-ALPSecession $Game $power $country } }
            'coup' { if ($v) { Invoke-ALPGovernmentChange $Game $power 'was overthrown in a military coup'; $power.Elite = 60.0; $power.Stability = [ALPMath]::Clamp(($power.Stability - 10), 0, 100) } }
        }
    }
}

function Invoke-ALPSecession {
    param([hashtable]$Game, [hashtable]$Power, [hashtable]$Country)
    [void]$Power.Members.Remove($Country.Id)
    $Country.Owner = $null
    $Country.LocalBias = 0.0
    $Country.Stability = [ALPMath]::Clamp(($Country.Stability - 10), 0, 100)
    foreach ($k in @($Country.Influence.Keys)) { $Country.Influence[$k] = [double]$Country.Baseline[$k] }
    $Country.Influence[$Power.Id] = 25.0
    Update-ALPAlignment $Country
    $Power.Gdp = [Math]::Max(1, $Power.Gdp - $Country.Gdp)
    Add-ALPLog $Game "$($Country.Name) has declared independence from the $($Power.Name)." $(if ($Power.IsPlayer) { 'Critical' } else { 'Major' }) $Power.Id
}

function Resolve-ALPCrisis {
    <#
    .SYNOPSIS
        Resolves an active crisis with the chosen option index.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][int]$CrisisId, [Parameter(Mandatory)][int]$Option, [switch]$Expired)
    $crisis = $null
    foreach ($a in $Game.ActiveCrises) { if ($a.Id -eq $CrisisId) { $crisis = $a } }
    if (-not $crisis) { return [pscustomobject]@{ Success = $false; Message = 'Crisis not found.' } }
    $result = Resolve-ALPCrisisInstance $Game $crisis $Option -Expired:$Expired
    [void]$Game.ActiveCrises.Remove($crisis)
    $result
}

function Resolve-ALPCrisisInstance {
    param([hashtable]$Game, [hashtable]$Crisis, [int]$Option, [switch]$Expired)
    $template = (Get-ALPData).CrisisById[$Crisis.TemplateId]
    $Option = [Math]::Max(0, [Math]::Min($template.options.Count - 1, $Option))
    $o = $template.options[$Option]
    $power = $Game.Powers[$Crisis.PowerId]
    $outcome = 'done'
    if ($null -ne $o.chance) {
        $chance = Get-ALPCrisisOptionChance $Game $Crisis $o
        if ((Get-ALPRandom $Game) -lt $chance) { Invoke-ALPCrisisEffects $Game $Crisis $o.success; $outcome = 'succeeded' }
        else { Invoke-ALPCrisisEffects $Game $Crisis $o.failure; $outcome = 'failed' }
    }
    else { Invoke-ALPCrisisEffects $Game $Crisis $o.effects }
    if ($Crisis.TemplateId -eq 'ClientCoup' -and $outcome -eq 'failed' -and $Crisis.CountryId) {
        [void](Start-ALPConflict $Game $Crisis.CountryId 'Crisis')
    }

    $prefix = if ($Expired) { 'No decision was taken' } else { "Decision: $($o.label)" }
    $suffix = switch ($outcome) { 'succeeded' { ' - it worked.' } 'failed' { ' - it backfired.' } default { '.' } }
    $kind = if ($power.IsPlayer) { if ($outcome -eq 'failed') { 'Warning' } else { 'Action' } } else { 'Info' }
    $text = if ($power.IsPlayer) { "$($Crisis.Title): $prefix$suffix" } else { "$($power.ShortName) - $($Crisis.Title): $($o.label)$suffix" }
    if ($power.IsPlayer -or $template.scope -ne 'Domestic') { Add-ALPLog $Game $text $kind $power.Id }
    [pscustomobject]@{ Success = $true; Outcome = $outcome; Message = $text }
}

function Update-ALPCrises {
    <#
    .SYNOPSIS
        Expires overdue player crises and spawns new crises for all powers.
    #>
    param([hashtable]$Game)
    foreach ($crisis in @($Game.ActiveCrises)) {
        if ($Game.Day -ge $crisis.Deadline) {
            $template = (Get-ALPData).CrisisById[$crisis.TemplateId]
            [void](Resolve-ALPCrisis $Game $crisis.Id (Get-ALPCrisisDefaultIndex $template) -Expired)
        }
    }
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $power = $Game.Powers[$id]
        if ((Get-ALPRandom $Game) -ge $script:ALPCrisisDailyChance) { continue }
        if ($power.IsPlayer) {
            $open = @($Game.ActiveCrises | Where-Object { $_.PowerId -eq $id }).Count
            if ($open -ge $script:ALPMaxPlayerCrises) { continue }
            $crisis = New-ALPCrisis $Game $power
            if ($crisis) {
                $Game.ActiveCrises.Add($crisis)
                Add-ALPLog $Game "CRISIS: $($crisis.Title)" 'Crisis' $id
            }
        }
        else {
            $crisis = New-ALPCrisis $Game $power
            if ($crisis) {
                [void](Resolve-ALPCrisisInstance $Game $crisis (Select-ALPCrisisOption $Game $crisis))
            }
        }
        if ($Game.Over) { return }
    }
}

function Get-ALPCrisisOutcomeValue {
    param([hashtable]$Game, [hashtable]$Power, $Effects, [string]$Scope)
    if (-not $Effects) { return 0.0 }
    $risk = [double]$Power.Ai.risk
    $weights = @{
        approval = 1.0; stability = 1.3; elite = 0.8; readiness = 0.15; influencePoints = 0.4
        treasuryPct = 6.0; inflationTemp = -2.5; growthTemp = 5.0; research = 0.15; equipment = 0.3
        influence = 0.6 * [double]$Power.Ai.influence; rivalInfluence = -0.35; rivalInfluencePoints = -0.2
        countryStability = $(if ($Scope -eq 'Member') { 0.6 } else { 0.15 }); unrest = $(if ($Scope -eq 'Member') { -0.6 } else { -0.1 })
        tension = - (1.4 - $risk) * (1 + $Game.Tension / 50)
    }
    if ($Power.Approval -lt 40) { $weights.approval = 1.6 }
    if ($Power.Elite -lt 40) { $weights.elite = 1.6 }
    $value = 0.0
    foreach ($k in $Effects.Keys) {
        if ($k -eq 'secede') { if ($Effects[$k]) { $value -= 45 }; continue }
        if ($k -eq 'coup') { if ($Effects[$k]) { $value -= 80 }; continue }
        if ($weights.ContainsKey($k)) { $value += [double]$Effects[$k] * $weights[$k] }
    }
    $value
}

function Select-ALPCrisisOption {
    <#
    .SYNOPSIS
        Heuristic crisis choice used by AI powers and the player's adviser.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][hashtable]$Crisis, [switch]$NoNoise)
    $template = (Get-ALPData).CrisisById[$Crisis.TemplateId]
    $power = $Game.Powers[$Crisis.PowerId]
    $best = 0; $bestValue = [double]::MinValue
    for ($i = 0; $i -lt $template.options.Count; $i++) {
        $o = $template.options[$i]
        if ($o.effects -and $null -ne $o.effects.influencePoints -and $power.InfluencePoints + [double]$o.effects.influencePoints -lt 0) { continue }
        if ($null -ne $o.chance) {
            $p = Get-ALPCrisisOptionChance $Game $Crisis $o
            $value = $p * (Get-ALPCrisisOutcomeValue $Game $power $o.success $template.scope) + (1 - $p) * (Get-ALPCrisisOutcomeValue $Game $power $o.failure $template.scope)
            $value += ([double]$power.Ai.risk - 0.5) * 4
        }
        else { $value = Get-ALPCrisisOutcomeValue $Game $power $o.effects $template.scope }
        if (-not $NoNoise) { $value += ((Get-ALPRandom $Game) - 0.5) * 3 }
        if ($value -gt $bestValue) { $bestValue = $value; $best = $i }
    }
    $best
}
