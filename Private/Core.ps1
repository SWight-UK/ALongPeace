if (-not ('ALPMath' -as [type])) {
    # PowerShell function calls are expensive; the simulation's hottest helpers are compiled once.
    Add-Type -TypeDefinition @'
public static class ALPMath
{
    public static double Clamp(double value, double min, double max)
    {
        return value < min ? min : (value > max ? max : value);
    }

    public static long NextState(long state)
    {
        return (state * 48271L) % 2147483647L;
    }
}
'@
}

$script:ALPDataRoot = Join-Path (Split-Path $PSScriptRoot -Parent) 'Data'
$script:ALPDataCache = $null
$script:ALPBudgetKeys = @('Economy', 'Welfare', 'Science', 'Military', 'Security', 'Influence')
$script:ALPPostures = @{ Defensive = 45; Deterrent = 60; Forward = 75 }

function Get-ALPData {
    [CmdletBinding()]
    param([switch]$Force)
    if ($script:ALPDataCache -and -not $Force) { return $script:ALPDataCache }

    $read = { param($name) Get-Content -LiteralPath (Join-Path $script:ALPDataRoot $name) -Raw | ConvertFrom-Json -AsHashtable }
    $powers = (& $read 'powers.json').powers
    $world = & $read 'world-countries.json'
    $policies = & $read 'policies.json'
    $research = (& $read 'research.json').projects
    $crises = (& $read 'crises.json').crises

    $data = @{
        Powers           = $powers
        PowerById        = @{}
        Scenario         = & $read 'scenario.json'
        World            = $world.countries
        WorldMeta        = $world.meta
        WorldById        = @{}
        Policies         = $policies.policies
        PolicyById       = @{}
        PolicyExclusions = $policies.exclusions
        Research         = $research
        ResearchById     = @{}
        Crises           = $crises
        CrisisById       = @{}
    }
    foreach ($p in $powers) { $data.PowerById[$p.id] = $p }
    foreach ($c in $world.countries) { $data.WorldById[$c.id] = $c }
    foreach ($p in $policies.policies) { $data.PolicyById[$p.id] = $p }
    foreach ($r in $research) { $data.ResearchById[$r.id] = $r }
    foreach ($c in $crises) { $data.CrisisById[$c.id] = $c }
    $script:ALPDataCache = $data
    $data
}

function Get-ALPClamp {
    param([double]$Value, [double]$Min = 0, [double]$Max = 100)
    [Math]::Max($Min, [Math]::Min($Max, $Value))
}

function Get-ALPRandom {
    # Park-Miller minimal standard generator; state is stored in the save game for reproducibility.
    param([Parameter(Mandatory)][hashtable]$Game)
    $Game.Rng = [ALPMath]::NextState([long]$Game.Rng)
    ([double]$Game.Rng - 1.0) / 2147483646.0
}

function Get-ALPRandomItem {
    param([hashtable]$Game, [object[]]$Items)
    if (-not $Items -or $Items.Count -eq 0) { return $null }
    $Items[[Math]::Min($Items.Count - 1, [int][Math]::Floor((Get-ALPRandom $Game) * $Items.Count))]
}

function Get-ALPDate {
    param([Parameter(Mandatory)][hashtable]$Game)
    ([datetime]::ParseExact($Game.StartDate, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)).AddDays($Game.Day)
}

function Add-ALPLog {
    param([hashtable]$Game, [string]$Text, [string]$Kind = 'Info', [string]$PowerId)
    $entry = @{ Day = $Game.Day; Date = (Get-ALPDate $Game).ToString('yyyy-MM-dd'); Text = $Text; Kind = $Kind; PowerId = $PowerId }
    $Game.Log.Add($entry)
    while ($Game.Log.Count -gt 400) { $Game.Log.RemoveAt(0) }
}

function ConvertTo-ALPList {
    param($Value)
    $list = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $Value) { foreach ($item in @($Value)) { $list.Add($item) } }
    , $list
}

function Get-ALPPlayer {
    param([Parameter(Mandatory)][hashtable]$Game)
    $Game.Powers[$Game.PlayerId]
}

function Get-ALPRivals {
    param([hashtable]$Game, [string]$PowerId)
    $data = Get-ALPData
    $rivals = foreach ($pair in $data.Scenario.rivalries) {
        if ($pair[0] -eq $PowerId) { $pair[1] } elseif ($pair[1] -eq $PowerId) { $pair[0] }
    }
    @($rivals | Where-Object { $Game.Powers.ContainsKey($_) })
}

function Get-ALPEffectsWithTraits {
    param([hashtable]$Definition, [hashtable]$Power)
    $effects = @{}
    foreach ($k in $Definition.effects.Keys) { $effects[$k] = [double]$Definition.effects[$k] }
    if ($Definition.traitEffects) {
        foreach ($trait in $Definition.traitEffects.Keys) {
            if ($Power.Traits -contains $trait) {
                foreach ($k in $Definition.traitEffects[$trait].Keys) {
                    $effects[$k] = [double]$effects[$k] + [double]$Definition.traitEffects[$trait][$k]
                }
            }
        }
    }
    $effects
}

function Update-ALPPowerModifiers {
    param([hashtable]$Game, [hashtable]$Power)
    $data = Get-ALPData
    $mods = @{}
    $add = {
        param($effects)
        foreach ($k in $effects.Keys) {
            if ($k -eq 'tech') { continue }
            $mods[$k] = [double]$mods[$k] + [double]$effects[$k]
        }
    }
    foreach ($id in $Power.ActivePolicies) { if ($data.PolicyById[$id]) { & $add (Get-ALPEffectsWithTraits $data.PolicyById[$id] $Power) } }
    foreach ($id in $Power.CompletedResearch) { if ($data.ResearchById[$id]) { & $add $data.ResearchById[$id].effects } }
    if ($null -ne $Power.Units) { & $add (Get-ALPDevelopmentMods $Power) }
    $Power.StaticMods = $mods
}

function Get-ALPMod {
    param([hashtable]$Game, [hashtable]$Power, [string]$Key)
    $value = [double]$Power.StaticMods[$Key]
    if ($Game.SpaceAssets -and $Key -in 'research', 'influenceIncome') { $value += Get-ALPSpaceAssetMod $Game $Power.Id $Key }
    foreach ($m in $Game.Modifiers) {
        if ($m.PowerId -eq $Power.Id -and $m.Key -eq $Key) { $value += [double]$m.Value }
    }
    $value
}

function Add-ALPTemporaryModifier {
    param([hashtable]$Game, [string]$PowerId, [string]$Key, [double]$Value, [int]$Days, [string]$Source)
    $Game.Modifiers.Add(@{ PowerId = $PowerId; Key = $Key; Value = $Value; UntilDay = $Game.Day + $Days; Source = $Source })
}

function Get-ALPMilitaryEfficiency {
    param([hashtable]$Game, [hashtable]$Power)
    (1 + (Get-ALPMod $Game $Power 'militaryEfficiency')) * (0.7 + $Power.Tech * 0.1)
}

function Add-ALPTechBonus {
    <#
    .SYNOPSIS
        Adds a direct technology gain with diminishing returns above tech 6 (prevents runaway leaders).
    #>
    param([hashtable]$Power, [double]$Amount)
    $factor = [Math]::Max(0.1, 1 - [Math]::Max(0, $Power.Tech - 6) / 4)
    $Power.Tech += $Amount * $factor
}

function Get-ALPRawStrengthTarget {
    param([hashtable]$Game, [hashtable]$Power)
    $spendRate = Get-ALPSpendRate $Game $Power
    [Math]::Sqrt([Math]::Max(1, $Power.Gdp * $spendRate * $Power.Budget.Military / 100)) * 2.2 * (Get-ALPMilitaryEfficiency $Game $Power)
}

function Get-ALPSpendRate {
    param([hashtable]$Game, [hashtable]$Power)
    $rate = $Power.SpendRate + (Get-ALPMod $Game $Power 'spendRate')
    if ($Power.Posture -eq 'Forward') { $rate += 0.01 }
    [ALPMath]::Clamp($rate, 0.12, 0.65)
}

function Get-ALPEffectiveStrength {
    param([hashtable]$Game, [hashtable]$Power)
    $forces = $Power.Strength
    if ($null -ne $Power.Units) { $forces = $Power.Strength * (Get-ALPEquipmentFactor $Power) * (Get-ALPManpowerFactor $Power) + [double]$Power.UnitStrength }
    $forces * (0.5 + $Power.Readiness / 200) * (1 + (Get-ALPMod $Game $Power 'deterrence'))
}

function Get-ALPDebtRatio {
    param([hashtable]$Power)
    if ($Power.Gdp -le 0) { return 0 }
    [Math]::Max(0, - $Power.Treasury) / $Power.Gdp
}

function New-ALPGame {
    <#
    .SYNOPSIS
        Creates a new A Long Peace game state.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('SOV', 'USA', 'GBR', 'CHN', 'IND', 'EUR', 'BRA', 'BND')][string]$PlayerId,
        [int]$Seed = [Environment]::TickCount,
        [ValidateSet('Easy', 'Normal', 'Hard')][string]$Difficulty = 'Normal'
    )
    $data = Get-ALPData
    $scenario = $data.Scenario
    $seedValue = [long]([Math]::Abs([long]$Seed) % 2147483646L) + 1L
    $game = @{
        Version       = 3
        Seed          = $Seed
        Rng           = $seedValue
        StartDate     = $scenario.startDate
        Day           = 0
        PlayerId      = $PlayerId
        Difficulty    = $Difficulty
        Tension       = [double]$scenario.startingTension
        Over          = $false
        EndReason     = $null
        Powers        = @{}
        Countries     = @{}
        ActiveCrises  = [System.Collections.Generic.List[object]]::new()
        Modifiers     = [System.Collections.Generic.List[object]]::new()
        Log           = [System.Collections.Generic.List[object]]::new()
        NextCrisisId  = 1
        Rankings      = @()
    }
    Initialize-ALPOperations $game

    $memberOf = @{}
    foreach ($p in $data.Powers) { foreach ($m in $p.members) { $memberOf[$m] = $p.id } }

    foreach ($wc in $data.World) {
        $baseline = @{}
        $continentBase = $scenario.continentBaselines[$wc.continent]
        foreach ($p in $data.Powers) {
            $baseline[$p.id] = if ($continentBase) { [double]$continentBase[$p.id] } else { 5.0 }
        }
        $influence = @{}
        foreach ($k in $baseline.Keys) { $influence[$k] = $baseline[$k] }
        $override = $scenario.countries[$wc.id]
        $stability = 55.0
        $unrest = 20.0
        if ($override) {
            if ($override.influence) { foreach ($k in $override.influence.Keys) { $influence[$k] = [double]$override.influence[$k] } }
            if ($null -ne $override.stability) { $stability = [double]$override.stability }
            if ($null -ne $override.unrest) { $unrest = [double]$override.unrest }
        }
        $owner = $memberOf[$wc.id]
        if ($owner) {
            $stability = if ($scenario.memberStability[$wc.id]) { [double]$scenario.memberStability[$wc.id] } else { [double]$data.PowerById[$owner].stability }
            $unrest = [ALPMath]::Clamp(((60 - $stability) * 0.9), 5, 70)
        }
        $game.Countries[$wc.id] = @{
            Id         = $wc.id
            Name       = $wc.name
            Continent  = $wc.continent
            Owner      = $owner
            Gdp        = [Math]::Max(0.5, [double]$wc.gdp)
            Pop        = [double]$wc.pop
            Stability  = $stability
            Unrest     = $unrest
            LocalBias  = 0.0
            Influence  = $influence
            Baseline   = $influence.Clone()
            AlignedTo  = $null
        }
    }

    foreach ($p in $data.Powers) {
        $memberGdp = 0.0
        foreach ($m in $p.members) { if ($game.Countries[$m]) { $memberGdp += $game.Countries[$m].Gdp } }
        $budget = @{}
        foreach ($k in $script:ALPBudgetKeys) { $budget[$k] = [double]$p.budget[$k] }
        $power = @{
            Id                = $p.id
            Name              = $p.name
            ShortName         = $p.shortName
            LeaderTitle       = $p.leaderTitle
            Government        = $p.government
            Color             = $p.color
            Capital           = $p.capital
            Traits            = @($p.traits)
            Ai                = $p.ai
            IsPlayer          = ($p.id -eq $PlayerId)
            Members           = ConvertTo-ALPList ($p.members | Where-Object { $game.Countries.ContainsKey($_) })
            Gdp               = [Math]::Round($memberGdp * [double]$p.gdpMultiplier, 1)
            GrowthBase        = [double]$p.growthBase
            Growth            = [double]$p.growthBase
            TaxRate           = [double]$p.taxRate
            SpendRate         = [double]$p.spendRate
            Budget            = $budget
            Approval          = [double]$p.approval
            Stability         = [double]$p.stability
            Elite             = [double]$p.elite
            Tech              = [double]$p.tech
            Strength          = [double]$p.strength
            StrengthFactor    = 1.0
            Readiness         = [double]$p.readiness
            Posture           = $p.posture
            Alert             = [int]$p.alert
            InfluencePoints   = [double]$p.influencePoints
            Treasury          = [double]$p.treasury
            Inflation         = [double]$p.inflation
            Unemployment      = [double]$p.unemployment
            Nuclear           = [bool]$p.nuclear
            ActivePolicies    = [System.Collections.Generic.List[object]]::new()
            CompletedResearch = [System.Collections.Generic.List[object]]::new()
            CurrentResearch   = $null
            ResearchProgress  = 0.0
            ResearchRate      = 0.0
            TradeLinks        = [System.Collections.Generic.List[object]]::new()
            Cooldowns         = @{}
            StaticMods        = @{}
            NextElectionDay   = $null
            Score             = 0.0
            Rank              = 0
        }
        if ($power.Government -eq 'Democracy') {
            $power.NextElectionDay = 240 + [int]((Get-ALPRandom $game) * 1200)
        }
        $game.Powers[$p.id] = $power
        Initialize-ALPDevelopment $game $power
        Update-ALPPowerModifiers $game $power
        $power.StrengthFactor = $power.Strength / (Get-ALPRawStrengthTarget $game $power)
    }

    foreach ($c in $game.Countries.Values) {
        if ($c.Owner) { $c.LocalBias = $c.Stability - $game.Powers[$c.Owner].Stability }
        Update-ALPAlignment $c
    }
    Update-ALPRankings $game
    $game.YearStats = Get-ALPYearSnapshot $game
    $game.YearReport = $null
    $player = $game.Powers[$PlayerId]
    Add-ALPLog $game "You lead the $($player.Name) as $($player.LeaderTitle). The long peace is fragile." 'Major' $PlayerId
    $game
}

function Update-ALPAlignment {
    param([hashtable]$Country)
    if ($Country.Owner) { $Country.AlignedTo = $Country.Owner; return }
    $best = $null; $bestValue = -1.0; $second = -1.0
    foreach ($k in $Country.Influence.Keys) {
        $v = [double]$Country.Influence[$k]
        if ($v -gt $bestValue) { $second = $bestValue; $bestValue = $v; $best = $k }
        elseif ($v -gt $second) { $second = $v }
    }
    $Country.AlignedTo = if ($bestValue -ge 35 -and ($bestValue - $second) -ge 10) { $best } else { $null }
}

function Get-ALPTopRivalInCountry {
    param([hashtable]$Country, [string]$PowerId)
    $best = $null; $bestValue = -1.0
    foreach ($k in $Country.Influence.Keys) {
        if ($k -eq $PowerId) { continue }
        if ([double]$Country.Influence[$k] -gt $bestValue) { $best = $k; $bestValue = [double]$Country.Influence[$k] }
    }
    $best
}

function Add-ALPInfluence {
    param([hashtable]$Country, [string]$PowerId, [double]$Amount)
    if ($Country.Owner) { return }
    $Country.Influence[$PowerId] = [ALPMath]::Clamp(([double]$Country.Influence[$PowerId] + $Amount), 0, 100)
    Update-ALPAlignment $Country
}

function Update-ALPPowerDay {
    param([hashtable]$Game, [hashtable]$Power)
    $b = @{}
    foreach ($k in $script:ALPBudgetKeys) { $b[$k] = [double]$Power.Budget[$k] / 100 }
    $spendRate = Get-ALPSpendRate $Game $Power
    $debtRatio = Get-ALPDebtRatio $Power

    $aligned = 0
    $memberUnrest = 0.0
    foreach ($c in $Game.Countries.Values) {
        if ($c.Owner -eq $Power.Id) { $memberUnrest += $c.Unrest }
        elseif ($c.AlignedTo -eq $Power.Id) { $aligned++ }
    }
    if ($Power.Members.Count -gt 0) { $memberUnrest /= $Power.Members.Count }

    $tradeBonus = [Math]::Min(0.6, $Power.TradeLinks.Count * 0.04) + [Math]::Min(0.5, $aligned * 0.015)
    $alertPenalty = [Math]::Max(0, 4 - $Power.Alert) * 0.12
    $growth = $Power.GrowthBase + ($b.Economy - 0.2) * 6 + ([Math]::Min($Power.Tech, 7) - 3) * 0.2 `
        - [Math]::Max(0, $Power.TaxRate - 0.32) * 6 - [Math]::Max(0, $Power.Inflation - 5) * 0.12 `
        - [Math]::Max(0, 50 - $Power.Stability) * 0.03 - [Math]::Max(0, $debtRatio - 0.9) * 2 `
        + $tradeBonus - $alertPenalty + (Get-ALPMod $Game $Power 'growth')
    $softCap = $Power.GrowthBase + 1.5
    if ($growth -gt $softCap) { $growth = $softCap + ($growth - $softCap) * 0.4 }
    $Power.Growth = [ALPMath]::Clamp($growth, -8, 12)
    $Power.Gdp *= 1 + $Power.Growth / 36500

    $revenue = $Power.Gdp * $Power.TaxRate
    $spending = $Power.Gdp * $spendRate
    $interestRate = 0.03 + [Math]::Max(0, $debtRatio - 0.6) * 0.04 + [Math]::Max(0, $Power.Inflation) * 0.003
    $interest = [Math]::Max(0, - $Power.Treasury) * $interestRate
    $Power.Treasury += ($revenue - $spending - $interest) / 365

    $deficitPct = ($spending + $interest - $revenue) / [Math]::Max(1, $Power.Gdp)
    $inflationTarget = 2 + $deficitPct * 35 + [Math]::Max(0, $Power.Growth - 4) * 0.4 + (Get-ALPMod $Game $Power 'inflation') + (Get-ALPMod $Game $Power 'inflationTemp')
    $Power.Inflation += ($inflationTarget - $Power.Inflation) * 0.01
    $Power.Inflation = [ALPMath]::Clamp($Power.Inflation, -3, 60)

    $unemploymentTarget = 6 - ($Power.Growth - 2.5) * 0.7 + (Get-ALPMod $Game $Power 'unemployment')
    $Power.Unemployment += (([ALPMath]::Clamp($unemploymentTarget, 1, 30)) - $Power.Unemployment) * 0.01

    $approvalTarget = 50 + ($b.Welfare - 0.25) * 80 - ($Power.TaxRate - 0.3) * 60 - [Math]::Max(0, $Power.Inflation - 3) * 1.8 `
        - [Math]::Max(0, $Power.Unemployment - 5) * 1.6 + ($Power.Growth - 2) * 2 + (Get-ALPMod $Game $Power 'approval') `
        - $(if ($Power.Alert -le 2) { 5 } else { 0 })
    $Power.Approval = [ALPMath]::Clamp(($Power.Approval + ([ALPMath]::Clamp($approvalTarget, 0, 100) - $Power.Approval) * 0.015), 0, 100)

    $eliteTarget = 50 + ($b.Military - 0.18) * 60 + ($b.Security - 0.1) * 60 + ($b.Economy - 0.2) * 20 + (Get-ALPMod $Game $Power 'elite')
    $Power.Elite = [ALPMath]::Clamp(($Power.Elite + ([ALPMath]::Clamp($eliteTarget, 0, 100) - $Power.Elite) * 0.012), 0, 100)

    $stabilityTarget = if ($Power.Government -eq 'OneParty') {
        0.3 * $Power.Approval + 0.45 * $Power.Elite + ($b.Security - 0.1) * 80 + 15 - $memberUnrest * 0.15
    }
    else {
        0.55 * $Power.Approval + 0.25 * $Power.Elite + ($b.Security - 0.1) * 40 + 15 - $memberUnrest * 0.1
    }
    $stabilityTarget += Get-ALPMod $Game $Power 'stability'
    $Power.Stability = [ALPMath]::Clamp(($Power.Stability + ([ALPMath]::Clamp($stabilityTarget, 0, 100) - $Power.Stability) * 0.012), 0, 100)

    $researchMult = [Math]::Max(0.1, 1 + (Get-ALPMod $Game $Power 'research'))
    $Power.ResearchRate = $b.Science * $spendRate * 10 * (0.5 + $Power.Tech / 10) * [Math]::Pow([Math]::Max(50, $Power.Gdp) / 2000, 0.25) * $researchMult
    if ($Power.CurrentResearch) {
        $Power.ResearchProgress += $Power.ResearchRate
        $project = (Get-ALPData).ResearchById[$Power.CurrentResearch]
        if ($Power.ResearchProgress -ge $project.cost) { Complete-ALPResearch $Game $Power }
    }

    $strengthTarget = (Get-ALPRawStrengthTarget $Game $Power) * $Power.StrengthFactor
    $Power.Strength += ($strengthTarget - $Power.Strength) * 0.002
    $readinessTarget = $script:ALPPostures[$Power.Posture] + (4 - $Power.Alert) * 8 + (Get-ALPMod $Game $Power 'readiness')
    $Power.Readiness = [ALPMath]::Clamp(($Power.Readiness + ([ALPMath]::Clamp($readinessTarget, 0, 100) - $Power.Readiness) * 0.03), 0, 100)

    $ipIncome = $b.Influence * $spendRate * [Math]::Sqrt([Math]::Max(1, $Power.Gdp)) * 0.1 * (1 + (Get-ALPMod $Game $Power 'influenceIncome')) + $aligned * 0.008
    $Power.InfluencePoints = [ALPMath]::Clamp(($Power.InfluencePoints + $ipIncome), 0, 250)
}

function Complete-ALPResearch {
    param([hashtable]$Game, [hashtable]$Power)
    $project = (Get-ALPData).ResearchById[$Power.CurrentResearch]
    $Power.CompletedResearch.Add($project.id)
    $Power.Tech += [double]$project.effects.tech
    $Power.ResearchProgress = 0.0
    $Power.CurrentResearch = $null
    Update-ALPPowerModifiers $Game $Power
    $kind = if ($Power.IsPlayer) { 'Major' } else { 'Info' }
    Add-ALPLog $Game "$($Power.ShortName) completed research: $($project.name)." $kind $Power.Id
}

function Update-ALPCountryDay {
    param([hashtable]$Game, [hashtable]$Country, [hashtable]$UnrestMods)
    $Game.Rng = [ALPMath]::NextState([long]$Game.Rng)
    $noise = ([double]$Game.Rng - 1.0) / 2147483646.0 - 0.5
    if ($Country.Owner) {
        $owner = $Game.Powers[$Country.Owner]
        $unrestMod = if ($UnrestMods) { [double]$UnrestMods[$owner.Id] } else { Get-ALPMod $Game $owner 'unrest' }
        $multinational = if ($owner.Traits -contains 'Multinational') { 6 } else { 0 }
        $unrestTarget = [ALPMath]::Clamp(((60 - $Country.Stability) * 0.8 + $multinational + $unrestMod - ($owner.Budget.Security - 10) * 0.8), 0, 100)
        $Country.Unrest = [ALPMath]::Clamp(($Country.Unrest + ($unrestTarget - $Country.Unrest) * 0.01 + $noise * 0.6), 0, 100)
        $stabilityTarget = $owner.Stability + $Country.LocalBias - $Country.Unrest * 0.15
        $Country.Stability = [ALPMath]::Clamp(($Country.Stability + ($stabilityTarget - $Country.Stability) * 0.01 + $noise * 0.4), 0, 100)
    }
    else {
        $Country.Gdp *= 1 + 2.5 / 36500
        $unrestTarget = [ALPMath]::Clamp(((62 - $Country.Stability) * 0.75), 0, 100)
        $Country.Unrest = [ALPMath]::Clamp(($Country.Unrest + ($unrestTarget - $Country.Unrest) * 0.01 + $noise * 1.2), 0, 100)
        $stabilityTarget = 58 - $Country.Unrest * 0.35
        $Country.Stability = [ALPMath]::Clamp(($Country.Stability + ($stabilityTarget - $Country.Stability) * 0.006 + $noise * 0.5), 0, 100)
        $best = $null; $bestValue = -1.0; $second = -1.0
        foreach ($k in @($Country.Influence.Keys)) {
            $v = [double]$Country.Influence[$k]
            $v += ([double]$Country.Baseline[$k] * 0.85 - $v) * 0.0015
            $Country.Influence[$k] = $v
            if ($v -gt $bestValue) { $second = $bestValue; $bestValue = $v; $best = $k }
            elseif ($v -gt $second) { $second = $v }
        }
        $Country.AlignedTo = if ($bestValue -ge 35 -and ($bestValue - $second) -ge 10) { $best } else { $null }
    }
}

function Update-ALPTension {
    param([hashtable]$Game)
    $atBrink = $Game.Tension -ge 100
    $delta = (35 - $Game.Tension) * 0.0015
    foreach ($p in $Game.Powers.Values) {
        if ($p.Posture -eq 'Forward') { $delta += 0.02 }
        if ($p.Nuclear) { $delta += [Math]::Max(0, 4 - $p.Alert) * 0.02 }
        $delta += Get-ALPMod $Game $p 'tension'
    }
    $Game.Tension = [ALPMath]::Clamp(($Game.Tension + $delta), 0, 100)
    if ($atBrink -or $Game.Tension -ge 100) {
        $Game.Tension = 100
        $Game.Over = $true
        $Game.EndReason = 'Nuclear war'
        Add-ALPLog $Game 'Warning systems report mass launches. The long peace has ended in nuclear war.' 'Critical'
    }
}

function Update-ALPRankings {
    param([hashtable]$Game)
    $powers = @($Game.Powers.Values)
    $sphere = @{}
    foreach ($p in $powers) { $sphere[$p.Id] = $p.Gdp * 0.5 }
    foreach ($c in $Game.Countries.Values) {
        if (-not $c.Owner -and $c.AlignedTo) { $sphere[$c.AlignedTo] += $c.Gdp }
    }
    $maxGdp = 1.0; $maxStrength = 1.0; $maxSphere = 1.0
    $strengths = @{}
    foreach ($p in $powers) {
        $strengths[$p.Id] = Get-ALPEffectiveStrength $Game $p
        $maxGdp = [Math]::Max($maxGdp, $p.Gdp)
        $maxStrength = [Math]::Max($maxStrength, $strengths[$p.Id])
        $maxSphere = [Math]::Max($maxSphere, $sphere[$p.Id])
    }
    foreach ($p in $powers) {
        $p.Score = [Math]::Round(
            0.3 * ($p.Gdp / $maxGdp * 100) +
            0.25 * ($strengths[$p.Id] / $maxStrength * 100) +
            0.2 * ($sphere[$p.Id] / $maxSphere * 100) +
            0.15 * $p.Stability +
            0.1 * ([ALPMath]::Clamp(($p.Tech * 20), 0, 100)), 1)
    }
    $rank = 1
    $Game.Rankings = @(
        foreach ($p in ($powers | Sort-Object { $_.Score }, { $_.Id } -Descending)) {
            $p.Rank = $rank
            [pscustomobject]@{ Rank = $rank; Id = $p.Id; Name = $p.ShortName; Score = $p.Score; Gdp = [Math]::Round($p.Gdp); Strength = [Math]::Round($strengths[$p.Id], 1); Stability = [Math]::Round($p.Stability) }
            $rank++
        }
    )
}

function Invoke-ALPDay {
    <#
    .SYNOPSIS
        Advances the simulation by one day.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game)
    if ($Game.Over) { return }
    $Game.Day++
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        Update-ALPPowerDay $Game $Game.Powers[$id]
        Update-ALPDevelopmentDay $Game $Game.Powers[$id]
    }
    if (($Game.Day % 7) -eq 3) { Update-ALPFleets $Game }
    $unrestMods = @{}
    foreach ($p in $Game.Powers.Values) { $unrestMods[$p.Id] = Get-ALPMod $Game $p 'unrest' }
    foreach ($id in (Get-ALPCountryOrder $Game)) { Update-ALPCountryDay $Game $Game.Countries[$id] $unrestMods }
    Update-ALPOperationsDay $Game
    Update-ALPTension $Game
    if ($Game.Over) { return }

    for ($i = $Game.Modifiers.Count - 1; $i -ge 0; $i--) {
        if ($Game.Modifiers[$i].UntilDay -le $Game.Day) { $Game.Modifiers.RemoveAt($i) }
    }

    Invoke-ALPElections $Game
    Update-ALPCrises $Game
    $date = Get-ALPDate $Game
    if ($date.Month -eq 1 -and $date.Day -eq 1) { Invoke-ALPYearEnd $Game }

    $index = 0
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $p = $Game.Powers[$id]
        if (-not $p.IsPlayer -and (($Game.Day + $index) % 7) -eq 0) { Invoke-ALPAITurn $Game $p }
        $index++
    }
    if (($Game.Day % 7) -eq 0) { Update-ALPRankings $Game }
}

function Invoke-ALPDays {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [int]$Days = 1)
    for ($i = 0; $i -lt $Days -and -not $Game.Over; $i++) { Invoke-ALPDay $Game }
}

function Get-ALPCountryOrder {
    param([hashtable]$Game)
    if (-not $script:ALPCountryOrder -or $script:ALPCountryOrder.Count -ne $Game.Countries.Count) {
        $script:ALPCountryOrder = @($Game.Countries.Keys | Sort-Object)
    }
    , $script:ALPCountryOrder
}

function Invoke-ALPElections {
    param([hashtable]$Game)
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $p = $Game.Powers[$id]
        if ($p.Government -ne 'Democracy' -or $null -eq $p.NextElectionDay -or $Game.Day -lt $p.NextElectionDay) { continue }
        $p.NextElectionDay = $Game.Day + 1460
        $winChance = [ALPMath]::Clamp((($p.Approval - 50) / 30 + 0.5), 0.08, 0.92)
        if ((Get-ALPRandom $Game) -lt $winChance) {
            $p.Approval = [ALPMath]::Clamp(($p.Approval + 4), 0, 100)
            $p.InfluencePoints += 8
            Add-ALPLog $Game "$($p.ShortName): the government won re-election." $(if ($p.IsPlayer) { 'Major' } else { 'Info' }) $p.Id
        }
        else {
            Invoke-ALPGovernmentChange $Game $p 'lost the election'
        }
    }
}

function Invoke-ALPGovernmentChange {
    param([hashtable]$Game, [hashtable]$Power, [string]$Reason)
    $Power.ActivePolicies.Clear()
    Update-ALPPowerModifiers $Game $Power
    $Power.Approval = 55
    $Power.Elite = [ALPMath]::Clamp(($Power.Elite - 8), 30, 100)
    $Power.Stability = [ALPMath]::Clamp(($Power.Stability - 6), 0, 100)
    $Power.InfluencePoints = [Math]::Floor($Power.InfluencePoints / 2)
    $message = if ($Power.IsPlayer) {
        "Your government $Reason. A new administration takes office; previous policies have been cancelled and you continue as its leader."
    }
    else { "$($Power.ShortName): the government $Reason." }
    Add-ALPLog $Game $message $(if ($Power.IsPlayer) { 'Critical' } else { 'Major' }) $Power.Id
}

function Save-ALPGame {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$Path)
    $Game.Version = 3
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) {
        [void](New-Item -ItemType Directory -Path $directory -Force)
    }

    $temp = Join-Path $directory ('.' + (Split-Path -Leaf $Path) + '.tmp')
    $backup = "$Path.bak"
    $destinationExisted = Test-Path -LiteralPath $Path

    try {
        $Game | ConvertTo-Json -Depth 30 -Compress | Set-Content -LiteralPath $temp -Encoding utf8
        if ($destinationExisted) {
            if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }
            Move-Item -LiteralPath $Path -Destination $backup -Force
        }
        Move-Item -LiteralPath $temp -Destination $Path -Force
        if ($destinationExisted -and (Test-Path -LiteralPath $backup)) {
            Remove-Item -LiteralPath $backup -Force
        }
    }
    catch {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
        if ($destinationExisted -and (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $Path)) {
            Move-Item -LiteralPath $backup -Destination $Path -Force
        }
        throw
    }
}

function Save-ALPAutosave {
    <#
    .SYNOPSIS
        Writes autosave-1 (newest) and rotates older autosaves up to the given number of slots.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$Folder, [int]$Slots = 3)
    $slot = { param($n) Join-Path $Folder "autosave-$n.alpsave.json" }
    $temp = Join-Path $Folder 'autosave-new.tmp'
    Save-ALPGame -Game $Game -Path $temp
    $oldest = & $slot $Slots
    if (Test-Path -LiteralPath $oldest) { Remove-Item -LiteralPath $oldest -Force }
    for ($n = $Slots - 1; $n -ge 1; $n--) {
        $from = & $slot $n
        if (Test-Path -LiteralPath $from) { Move-Item -LiteralPath $from -Destination (& $slot ($n + 1)) -Force }
    }
    $path = & $slot 1
    Move-Item -LiteralPath $temp -Destination $path -Force
    $path
}

function Get-ALPLatestAutosave {
    param([Parameter(Mandatory)][string]$Folder)
    $path = Join-Path $Folder 'autosave-1.alpsave.json'
    if (Test-Path -LiteralPath $path) { Get-Item -LiteralPath $path }
}

function Import-ALPGame {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Save file not found: $Path"
    }
    try {
        $game = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable -Depth 30
    }
    catch {
        throw "Save file is not valid JSON: $($_.Exception.Message)"
    }
    if ($null -eq $game) {
        throw 'Save file is empty.'
    }
    $saveVersion = if ($null -eq $game.Version) { 1 } else { [int]$game.Version }
    if ($saveVersion -gt 3) {
        throw "Unsupported save format version $saveVersion."
    }
    foreach ($name in 'Powers', 'Countries', 'PlayerId', 'Day', 'Rng', 'StartDate') {
        if (-not $game.ContainsKey($name)) {
            throw "Save file is missing required game field '$name'."
        }
    }
    if (-not $game.Powers.ContainsKey($game.PlayerId)) {
        throw "Save file references unknown player power '$($game.PlayerId)'."
    }
    if ($game.Powers.Count -ne 8) {
        throw "Save file contains $($game.Powers.Count) powers; 8 are required."
    }
    if ($saveVersion -eq 3) {
        foreach ($name in 'Conflicts', 'Missions', 'SpaceAssets', 'NextConflictId', 'NextMissionId', 'NextAssetId', 'ConflictUnrestDays', 'ConflictCooldowns') {
            if (-not $game.ContainsKey($name) -or $null -eq $game[$name]) { throw "Save file is missing required operations field '$name'." }
        }
    }
    $game.Version = 3
    $plain = @{}
    foreach ($k in $game.Keys) { $plain[$k] = $game[$k] }
    $game = $plain
    foreach ($name in 'ActiveCrises', 'Modifiers', 'Log') { $game[$name] = ConvertTo-ALPList $game[$name] }
    Initialize-ALPOperations $game
    $game.Rng = [long]$game.Rng
    $game.Day = [int]$game.Day
    foreach ($p in $game.Powers.Values) {
        foreach ($name in 'Members', 'ActivePolicies', 'CompletedResearch', 'TradeLinks') { $p[$name] = ConvertTo-ALPList $p[$name] }
        $p.Traits = @($p.Traits)
        if ($null -eq $p.Cooldowns) { $p.Cooldowns = @{} }
        Initialize-ALPDevelopment $game $p
        Update-ALPPowerModifiers $game $p
    }
    Test-ALPOperationsState $game
    Update-ALPRankings $game
    if (-not $game.YearStats) { $game.YearStats = Get-ALPYearSnapshot $game }
    $game
}
