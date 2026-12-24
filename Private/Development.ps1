$script:ALPUnitCap = 30
$script:ALPUnitQueueCap = 4

function Get-ALPDevelopmentData {
    $data = Get-ALPData
    if (-not $data.Development) {
        $dev = Get-Content -LiteralPath (Join-Path $script:ALPDataRoot 'development.json') -Raw | ConvertFrom-Json -AsHashtable
        $dev.InfraById = @{}; $dev.UnitById = @{}; $dev.ConscriptionById = @{}; $dev.ZoneById = @{}
        foreach ($i in $dev.infrastructure) { $dev.InfraById[$i.id] = $i }
        foreach ($u in $dev.units) { $dev.UnitById[$u.id] = $u }
        foreach ($c in $dev.conscription) { $dev.ConscriptionById[$c.id] = $c }
        foreach ($z in $dev.seaZones) { $dev.ZoneById[$z.id] = $z }
        $data.Development = $dev
    }
    $data.Development
}

function Initialize-ALPDevelopment {
    <# Adds development fields to a power, defaulting anything missing (new games and old saves). #>
    param([hashtable]$Game, [hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    if ($null -eq $Power.Units) {
        $Power.Units = @{}
        foreach ($u in $dev.units) { $Power.Units[$u.id] = [int]$dev.startingUnits[$Power.Id][$u.id] }
        $Power.UnitBaseline = $Power.Units.Clone()
    }
    else {
        $units = @{}; foreach ($k in $Power.Units.Keys) { $units[$k] = [int]$Power.Units[$k] }; $Power.Units = $units
        $base = @{}; if ($Power.UnitBaseline) { foreach ($k in $Power.UnitBaseline.Keys) { $base[$k] = [int]$Power.UnitBaseline[$k] } }; $Power.UnitBaseline = $base
    }
    $Power.UnitQueue = ConvertTo-ALPList $Power.UnitQueue
    $Power.Projects = ConvertTo-ALPList $Power.Projects
    $Power.CompletedProjects = ConvertTo-ALPList $Power.CompletedProjects
    if (-not $Power.Conscription) { $Power.Conscription = if ($dev.defaultConscription[$Power.Id]) { $dev.defaultConscription[$Power.Id] } else { 'Selective' } }
    if ($null -eq $Power.Equipment) { $Power.Equipment = Get-ALPEquipmentTarget $Game $Power }
    $deployments = @{}
    if ($Power.Deployments) { foreach ($k in $Power.Deployments.Keys) { if ([int]$Power.Deployments[$k] -gt 0) { $deployments[$k] = [int]$Power.Deployments[$k] } } }
    $Power.Deployments = $deployments
    Update-ALPUnitStrength $Power
}

function Get-ALPEquipmentTarget {
    param([hashtable]$Game, [hashtable]$Power)
    [ALPMath]::Clamp((45 + [Math]::Min([double]$Power.Tech, 8) * 2.5 + ([double]$Power.Budget.Military / 100 - 0.15) * 150), 10, 100)
}

function Get-ALPEquipmentFactor {
    param([hashtable]$Power)
    0.75 + [double]$Power.Equipment / 240
}

function Get-ALPManpowerFactor {
    param([hashtable]$Power)
    $c = (Get-ALPDevelopmentData).ConscriptionById[$Power.Conscription]
    if ($c) { [double]$c.strength } else { 1.0 }
}

function Update-ALPUnitStrength {
    param([hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    $total = 0.0
    foreach ($u in $dev.units) { $total += [int]$Power.Units[$u.id] * [double]$u.strength }
    $Power.UnitStrength = $total
}

function Get-ALPFleetCount {
    param([hashtable]$Power)
    [int]$Power.Units.Carrier + [int]$Power.Units.Submarines
}

function Get-ALPDeployedFleets {
    param([hashtable]$Power)
    $n = 0
    foreach ($v in $Power.Deployments.Values) { $n += [int]$v }
    $n
}

function Get-ALPUnitTotal {
    param([hashtable]$Power)
    $n = 0
    foreach ($v in $Power.Units.Values) { $n += [int]$v }
    $n + $Power.UnitQueue.Count
}

function Get-ALPUpkeep {
    <# Yearly cost (bn) of formations raised beyond the starting order of battle, which the base military budget already funds. #>
    param([hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    $pct = 0.0
    foreach ($u in $dev.units) {
        $extra = [Math]::Max(0, [int]$Power.Units[$u.id] - [int]$Power.UnitBaseline[$u.id])
        $pct += $extra * [double]$u.upkeepPct
    }
    $Power.Gdp * $pct / 100
}

function Get-ALPProjectCountry {
    param([hashtable]$Game, [hashtable]$Power)
    $members = @($Power.Members | Sort-Object { - $Game.Countries[$_].Gdp }, { $_ } | Select-Object -First 3)
    if ($members.Count -eq 0) { return $null }
    $members[($Power.Projects.Count + $Power.CompletedProjects.Count) % $members.Count]
}

function Get-ALPProjectCost {
    param([hashtable]$Power, [hashtable]$Definition)
    $Power.Gdp * [double]$Definition.costPct / 100
}

function Test-ALPProject {
    param([hashtable]$Game, [hashtable]$Power, [string]$ProjectId)
    $def = (Get-ALPDevelopmentData).InfraById[$ProjectId]
    if (-not $def) { return 'Unknown project.' }
    foreach ($p in $Power.Projects) { if ($p.Id -eq $ProjectId) { return 'Already under construction.' } }
    foreach ($p in $Power.CompletedProjects) { if ($p.Id -eq $ProjectId) { return 'Already built.' } }
    if ($Power.Projects.Count -ge 3) { return 'At most three projects can be under construction at once.' }
    if ($Power.InfluencePoints -lt [double]$def.influencePoints) { return "Needs $($def.influencePoints) influence points." }
    $null
}

function Start-ALPProject {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$ProjectId)
    $power = $Game.Powers[$PowerId]
    $reason = Test-ALPProject $Game $power $ProjectId
    if ($reason) { return [pscustomobject]@{ Success = $false; Message = $reason } }
    if (-not $PSCmdlet.ShouldProcess($ProjectId, 'Start project')) { return }
    $def = (Get-ALPDevelopmentData).InfraById[$ProjectId]
    $power.InfluencePoints -= [double]$def.influencePoints
    $country = Get-ALPProjectCountry $Game $power
    $power.Projects.Add(@{ Id = $ProjectId; Remaining = [int]$def.days; Days = [int]$def.days; Country = $country; DailyCost = (Get-ALPProjectCost $power $def) / [double]$def.days })
    $where = if ($country) { " in $($Game.Countries[$country].Name)" } else { '' }
    if ($power.IsPlayer) { Add-ALPLog $Game "Construction began on the $($def.name.ToLower())$where." 'Info' $PowerId }
    [pscustomobject]@{ Success = $true; Message = "Construction of the $($def.name.ToLower()) has begun$where. It will take $($def.days) days." }
}

function Stop-ALPProject {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$ProjectId)
    $power = $Game.Powers[$PowerId]
    for ($i = 0; $i -lt $power.Projects.Count; $i++) {
        if ($power.Projects[$i].Id -eq $ProjectId) {
            if (-not $PSCmdlet.ShouldProcess($ProjectId, 'Cancel project')) { return }
            $power.Projects.RemoveAt($i)
            $power.Approval = [ALPMath]::Clamp(($power.Approval - 1), 0, 100)
            return [pscustomobject]@{ Success = $true; Message = 'Project cancelled. The money already spent is lost.' }
        }
    }
    [pscustomobject]@{ Success = $false; Message = 'That project is not under construction.' }
}

function Test-ALPUnitOrder {
    param([hashtable]$Game, [hashtable]$Power, [string]$UnitId)
    $def = (Get-ALPDevelopmentData).UnitById[$UnitId]
    if (-not $def) { return 'Unknown unit type.' }
    if ($Power.UnitQueue.Count -ge $script:ALPUnitQueueCap) { return "At most $($script:ALPUnitQueueCap) units can be in production at once." }
    if ((Get-ALPUnitTotal $Power) -ge $script:ALPUnitCap) { return "Force limit of $($script:ALPUnitCap) formations reached." }
    if ($UnitId -eq 'Missiles' -and -not $Power.Nuclear -and [int]$Power.Units.Missiles -ge 3) { return 'Non-nuclear powers are limited to three missile brigades.' }
    $null
}

function Add-ALPUnitOrder {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$UnitId)
    $power = $Game.Powers[$PowerId]
    $reason = Test-ALPUnitOrder $Game $power $UnitId
    if ($reason) { return [pscustomobject]@{ Success = $false; Message = $reason } }
    if (-not $PSCmdlet.ShouldProcess($UnitId, 'Order unit')) { return }
    $def = (Get-ALPDevelopmentData).UnitById[$UnitId]
    $power.UnitQueue.Add(@{ Id = $UnitId; Remaining = [int]$def.days; Days = [int]$def.days; DailyCost = $power.Gdp * [double]$def.costPct / 100 / [double]$def.days })
    [pscustomobject]@{ Success = $true; Message = "Ordered: $($def.name.ToLower()). Ready in $($def.days) days." }
}

function Remove-ALPUnit {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$UnitId)
    $power = $Game.Powers[$PowerId]
    if ([int]$power.Units[$UnitId] -le 0) { return [pscustomobject]@{ Success = $false; Message = 'No such units to disband.' } }
    if ([int]$power.Units[$UnitId] -le (Get-ALPCommittedUnits $Game $PowerId $UnitId)) { return [pscustomobject]@{ Success = $false; Message = 'All such units are committed to missions.' } }
    $def = (Get-ALPDevelopmentData).UnitById[$UnitId]
    if ($def.kind -eq 'Fleet' -and (Get-ALPDeployedFleets $power) -ge (Get-ALPFleetCount $power)) {
        return [pscustomobject]@{ Success = $false; Message = 'Recall a deployed fleet first.' }
    }
    if (-not $PSCmdlet.ShouldProcess($UnitId, 'Disband unit')) { return }
    $power.Units[$UnitId] = [int]$power.Units[$UnitId] - 1
    $power.Elite = [ALPMath]::Clamp(($power.Elite - 1), 0, 100)
    Update-ALPUnitStrength $power
    [pscustomobject]@{ Success = $true; Message = "Disbanded one $($def.name.ToLower())." }
}

function Set-ALPConscription {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$Level)
    $power = $Game.Powers[$PowerId]
    $def = (Get-ALPDevelopmentData).ConscriptionById[$Level]
    if (-not $def) { return [pscustomobject]@{ Success = $false; Message = 'Unknown conscription level.' } }
    if ($power.Conscription -eq $Level) { return [pscustomobject]@{ Success = $false; Message = 'Already in force.' } }
    if ($power.Cooldowns['Conscription'] -and [int]$power.Cooldowns['Conscription'] -gt $Game.Day) {
        return [pscustomobject]@{ Success = $false; Message = "Conscription law can change again in $([int]$power.Cooldowns['Conscription'] - $Game.Day) days." }
    }
    if ($power.InfluencePoints -lt 5) { return [pscustomobject]@{ Success = $false; Message = 'Needs 5 influence points.' } }
    if (-not $PSCmdlet.ShouldProcess($Level, 'Set conscription')) { return }
    $power.InfluencePoints -= 5
    $power.Conscription = $Level
    $power.Cooldowns['Conscription'] = $Game.Day + 90
    Update-ALPPowerModifiers $Game $power
    if ($Level -eq 'Mobilised') { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 4), 0, 100) }
    Add-ALPLog $Game "$($power.ShortName) adopted $($def.name.ToLower())." $(if ($power.IsPlayer) { 'Info' } elseif ($Level -eq 'Mobilised') { 'Major' } else { 'Info' }) $PowerId
    [pscustomobject]@{ Success = $true; Message = "$($def.name) is now in force." }
}

function Set-ALPFleetDeployment {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][string]$ZoneId, [Parameter(Mandatory)][ValidateSet('Deploy', 'Recall')][string]$Mode)
    $power = $Game.Powers[$PowerId]
    $zone = (Get-ALPDevelopmentData).ZoneById[$ZoneId]
    if (-not $zone) { return [pscustomobject]@{ Success = $false; Message = 'Unknown sea zone.' } }
    if ($Mode -eq 'Deploy') {
        if ((Get-ALPDeployedFleets $power) -ge (Get-ALPFleetCount $power)) { return [pscustomobject]@{ Success = $false; Message = 'No fleets are available in home port.' } }
        if ($power.InfluencePoints -lt 2) { return [pscustomobject]@{ Success = $false; Message = 'Needs 2 influence points.' } }
        if (-not $PSCmdlet.ShouldProcess($ZoneId, 'Deploy fleet')) { return }
        $power.InfluencePoints -= 2
        $power.Deployments[$ZoneId] = [int]$power.Deployments[$ZoneId] + 1
        Add-ALPLog $Game "$($power.ShortName) deployed a fleet to the $($zone.name)." 'Info' $PowerId
        return [pscustomobject]@{ Success = $true; Message = "A fleet is sailing for the $($zone.name)." }
    }
    if ([int]$power.Deployments[$ZoneId] -le 0) { return [pscustomobject]@{ Success = $false; Message = 'No fleet is deployed there.' } }
    if (-not $PSCmdlet.ShouldProcess($ZoneId, 'Recall fleet')) { return }
    $power.Deployments[$ZoneId] = [int]$power.Deployments[$ZoneId] - 1
    if ($power.Deployments[$ZoneId] -le 0) { $power.Deployments.Remove($ZoneId) }
    [pscustomobject]@{ Success = $true; Message = "A fleet is returning home from the $($zone.name)." }
}

function Update-ALPDevelopmentDay {
    param([hashtable]$Game, [hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    $Power.Equipment += ((Get-ALPEquipmentTarget $Game $Power) - $Power.Equipment) * 0.004
    $Power.Treasury -= (Get-ALPUpkeep $Power) / 365

    for ($i = $Power.Projects.Count - 1; $i -ge 0; $i--) {
        $p = $Power.Projects[$i]
        $Power.Treasury -= [double]$p.DailyCost
        $p.Remaining = [int]$p.Remaining - 1
        if ($p.Remaining -le 0) {
            $Power.Projects.RemoveAt($i)
            $Power.CompletedProjects.Add(@{ Id = $p.Id; Country = $p.Country; Day = $Game.Day })
            Update-ALPPowerModifiers $Game $Power
            $def = $dev.InfraById[$p.Id]
            $Power.Approval = [ALPMath]::Clamp(($Power.Approval + 1), 0, 100)
            Add-ALPLog $Game "$($Power.ShortName) completed the $($def.name.ToLower())." $(if ($Power.IsPlayer) { 'Major' } else { 'Info' }) $Power.Id
        }
    }

    for ($i = $Power.UnitQueue.Count - 1; $i -ge 0; $i--) {
        $u = $Power.UnitQueue[$i]
        $Power.Treasury -= [double]$u.DailyCost
        $u.Remaining = [int]$u.Remaining - 1
        if ($u.Remaining -le 0) {
            $Power.UnitQueue.RemoveAt($i)
            $Power.Units[$u.Id] = [int]$Power.Units[$u.Id] + 1
            Update-ALPUnitStrength $Power
            $def = $dev.UnitById[$u.Id]
            if ($def.tension) { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + [double]$def.tension), 0, 100) }
            if ($Power.IsPlayer) { Add-ALPLog $Game "A new $($def.name.ToLower()) has entered service." 'Info' $Power.Id }
            elseif ($def.kind -in 'Missile', 'Fleet') { Add-ALPLog $Game "$($Power.ShortName) commissioned a new $($def.name.ToLower())." 'Info' $Power.Id }
        }
    }
}

function Update-ALPFleets {
    <# Weekly: deployed fleets project influence along their sea zone's coasts and raise tension when rivals meet. #>
    param([hashtable]$Game)
    $dev = Get-ALPDevelopmentData
    foreach ($zone in $dev.seaZones) {
        $present = @(foreach ($id in ($Game.Powers.Keys | Sort-Object)) { if ([int]$Game.Powers[$id].Deployments[$zone.id] -gt 0) { $id } })
        foreach ($id in $present) {
            $n = [Math]::Min(3, [int]$Game.Powers[$id].Deployments[$zone.id])
            foreach ($cid in $zone.countries) {
                $c = $Game.Countries[$cid]
                if ($c -and -not $c.Owner) { Add-ALPInfluence $c $id (0.25 * $n) }
            }
        }
        for ($a = 0; $a -lt $present.Count; $a++) {
            foreach ($rival in (Get-ALPRivals $Game $present[$a])) {
                if ($present -contains $rival -and $rival -gt $present[$a]) { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 0.4), 0, 100) }
            }
        }
    }
}

function Get-ALPDevelopmentMods {
    <# Permanent effects from completed infrastructure and the conscription law, merged into StaticMods. #>
    param([hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    $mods = @{}
    foreach ($p in $Power.CompletedProjects) {
        $def = $dev.InfraById[$p.Id]
        if ($def) { foreach ($k in $def.effects.Keys) { $mods[$k] = [double]$mods[$k] + [double]$def.effects[$k] } }
    }
    $c = $dev.ConscriptionById[$Power.Conscription]
    if ($c) { foreach ($k in $c.effects.Keys) { $mods[$k] = [double]$mods[$k] + [double]$c.effects[$k] } }
    $mods
}

function Invoke-ALPAIDevelopment {
    param([hashtable]$Game, [hashtable]$Power)
    $dev = Get-ALPDevelopmentData
    $ai = $Power.Ai
    $debt = Get-ALPDebtRatio $Power

    $projectChance = if ($Power.InfluencePoints -gt 100) { 0.4 } else { 0.12 }
    if ($Power.Projects.Count -lt $(if ($Power.InfluencePoints -gt 100) { 2 } else { 1 }) -and $debt -lt 0.8 -and $Power.InfluencePoints -gt 30 -and (Get-ALPRandom $Game) -lt $projectChance) {
        $options = @($dev.infrastructure | Where-Object { -not (Test-ALPProject $Game $Power $_.id) })
        $pick = Get-ALPRandomItem $Game $options
        if ($pick) { [void](Start-ALPProject -Game $Game -PowerId $Power.Id -ProjectId $pick.id) }
    }

    if ($Power.UnitQueue.Count -lt 2 -and $debt -lt 0.9 -and (Get-ALPRandom $Game) -lt 0.06 * [double]$ai.military * (1 + $Game.Tension / 100)) {
        $weights = [ordered]@{ Armour = 3; AirWing = 3; Submarines = 2; Carrier = 1; Missiles = 2 * [double]$ai.risk }
        $total = 0.0; foreach ($v in $weights.Values) { $total += $v }
        $roll = (Get-ALPRandom $Game) * $total
        foreach ($k in $weights.Keys) {
            $roll -= $weights[$k]
            if ($roll -le 0) { [void](Add-ALPUnitOrder -Game $Game -PowerId $Power.Id -UnitId $k); break }
        }
    }

    $free = (Get-ALPFleetCount $Power) - (Get-ALPDeployedFleets $Power)
    if ($free -gt 0 -and $Power.InfluencePoints -gt 20 -and (Get-ALPRandom $Game) -lt 0.08 * [double]$ai.influence) {
        $zone = Get-ALPRandomItem $Game @($dev.seaZones)
        if ($zone) { [void](Set-ALPFleetDeployment -Game $Game -PowerId $Power.Id -ZoneId $zone.id -Mode Deploy) }
    }
    elseif ((Get-ALPDeployedFleets $Power) -gt 0 -and (Get-ALPRandom $Game) -lt 0.04) {
        $zoneId = Get-ALPRandomItem $Game @($Power.Deployments.Keys | Sort-Object)
        if ($zoneId) { [void](Set-ALPFleetDeployment -Game $Game -PowerId $Power.Id -ZoneId $zoneId -Mode Recall) }
    }

    if ($Power.Conscription -eq 'Mobilised' -and $Game.Tension -lt 55) {
        $fallback = if ($dev.defaultConscription[$Power.Id]) { $dev.defaultConscription[$Power.Id] } else { 'Selective' }
        [void](Set-ALPConscription -Game $Game -PowerId $Power.Id -Level $fallback)
    }
    elseif ($Game.Tension -gt 85 -and $Power.Conscription -ne 'Mobilised' -and [double]$ai.risk -gt 0.6 -and (Get-ALPRandom $Game) -lt 0.1) {
        [void](Set-ALPConscription -Game $Game -PowerId $Power.Id -Level 'Mobilised')
    }
}
