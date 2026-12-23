$script:ALPActions = [ordered]@{
    Aid              = @{ Name = 'Economic aid'; Category = 'Diplomatic'; Target = 'Country'; IP = 3; Cooldown = 30; Description = 'Grant money for development and budget support. Raises influence and local stability.' }
    Cultural         = @{ Name = 'Cultural and media outreach'; Category = 'Diplomatic'; Target = 'Country'; IP = 2; Cooldown = 20; Description = 'Scholarships, broadcasts and exchanges build long-term influence cheaply.' }
    Trade            = @{ Name = 'Trade agreement'; Category = 'Diplomatic'; Target = 'Country'; IP = 8; Cooldown = 180; MinInfluence = 25; Description = 'Opens markets for both sides. Adds a lasting growth bonus.' }
    Advisors         = @{ Name = 'Military advisers'; Category = 'Diplomatic'; Target = 'Country'; IP = 5; Cooldown = 60; MinInfluence = 30; Description = 'Train local forces. Raises influence and stability but increases tension.' }
    Covert           = @{ Name = 'Covert operation'; Category = 'Diplomatic'; Target = 'Country'; IP = 6; Cooldown = 45; Description = 'Fund parties, media and officials. Success damages the leading rival; exposure is costly.' }
    Sanction         = @{ Name = 'Targeted sanctions'; Category = 'Diplomatic'; Target = 'Country'; IP = 4; Cooldown = 60; Description = 'Pressure a hostile government. Destabilises it and weakens its patron.' }
    Intervene        = @{ Name = 'Military intervention'; Category = 'Military'; Target = 'Country'; IP = 15; Cooldown = 180; MinInfluenceOrUnrest = $true; Description = 'Send forces to decide an unstable country. High reward, high tension and domestic risk.' }
    Invest           = @{ Name = 'Regional investment'; Category = 'Domestic'; Target = 'Member'; IP = 2; Cooldown = 90; Description = 'Fund infrastructure and jobs in a member state to reduce unrest.' }
    Autonomy         = @{ Name = 'Grant autonomy'; Category = 'Domestic'; Target = 'Member'; IP = 6; Cooldown = 180; Description = 'Devolve powers to a restless member. Cuts unrest but angers the establishment.' }
    Garrison         = @{ Name = 'Reinforce security'; Category = 'Domestic'; Target = 'Member'; IP = 3; Cooldown = 60; Description = 'Deploy security forces. Quickly raises local stability but deepens resentment.' }
    Summit           = @{ Name = 'Summit meeting'; Category = 'Diplomatic'; Target = 'Power'; IP = 10; Cooldown = 120; Description = 'Meet a rival leader to reduce global tension.' }
    ArmsControl      = @{ Name = 'Arms-control treaty'; Category = 'Diplomatic'; Target = 'Power'; IP = 18; Cooldown = 365; Description = 'Propose limits on weapons. Large tension reduction if accepted.' }
    PowerSanctions   = @{ Name = 'Economic sanctions'; Category = 'Economic'; Target = 'Power'; IP = 8; Cooldown = 180; Description = 'Restrict trade with a rival power. Slows its growth, costs you a little and raises tension.' }
    Espionage        = @{ Name = 'Technology espionage'; Category = 'Scientific'; Target = 'Power'; IP = 6; Cooldown = 90; Description = 'Steal research from a rival. Exposure raises tension.' }
    Stimulus         = @{ Name = 'Fiscal stimulus'; Category = 'Economic'; Target = 'Self'; IP = 0; Cooldown = 365; Description = 'Spend 1.5% of GDP for a year of faster growth and some inflation.' }
    MoneyPrinting    = @{ Name = 'Monetary expansion'; Category = 'Economic'; Target = 'Self'; IP = 0; Cooldown = 180; Description = 'Create money worth 2% of GDP. Fast cash, lasting inflation.' }
    Infrastructure   = @{ Name = 'Infrastructure programme'; Category = 'Economic'; Target = 'Self'; IP = 2; Cooldown = 730; Description = 'Spend 2.5% of GDP for three years of higher growth.' }
    Privatisation    = @{ Name = 'Privatise state assets'; Category = 'Economic'; Target = 'Self'; IP = 4; Cooldown = 365; Description = 'Raise 1.5% of GDP. Popular with elites, unpopular with workers.' }
    Exercise         = @{ Name = 'Large military exercise'; Category = 'Military'; Target = 'Self'; IP = 2; Cooldown = 60; Description = 'Improve readiness and signal resolve. Raises tension.' }
    Procurement      = @{ Name = 'Emergency procurement'; Category = 'Military'; Target = 'Self'; IP = 0; Cooldown = 120; Description = 'Spend 0.6% of GDP to increase military strength immediately.' }
    NuclearModernise = @{ Name = 'Modernise nuclear forces'; Category = 'Military'; Target = 'Self'; IP = 4; Cooldown = 365; RequiresNuclear = $true; Description = 'Spend 0.8% of GDP to strengthen deterrence permanently. Alarms rivals.' }
    ArmsSale         = @{ Name = 'Arms sale'; Category = 'Military'; Target = 'Country'; IP = 4; Cooldown = 120; MinInfluence = 20; Description = 'Sell weapons to a friendly government. Earns money and influence, slightly raises tension.' }
    FundOpposition   = @{ Name = 'Fund the opposition'; Category = 'Diplomatic'; Target = 'Country'; IP = 7; Cooldown = 90; Description = 'Back opposition movements in a country aligned with a rival. Raises unrest and erodes the rival; exposure is embarrassing.' }
    Peacekeeping     = @{ Name = 'Peacekeeping mission'; Category = 'Military'; Target = 'Country'; IP = 10; Cooldown = 180; MinUnrest = 40; Description = 'Send a stabilisation force to a troubled country. Calms unrest, builds goodwill and lowers tension, but ties down troops.' }
    Propaganda       = @{ Name = 'National media campaign'; Category = 'Domestic'; Target = 'Self'; IP = 6; Cooldown = 120; Description = 'Saturate the airwaves with the government''s message. Approval rises for six months.' }
    Lobbying         = @{ Name = 'Court the establishment'; Category = 'Domestic'; Target = 'Self'; IP = 8; Cooldown = 120; Description = 'Honours, contracts and quiet dinners for generals, officials and business leaders.' }
    SpaceProgramme   = @{ Name = 'Space spectacular'; Category = 'Scientific'; Target = 'Self'; IP = 12; Cooldown = 365; Description = 'Spend 0.3% of GDP on a prestige mission. Boosts research, approval and influence income for a year.' }
    ScienceExchange  = @{ Name = 'Scientific exchange'; Category = 'Scientific'; Target = 'Power'; IP = 6; Cooldown = 180; Description = 'Joint research programme with another power. Both sides gain research; eases tension.' }
}

function Get-ALPActionDefinitions {
    [CmdletBinding()]
    param([string]$Target)
    foreach ($id in $script:ALPActions.Keys) {
        $a = $script:ALPActions[$id]
        if ($Target -and $a.Target -ne $Target) { continue }
        [pscustomobject]@{ Id = $id; Name = $a.Name; Category = $a.Category; Target = $a.Target; InfluencePoints = $a.IP; Cooldown = $a.Cooldown; Description = $a.Description }
    }
}

function Get-ALPActionPreview {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Game,
        [Parameter(Mandatory)][string]$PowerId,
        [Parameter(Mandatory)][string]$Action,
        [string]$Target
    )
    $power = $Game.Powers[$PowerId]
    if ($null -eq $power) { throw "Unknown power '$PowerId'." }
    $reason = Test-ALPAction $Game $power $Action $Target
    $definition = $script:ALPActions[$Action]
    if (-not $definition) {
        return [pscustomobject]@{ Allowed = $false; Reason = "Unknown action $Action."; InfluenceCost = 0; Cooldown = 0 }
    }
    [pscustomobject]@{
        Id = $Action
        Name = $definition.Name
        Category = $definition.Category
        Allowed = $null -eq $reason
        Reason = $reason
        InfluenceCost = [int]$definition.IP
        InfluenceAfter = [Math]::Max(0, [double]$power.InfluencePoints - [int]$definition.IP)
        Cooldown = [int]$definition.Cooldown
        Target = $Target
        Description = $definition.Description
    }
}

function Test-ALPAction {
    <#
    .SYNOPSIS
        Returns $null when an action is allowed, otherwise the reason it is not.
    #>
    param([hashtable]$Game, [hashtable]$Power, [string]$Action, [string]$Target)
    $def = $script:ALPActions[$Action]
    if (-not $def) { return "Unknown action $Action." }
    if ($Game.Over) { return 'The game is over.' }
    if ($Power.InfluencePoints -lt $def.IP) { return "Needs $($def.IP) influence points." }
    $key = "$Action|$Target"
    if ($Power.Cooldowns[$key] -and [int]$Power.Cooldowns[$key] -gt $Game.Day) { return "Available again in $([int]$Power.Cooldowns[$key] - $Game.Day) days." }
    switch ($def.Target) {
        'Country' {
            $c = $Game.Countries[$Target]
            if (-not $c) { return 'Select a country.' }
            if ($c.Owner) { return 'Only independent countries can be targeted.' }
            $inf = [double]$c.Influence[$Power.Id]
            if ($def.MinInfluence -and $inf -lt $def.MinInfluence) { return "Needs $($def.MinInfluence) influence in $($c.Name)." }
            if ($def.MinInfluenceOrUnrest -and $inf -lt 40 -and $c.Unrest -lt 50) { return 'Needs 40 influence or unrest above 50.' }
            if ($def.MinUnrest -and $c.Unrest -lt $def.MinUnrest) { return "Only for countries with unrest above $($def.MinUnrest)." }
            if ($Action -eq 'FundOpposition' -and (-not $c.AlignedTo -or $c.AlignedTo -eq $Power.Id)) { return 'Only for countries aligned with another power.' }
            if ($Action -eq 'Trade' -and $Power.TradeLinks -contains $Target) { return 'A trade agreement already exists.' }
        }
        'Member' {
            $c = $Game.Countries[$Target]
            if (-not $c -or $c.Owner -ne $Power.Id) { return 'Select one of your member states.' }
        }
        'Power' {
            if (-not $Game.Powers.ContainsKey($Target) -or $Target -eq $Power.Id) { return 'Select a rival power.' }
        }
    }
    if ($def.RequiresNuclear -and -not $Power.Nuclear) { return 'Requires nuclear weapons.' }
    $null
}

function Get-ALPContestChance {
    param([hashtable]$Game, [hashtable]$Power, [string]$Contest, [double]$Base, [string]$RivalId, [hashtable]$Country)
    $chance = $Base
    switch ($Contest) {
        'military' {
            $mine = Get-ALPEffectiveStrength $Game $Power
            $theirs = if ($RivalId) { Get-ALPEffectiveStrength $Game $Game.Powers[$RivalId] } else { $mine }
            $chance += ($mine / ($mine + $theirs) - 0.5) * 0.8 + (4 - $Power.Alert) * 0.04
        }
        'covert' {
            $chance += (Get-ALPMod $Game $Power 'covert')
            if ($RivalId) { $chance -= (Get-ALPMod $Game $Game.Powers[$RivalId] 'covertDefence') }
            if ($Power.Traits -contains 'IntelligenceService') { $chance += 0.1 }
        }
        'stability' { $chance += ($Power.Stability - 50) / 100 }
        'approval' { $chance += ($Power.Approval - 50) / 80 }
        'elite' { $chance += ($Power.Elite - 40) / 100 }
        'influence' { if ($Country) { $chance += ([double]$Country.Influence[$Power.Id] - 40) / 120 } }
    }
    [ALPMath]::Clamp($chance, 0.05, 0.95)
}

function Invoke-ALPAction {
    <#
    .SYNOPSIS
        Executes a one-off decision for a power.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Game,
        [Parameter(Mandatory)][string]$PowerId,
        [Parameter(Mandatory)][string]$Action,
        [string]$Target
    )
    $power = $Game.Powers[$PowerId]
    $reason = Test-ALPAction $Game $power $Action $Target
    if ($reason) { return [pscustomobject]@{ Success = $false; Message = $reason } }

    $def = $script:ALPActions[$Action]
    $power.InfluencePoints -= $def.IP
    $power.Cooldowns["$Action|$Target"] = $Game.Day + $def.Cooldown
    $gdp = $power.Gdp
    $country = if ($Target) { $Game.Countries[$Target] } else { $null }
    $rival = if ($Target -and $Game.Powers.ContainsKey($Target)) { $Game.Powers[$Target] } else { $null }
    $succeeded = $true
    $message = ''

    switch ($Action) {
        'Aid' {
            $cost = [Math]::Max(2, $country.Gdp * 0.02)
            $power.Treasury -= $cost
            Add-ALPInfluence $country $PowerId 8
            $country.Stability = [ALPMath]::Clamp(($country.Stability + 3), 0, 100)
            $message = "Aid worth `$$([Math]::Round($cost, 1))bn sent to $($country.Name)."
        }
        'Cultural' {
            $power.Treasury -= 0.5
            Add-ALPInfluence $country $PowerId 3.5
            $message = "Cultural programmes launched in $($country.Name)."
        }
        'Trade' {
            $power.TradeLinks.Add($Target)
            Add-ALPInfluence $country $PowerId 6
            $message = "Trade agreement signed with $($country.Name)."
        }
        'Advisors' {
            $power.Readiness = [ALPMath]::Clamp(($power.Readiness - 2), 0, 100)
            Add-ALPInfluence $country $PowerId 7
            $country.Stability = [ALPMath]::Clamp(($country.Stability + 6), 0, 100)
            $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 8), 0, 100)
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 1), 0, 100)
            $message = "Military advisers deployed to $($country.Name)."
        }
        'Covert' {
            $power.Treasury -= 1
            $rivalId = Get-ALPTopRivalInCountry $country $PowerId
            $chance = Get-ALPContestChance $Game $power 'covert' 0.55 $rivalId $country
            if ((Get-ALPRandom $Game) -lt $chance) {
                Add-ALPInfluence $country $PowerId 12
                if ($rivalId) { Add-ALPInfluence $country $rivalId -9 }
                $message = "Covert operation in $($country.Name) succeeded."
            }
            else {
                $succeeded = $false
                Add-ALPInfluence $country $PowerId -7
                $power.Approval = [ALPMath]::Clamp(($power.Approval - 3), 0, 100)
                $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 2), 0, 100)
                $message = "Covert operation in $($country.Name) was exposed."
            }
        }
        'Sanction' {
            $rivalId = Get-ALPTopRivalInCountry $country $PowerId
            Add-ALPInfluence $country $PowerId -6
            if ($rivalId) { Add-ALPInfluence $country $rivalId -5 }
            $country.Stability = [ALPMath]::Clamp(($country.Stability - 5), 0, 100)
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 1), 0, 100)
            $message = "Sanctions imposed on $($country.Name)."
        }
        'Intervene' {
            $cost = [Math]::Max(10, $gdp * 0.004)
            $power.Treasury -= $cost
            $power.Readiness = [ALPMath]::Clamp(($power.Readiness - 15), 0, 100)
            $rivalId = Get-ALPTopRivalInCountry $country $PowerId
            $contestRival = if ($rivalId -and [double]$country.Influence[$rivalId] -ge 35) { $rivalId } else { $null }
            $chance = Get-ALPContestChance $Game $power 'military' 0.6 $contestRival $country
            if (-not $contestRival) { $chance = [ALPMath]::Clamp(($chance + 0.15), 0.05, 0.95) }
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + $(if ($contestRival -and $Game.Powers[$contestRival].Nuclear) { 12 } else { 7 })), 0, 100)
            if ($power.Government -eq 'Democracy') { $power.Approval = [ALPMath]::Clamp(($power.Approval - 3), 0, 100) }
            if ((Get-ALPRandom $Game) -lt $chance) {
                foreach ($k in @($country.Influence.Keys)) { if ($k -ne $PowerId) { Add-ALPInfluence $country $k -15 } }
                Add-ALPInfluence $country $PowerId 30
                $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 20), 0, 100)
                $country.Stability = [ALPMath]::Clamp(($country.Stability + 10), 0, 100)
                $message = "Intervention in $($country.Name) succeeded."
            }
            else {
                $succeeded = $false
                Add-ALPInfluence $country $PowerId -10
                $power.Approval = [ALPMath]::Clamp(($power.Approval - 8), 0, 100)
                $power.Elite = [ALPMath]::Clamp(($power.Elite - 4), 0, 100)
                $message = "Intervention in $($country.Name) became a costly quagmire."
            }
        }
        'Invest' {
            $cost = [Math]::Max(2, $country.Gdp * 0.03)
            $power.Treasury -= $cost
            $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 10), 0, 100)
            $country.LocalBias += 2
            $message = "Investment programme launched in $($country.Name)."
        }
        'Autonomy' {
            $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 22), 0, 100)
            $country.LocalBias += 4
            $power.Elite = [ALPMath]::Clamp(($power.Elite - 4), 0, 100)
            $message = "$($country.Name) has been granted wider autonomy."
        }
        'Garrison' {
            $country.Stability = [ALPMath]::Clamp(($country.Stability + 10), 0, 100)
            $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 6), 0, 100)
            $country.LocalBias -= 2
            $power.Approval = [ALPMath]::Clamp(($power.Approval - 1), 0, 100)
            $message = "Security forces reinforced in $($country.Name)."
        }
        'Summit' {
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension - 8), 0, 100)
            $power.Approval = [ALPMath]::Clamp(($power.Approval + 1), 0, 100)
            $message = "Summit held with $($rival.ShortName)."
        }
        'ArmsControl' {
            $chance = [ALPMath]::Clamp((0.6 - [double]$rival.Ai.risk * 0.3 + $Game.Tension / 200), 0.1, 0.9)
            if ((Get-ALPRandom $Game) -lt $chance) {
                $Game.Tension = [ALPMath]::Clamp(($Game.Tension - 14), 0, 100)
                $power.InfluencePoints += 4
                $rival.Budget.Military = [ALPMath]::Clamp(($rival.Budget.Military - 1), 3, 60)
                $message = "$($rival.ShortName) signed an arms-control treaty."
            }
            else {
                $succeeded = $false
                $power.Approval = [ALPMath]::Clamp(($power.Approval - 1), 0, 100)
                $message = "$($rival.ShortName) rejected the arms-control proposal."
            }
        }
        'PowerSanctions' {
            Add-ALPTemporaryModifier $Game $Target 'growth' -0.6 180 "Sanctions by $($power.ShortName)"
            Add-ALPTemporaryModifier $Game $PowerId 'growth' -0.12 180 "Sanctions on $($rival.ShortName)"
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 4), 0, 100)
            $message = "Economic sanctions imposed on $($rival.ShortName)."
        }
        'Espionage' {
            $chance = Get-ALPContestChance $Game $power 'covert' 0.5 $Target $null
            if ((Get-ALPRandom $Game) -lt $chance) {
                $power.ResearchProgress += 22
                if (-not $power.CurrentResearch) { Add-ALPTechBonus $power 0.05 }
                $message = "Agents stole research from $($rival.ShortName)."
            }
            else {
                $succeeded = $false
                $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 3), 0, 100)
                $power.Approval = [ALPMath]::Clamp(($power.Approval - 2), 0, 100)
                $message = "Espionage against $($rival.ShortName) was exposed."
            }
        }
        'Stimulus' {
            $power.Treasury -= $gdp * 0.015
            Add-ALPTemporaryModifier $Game $PowerId 'growth' 0.9 365 'Fiscal stimulus'
            Add-ALPTemporaryModifier $Game $PowerId 'inflationTemp' 0.6 365 'Fiscal stimulus'
            Add-ALPTemporaryModifier $Game $PowerId 'approval' 2 365 'Fiscal stimulus'
            $message = 'Fiscal stimulus approved.'
        }
        'MoneyPrinting' {
            $power.Treasury += $gdp * 0.02
            Add-ALPTemporaryModifier $Game $PowerId 'inflationTemp' 2.5 365 'Monetary expansion'
            $power.Elite = [ALPMath]::Clamp(($power.Elite - 2), 0, 100)
            $message = 'The central bank expanded the money supply.'
        }
        'Infrastructure' {
            $power.Treasury -= $gdp * 0.025
            Add-ALPTemporaryModifier $Game $PowerId 'growth' 0.45 1095 'Infrastructure programme'
            Add-ALPTemporaryModifier $Game $PowerId 'unemployment' -0.6 1095 'Infrastructure programme'
            $message = 'National infrastructure programme launched.'
        }
        'Privatisation' {
            $power.Treasury += $gdp * 0.015
            $power.Elite = [ALPMath]::Clamp(($power.Elite + 4), 0, 100)
            $power.Approval = [ALPMath]::Clamp(($power.Approval - 3), 0, 100)
            $message = 'State assets sold to private investors.'
        }
        'Exercise' {
            $power.Treasury -= $gdp * 0.0005
            $power.Readiness = [ALPMath]::Clamp(($power.Readiness + 12), 0, 100)
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 3), 0, 100)
            $message = 'Large-scale military exercises held.'
        }
        'Procurement' {
            $power.Treasury -= $gdp * 0.006
            $power.Strength *= 1.04
            $message = 'Emergency arms procurement completed.'
        }
        'NuclearModernise' {
            $power.Treasury -= $gdp * 0.008
            Add-ALPTemporaryModifier $Game $PowerId 'deterrence' 0.05 36500 'Nuclear modernisation'
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 5), 0, 100)
            $message = 'Strategic nuclear forces modernised.'
        }
        'ArmsSale' {
            $income = [Math]::Max(1, $country.Gdp * 0.01)
            $power.Treasury += $income
            Add-ALPInfluence $country $PowerId 5
            $country.Stability = [ALPMath]::Clamp(($country.Stability + 2), 0, 100)
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 0.5), 0, 100)
            $message = "Arms deal worth `$$([Math]::Round($income, 1))bn signed with $($country.Name)."
        }
        'FundOpposition' {
            $power.Treasury -= 0.5
            $patron = $country.AlignedTo
            $chance = Get-ALPContestChance $Game $power 'covert' 0.6 $patron $country
            if ((Get-ALPRandom $Game) -lt $chance) {
                $country.Unrest = [ALPMath]::Clamp(($country.Unrest + 12), 0, 100)
                $country.Stability = [ALPMath]::Clamp(($country.Stability - 6), 0, 100)
                Add-ALPInfluence $country $patron -8
                Add-ALPInfluence $country $PowerId 3
                $message = "Opposition groups in $($country.Name) are gaining ground."
            }
            else {
                $succeeded = $false
                Add-ALPInfluence $country $PowerId -6
                $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 2), 0, 100)
                $power.Approval = [ALPMath]::Clamp(($power.Approval - 2), 0, 100)
                $message = "Funding of the opposition in $($country.Name) was exposed."
            }
        }
        'Peacekeeping' {
            $power.Treasury -= [Math]::Max(2, $gdp * 0.001)
            $power.Readiness = [ALPMath]::Clamp(($power.Readiness - 6), 0, 100)
            $country.Unrest = [ALPMath]::Clamp(($country.Unrest - 18), 0, 100)
            $country.Stability = [ALPMath]::Clamp(($country.Stability + 8), 0, 100)
            Add-ALPInfluence $country $PowerId 6
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension - 2), 0, 100)
            $message = "Peacekeepers deployed to $($country.Name)."
        }
        'Propaganda' {
            $power.Treasury -= $gdp * 0.0005
            Add-ALPTemporaryModifier $Game $PowerId 'approval' 4 180 'Media campaign'
            $power.Approval = [ALPMath]::Clamp(($power.Approval + 2), 0, 100)
            $message = 'A national media campaign is under way.'
        }
        'Lobbying' {
            $power.Treasury -= $gdp * 0.0005
            $power.Elite = [ALPMath]::Clamp(($power.Elite + 6), 0, 100)
            Add-ALPTemporaryModifier $Game $PowerId 'elite' 3 180 'Courting the establishment'
            $message = 'The establishment has been courted with honours and contracts.'
        }
        'SpaceProgramme' {
            $power.Treasury -= $gdp * 0.003
            $power.ResearchProgress += 20
            if (-not $power.CurrentResearch) { Add-ALPTechBonus $power 0.05 }
            $power.Approval = [ALPMath]::Clamp(($power.Approval + 3), 0, 100)
            Add-ALPTemporaryModifier $Game $PowerId 'influenceIncome' 0.15 365 'Space spectacular'
            Add-ALPTemporaryModifier $Game $PowerId 'research' 0.1 365 'Space spectacular'
            $message = 'A spectacular space mission captures the world''s attention.'
        }
        'ScienceExchange' {
            foreach ($q in @($power, $rival)) {
                if ($q.CurrentResearch) { $q.ResearchProgress += 12 } else { Add-ALPTechBonus $q 0.03 }
            }
            $Game.Tension = [ALPMath]::Clamp(($Game.Tension - 2), 0, 100)
            $message = "Joint research programme agreed with $($rival.ShortName)."
        }
    }

    $kind = if ($power.IsPlayer) { if ($succeeded) { 'Action' } else { 'Warning' } } else { 'Info' }
    Add-ALPLog $Game "$($power.ShortName): $message" $kind $PowerId
    [pscustomobject]@{ Success = $succeeded; Message = $message }
}

function Set-ALPBudget {
    <#
    .SYNOPSIS
        Sets budget allocation percentages; values are normalised to total 100.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][hashtable]$Budget)
    $total = 0.0
    foreach ($k in $script:ALPBudgetKeys) { $total += [Math]::Max(1, [double]$Budget[$k]) }
    $power = $Game.Powers[$PowerId]
    foreach ($k in $script:ALPBudgetKeys) { $power.Budget[$k] = [Math]::Round([Math]::Max(1, [double]$Budget[$k]) / $total * 100, 1) }
}

function Set-ALPFiscalPolicy {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [double]$TaxRate, [double]$SpendRate)
    $power = $Game.Powers[$PowerId]
    if ($PSBoundParameters.ContainsKey('TaxRate')) { $power.TaxRate = [ALPMath]::Clamp($TaxRate, 0.1, 0.6) }
    if ($PSBoundParameters.ContainsKey('SpendRate')) { $power.SpendRate = [ALPMath]::Clamp($SpendRate, 0.12, 0.65) }
}

function Set-ALPPolicy {
    <#
    .SYNOPSIS
        Enacts or repeals an ongoing national policy.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$PolicyId, [bool]$Enabled = $true)
    $data = Get-ALPData
    $power = $Game.Powers[$PowerId]
    $policy = $data.PolicyById[$PolicyId]
    if (-not $policy) { return [pscustomobject]@{ Success = $false; Message = "Unknown policy $PolicyId." } }
    if (-not $Enabled) {
        if ($power.ActivePolicies.Remove($PolicyId)) {
            $power.Cooldowns["Policy|$PolicyId"] = $Game.Day + 60
            Update-ALPPowerModifiers $Game $power
            Add-ALPLog $Game "$($power.ShortName) repealed $($policy.name)." $(if ($power.IsPlayer) { 'Action' } else { 'Info' }) $PowerId
            return [pscustomobject]@{ Success = $true; Message = "$($policy.name) repealed." }
        }
        return [pscustomobject]@{ Success = $false; Message = 'Policy is not active.' }
    }
    if ($power.ActivePolicies -contains $PolicyId) { return [pscustomobject]@{ Success = $false; Message = 'Policy is already active.' } }
    if ($power.Cooldowns["Policy|$PolicyId"] -and [int]$power.Cooldowns["Policy|$PolicyId"] -gt $Game.Day) { return [pscustomobject]@{ Success = $false; Message = 'Recently repealed; try again later.' } }
    foreach ($pair in $data.PolicyExclusions) {
        if ($pair -contains $PolicyId) {
            $other = @($pair | Where-Object { $_ -ne $PolicyId })[0]
            if ($power.ActivePolicies -contains $other) { return [pscustomobject]@{ Success = $false; Message = "Conflicts with $($data.PolicyById[$other].name)." } }
        }
    }
    $cost = [double]$policy.enactCost.influencePoints
    if ($power.InfluencePoints -lt $cost) { return [pscustomobject]@{ Success = $false; Message = "Needs $cost influence points." } }
    $power.InfluencePoints -= $cost
    $power.ActivePolicies.Add($PolicyId)
    Update-ALPPowerModifiers $Game $power
    Add-ALPLog $Game "$($power.ShortName) enacted $($policy.name)." $(if ($power.IsPlayer) { 'Action' } else { 'Info' }) $PowerId
    [pscustomobject]@{ Success = $true; Message = "$($policy.name) enacted." }
}

function Get-ALPAvailableResearch {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId)
    $power = $Game.Powers[$PowerId]
    foreach ($r in (Get-ALPData).Research) {
        if ($power.CompletedResearch -contains $r.id) { continue }
        $missing = @($r.requires | Where-Object { $power.CompletedResearch -notcontains $_ })
        if ($missing.Count -eq 0) { $r }
    }
}

function Start-ALPResearch {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$ProjectId)
    $power = $Game.Powers[$PowerId]
    $available = @(Get-ALPAvailableResearch $Game $PowerId | ForEach-Object { $_.id })
    if ($available -notcontains $ProjectId) { return [pscustomobject]@{ Success = $false; Message = 'Project is not available.' } }
    if ($power.CurrentResearch -and $power.CurrentResearch -ne $ProjectId) {
        $power.ResearchProgress *= 0.5
    }
    $power.CurrentResearch = $ProjectId
    $name = (Get-ALPData).ResearchById[$ProjectId].name
    if ($power.IsPlayer) { Add-ALPLog $Game "Research directed to $name." 'Action' $PowerId }
    [pscustomobject]@{ Success = $true; Message = "Researching $name." }
}

function Set-ALPMilitaryPosture {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [ValidateSet('Defensive', 'Deterrent', 'Forward')][string]$Posture, [ValidateRange(1, 5)][int]$Alert)
    $power = $Game.Powers[$PowerId]
    $changes = @()
    if ($Posture -and $Posture -ne $power.Posture) { $power.Posture = $Posture; $changes += "posture $Posture" }
    if ($PSBoundParameters.ContainsKey('Alert') -and $Alert -ne $power.Alert) {
        if ($Alert -lt $power.Alert -and $power.Nuclear) { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + ($power.Alert - $Alert) * 3), 0, 100) }
        $power.Alert = $Alert
        $changes += "alert level $Alert"
    }
    if ($changes) {
        Add-ALPLog $Game "$($power.ShortName) set $($changes -join ' and ')." $(if ($power.IsPlayer) { 'Action' } else { 'Info' }) $PowerId
    }
}
