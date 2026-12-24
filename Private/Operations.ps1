function Get-ALPOperationsData {
    $data = Get-ALPData
    if (-not $data.Operations) {
        $definitions = Get-Content -LiteralPath (Join-Path $script:ALPDataRoot 'operations.json') -Raw | ConvertFrom-Json -AsHashtable
        $definitions.ById = @{}
        if ($definitions.conflict.unrestThreshold -lt 0 -or $definitions.conflict.unrestThreshold -gt 100 -or $definitions.conflict.sustainedDays -lt 1 -or $definitions.conflict.maxActive -lt 1 -or $definitions.conflict.cooldownDays -lt 1 -or $definitions.conflict.durationDays -lt 1) {
            throw 'Invalid conflict rules.'
        }
        foreach ($mission in $definitions.missions) {
            if (-not $mission.id -or $definitions.ById.ContainsKey($mission.id) -or $mission.days -lt 1 -or $mission.chance -lt 0 -or $mission.chance -gt 1 -or $mission.ip -lt 0 -or $mission.costPct -lt 0 -or [double]$mission.upkeepPct -lt 0 -or $mission.category -notin 'Space', 'SpaceCombat', 'Military', 'Peacekeeping' -or ($mission.asset -and ($mission.asset -ne $mission.id -or $mission.lifespan -le 0)) -or ($mission.unit -and -not (Get-ALPDevelopmentData).UnitById.ContainsKey($mission.unit))) {
                throw "Invalid operation definition '$($mission.id)'."
            }
            $definitions.ById[$mission.id] = $mission
        }
        $data.Operations = $definitions
    }
    $data.Operations
}

function Initialize-ALPOperations {
    param([hashtable]$Game)
    foreach ($name in 'Conflicts', 'Missions', 'SpaceAssets') { $Game[$name] = ConvertTo-ALPList $Game[$name] }
    if ($null -eq $Game.NextConflictId) { $Game.NextConflictId = 1 }
    if ($null -eq $Game.NextMissionId) { $Game.NextMissionId = 1 }
    if ($null -eq $Game.NextAssetId) { $Game.NextAssetId = 1 }
    if ($null -eq $Game.ConflictUnrestDays) { $Game.ConflictUnrestDays = @{} }
    if ($null -eq $Game.ConflictCooldowns) { $Game.ConflictCooldowns = @{} }
}

function Test-ALPOperationsState {
    param([hashtable]$Game)
    $defs = (Get-ALPOperationsData).ById
    foreach ($entry in @(@{ Name = 'Conflicts'; Next = 'NextConflictId' }, @{ Name = 'Missions'; Next = 'NextMissionId' }, @{ Name = 'SpaceAssets'; Next = 'NextAssetId' })) {
        $ids = @{}
        foreach ($item in $Game[$entry.Name]) {
            $id = [int]$item.Id
            if ($id -lt 1 -or $ids.ContainsKey($id) -or $id -ge [int]$Game[$entry.Next]) { throw "Invalid or duplicate ID in save field '$($entry.Name)'." }
            $ids[$id] = $true
            if ($entry.Name -eq 'Conflicts' -and (-not $item.CountryId -or -not $Game.Countries.ContainsKey($item.CountryId) -or $item.Status -notin 'Active', 'Ceasefire', 'Resolved' -or $item.Factions.Count -lt 2 -or -not [double]::IsFinite([double]$item.Intensity) -or $item.Intensity -lt 0 -or $item.Intensity -gt 100 -or -not [double]::IsFinite([double]$item.GovernmentControl) -or $item.GovernmentControl -lt 0 -or $item.GovernmentControl -gt 100)) {
                throw 'Invalid conflict in save file.'
            }
            if ($entry.Name -in 'Missions', 'SpaceAssets' -and (-not $item.PowerId -or -not $Game.Powers.ContainsKey($item.PowerId) -or -not $item.Type -or -not $defs.ContainsKey($item.Type))) {
                throw "Invalid $($entry.Name) entry in save file."
            }
            if ($entry.Name -eq 'SpaceAssets' -and (-not $defs[$item.Type].asset -or [int]$item.EndDay -lt 1)) { throw 'Invalid space asset in save file.' }
            if ($entry.Name -eq 'Missions' -and ([int]$item.EndDay -lt 1 -or $item.Unit -ne $defs[$item.Type].unit -or [double]$item.Chance -lt 0 -or [double]$item.Chance -gt 1)) { throw 'Invalid mission in save file.' }
        }
        if ([int]$Game[$entry.Next] -lt 1) { throw "Invalid save counter '$($entry.Next)'." }
    }
}

function Get-ALPConflict {
    param([hashtable]$Game, [string]$CountryId)
    @($Game.Conflicts | Where-Object { $_.CountryId -eq $CountryId -and $_.Status -in 'Active', 'Ceasefire' } | Select-Object -First 1)[0]
}

function Start-ALPConflict {
    param([hashtable]$Game, [string]$CountryId, [string]$Source = 'Unrest')
    $country = $Game.Countries[$CountryId]
    $rules = (Get-ALPOperationsData).conflict
    if (-not $country -or $country.Owner -or (Get-ALPConflict $Game $CountryId)) { return $null }
    if (@($Game.Conflicts | Where-Object Status -in @('Active', 'Ceasefire')).Count -ge $rules.maxActive) { return $null }
    if ([int]$Game.ConflictCooldowns[$CountryId] -gt $Game.Day) { return $null }
    $conflict = @{
        Id = [int]$Game.NextConflictId; CountryId = $CountryId; Status = 'Active'; Source = $Source
        StartDay = $Game.Day; Intensity = 50.0; GovernmentControl = 50.0
        Factions = @('Government', 'Opposition'); Participants = @(); CeasefireDay = $null
    }
    $Game.NextConflictId++
    $Game.Conflicts.Add($conflict)
    Add-ALPLog $Game "Armed conflict has begun in $($country.Name)." 'Major'
    $conflict
}

function Get-ALPCommittedUnits {
    param([hashtable]$Game, [string]$PowerId, [string]$Unit)
    @($Game.Missions | Where-Object { $_.PowerId -eq $PowerId -and $_.Unit -eq $Unit }).Count
}

function Get-ALPSpaceAssetMod {
    param([hashtable]$Game, [string]$PowerId, [string]$Key)
    $count = @($Game.SpaceAssets | Where-Object { $_.PowerId -eq $PowerId -and $_.Type -eq $(switch ($Key) { 'research' { 'SpaceStation' } 'influenceIncome' { 'CommsSatellite' } default { '' } }) }).Count
    if ($Key -eq 'research') { return [Math]::Min(0.15, $count * 0.1) }
    if ($Key -eq 'influenceIncome') { return [Math]::Min(0.15, $count * 0.05) }
    0.0
}

function Get-ALPMissionPreview {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId,
        [Parameter(Mandatory)][string]$MissionId, [string]$Target, [string]$Faction, [int]$AssetId
    )
    $power = $Game.Powers[$PowerId]
    if (-not $power) { throw "Unknown power '$PowerId'." }
    $def = (Get-ALPOperationsData).ById[$MissionId]
    if (-not $def) { throw "Unknown mission '$MissionId'." }
    $reason = $null
    if ($Game.Over) { $reason = 'The game is over.' }
    elseif ($power.InfluencePoints -lt $def.ip) { $reason = "Needs $($def.ip) influence points." }
    elseif (@($Game.Missions | Where-Object PowerId -eq $PowerId).Count -ge 5) { $reason = 'At most five missions may be active.' }
    elseif ($def.category -in 'Space', 'SpaceCombat' -and @($power.CompletedProjects | Where-Object Id -eq 'Spaceport').Count -eq 0) { $reason = 'Requires a completed spaceport.' }
    elseif ($def.unit -and ([int]$power.Units[$def.unit] - (Get-ALPCommittedUnits $Game $PowerId $def.unit)) -lt 1) { $reason = "Requires an available $($def.unit) formation." }
    elseif ($def.category -eq 'Space' -and $def.asset -and (@($Game.SpaceAssets | Where-Object { $_.PowerId -eq $PowerId -and $_.Type -eq $def.asset }).Count + @($Game.Missions | Where-Object { $_.PowerId -eq $PowerId -and $_.Type -eq $MissionId }).Count) -ge 3) { $reason = 'Asset limit reached for this type.' }
    elseif ($def.category -eq 'Peacekeeping' -and -not (Get-ALPConflict $Game $Target)) { $reason = 'Select a country with an active conflict.' }
    elseif ($def.category -eq 'Peacekeeping' -and @($Game.Missions | Where-Object { $_.Type -eq 'Peacekeeping' -and $_.PowerId -eq $PowerId -and $_.Target -eq $Target }).Count) { $reason = 'Peacekeepers are already deployed there.' }
    elseif ($def.category -eq 'Military') {
        $conflict = Get-ALPConflict $Game $Target
        if ($conflict) {
            if ($Faction -notin $conflict.Factions) { $reason = 'Select Government or Opposition as the target faction.' }
        }
        elseif (-not $Target -or -not $Game.Powers.ContainsKey($Target) -or $Target -eq $PowerId) { $reason = 'Select an active conflict faction or another power.' }
        elseif ($Faction) { $reason = 'A faction can only be selected for an active conflict.' }
    }
    elseif ($def.category -eq 'SpaceCombat') {
        $asset = @($Game.SpaceAssets | Where-Object { $_.Id -eq $AssetId -and $_.PowerId -eq $Target -and $_.Type -in 'ReconSatellite', 'CommsSatellite' })[0]
        if (-not $asset -or $Target -eq $PowerId) { $reason = 'Select a rival satellite.' }
    }
    $recon = @($Game.SpaceAssets | Where-Object { $_.PowerId -eq $PowerId -and $_.Type -eq 'ReconSatellite' }).Count
    $chance = [double]$def.chance
    if ($def.category -in 'Military', 'Peacekeeping', 'SpaceCombat') { $chance += [Math]::Min(0.1, $recon * 0.05) }
    if ($def.category -eq 'Peacekeeping' -and (Get-ALPConflict $Game $Target)) { $chance -= [double](Get-ALPConflict $Game $Target).Intensity / 500 }
    [pscustomobject]@{
        Allowed = -not $reason; Reason = $reason; Name = $def.name; Days = [int]$def.days
        InfluenceCost = [int]$def.ip; Cost = [double]$power.Gdp * [double]$def.costPct / 100
        Upkeep = [double]$power.Gdp * [double]$def.upkeepPct / 100
        Chance = [ALPMath]::Clamp($chance, 0.05, 0.95); Unit = $def.unit; Description = $def.description
    }
}

function Start-ALPMission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId,
        [Parameter(Mandatory)][string]$MissionId, [string]$Target, [string]$Faction, [int]$AssetId
    )
    $preview = Get-ALPMissionPreview @PSBoundParameters
    if (-not $preview.Allowed) { return [pscustomobject]@{ Success = $false; Message = $preview.Reason } }
    $def = (Get-ALPOperationsData).ById[$MissionId]
    $power = $Game.Powers[$PowerId]
    $power.InfluencePoints -= $preview.InfluenceCost
    $power.Treasury -= $preview.Cost
    $mission = @{
        Id = [int]$Game.NextMissionId; Type = $MissionId; PowerId = $PowerId; Target = $Target
        Faction = $Faction; AssetId = $AssetId; Unit = $def.unit; StartDay = $Game.Day
        EndDay = $Game.Day + [int]$def.days; Chance = $preview.Chance
    }
    $Game.NextMissionId++
    $Game.Missions.Add($mission)
    $conflict = if ($Target) { Get-ALPConflict $Game $Target } else { $null }
    if ($conflict) {
        $role = if ($MissionId -eq 'Peacekeeping') { 'Peacekeeping' } elseif ($Faction) { "Against $Faction" } else { $null }
        if ($role -and -not @($conflict.Participants | Where-Object { $_.PowerId -eq $PowerId -and $_.Role -eq $role }).Count) {
            $conflict.Participants += @{ PowerId = $PowerId; Role = $role }
        }
    }
    if ($def.category -eq 'SpaceCombat') { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 5), 0, 100) }
    elseif ($def.category -eq 'Military') { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + $(if ($Game.Powers.ContainsKey($Target)) { 8 } else { 3 })), 0, 100) }
    Add-ALPLog $Game "$($power.ShortName) started $($def.name.ToLower())." $(if ($power.IsPlayer) { 'Action' } else { 'Info' }) $PowerId
    [pscustomobject]@{ Success = $true; Message = "$($def.name) started; expected in $($def.days) days."; MissionId = $mission.Id }
}

function Stop-ALPMission {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][int]$MissionId)
    $mission = @($Game.Missions | Where-Object { $_.Id -eq $MissionId -and $_.PowerId -eq $PowerId })[0]
    if (-not $mission) { return [pscustomobject]@{ Success = $false; Message = 'Mission not found.' } }
    [void]$Game.Missions.Remove($mission)
    Add-ALPLog $Game "$($Game.Powers[$PowerId].ShortName) cancelled mission $MissionId; spent resources are not refunded." 'Info' $PowerId
    [pscustomobject]@{ Success = $true; Message = 'Mission cancelled; committed forces are available and spent resources are not refunded.' }
}

function Remove-ALPSpaceAsset {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Game, [Parameter(Mandatory)][string]$PowerId, [Parameter(Mandatory)][int]$AssetId)
    $asset = @($Game.SpaceAssets | Where-Object { $_.Id -eq $AssetId -and $_.PowerId -eq $PowerId })[0]
    if (-not $asset) { return [pscustomobject]@{ Success = $false; Message = 'Space asset not found.' } }
    [void]$Game.SpaceAssets.Remove($asset)
    Add-ALPLog $Game "$($Game.Powers[$PowerId].ShortName) decommissioned $($asset.Type) #$AssetId." 'Info' $PowerId
    [pscustomobject]@{ Success = $true; Message = 'Space asset decommissioned; upkeep and benefits have ended.' }
}

function Complete-ALPMission {
    param([hashtable]$Game, [hashtable]$Mission)
    $power = $Game.Powers[$Mission.PowerId]
    $def = (Get-ALPOperationsData).ById[$Mission.Type]
    $conflict = Get-ALPConflict $Game $Mission.Target
    $asset = if ($Mission.Type -eq 'AntiSatellite') { @($Game.SpaceAssets | Where-Object { $_.Id -eq $Mission.AssetId -and $_.PowerId -eq $Mission.Target })[0] } else { $null }
    if (($def.category -eq 'Peacekeeping' -and -not $conflict) -or ($def.category -eq 'Military' -and -not $conflict -and -not $Game.Powers.ContainsKey($Mission.Target)) -or ($Mission.Type -eq 'AntiSatellite' -and -not $asset)) {
        Add-ALPLog $Game "$($def.name) ended: its target is no longer available." 'Info' $Mission.PowerId
        [void]$Game.Missions.Remove($Mission)
        return
    }
    $success = (Get-ALPRandom $Game) -lt [double]$Mission.Chance
    if ($success) {
        if ($def.asset) {
            $Game.SpaceAssets.Add(@{ Id = [int]$Game.NextAssetId; Type = $def.asset; PowerId = $Mission.PowerId; EndDay = $Game.Day + [int]$def.lifespan })
            $Game.NextAssetId++
        }
        switch ($Mission.Type) {
            'ScienceMission' { if ($power.CurrentResearch) { $power.ResearchProgress += 25 } else { Add-ALPTechBonus $power 0.05 } }
            'PrestigeMission' { $power.Approval = [ALPMath]::Clamp(($power.Approval + 3), 0, 100); Add-ALPTemporaryModifier $Game $power.Id 'influenceIncome' 0.1 365 'Space mission' }
            'AntiSatellite' { [void]$Game.SpaceAssets.Remove($asset); $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 5), 0, 100) }
            { $_ -in 'Airstrike', 'SpecialForces' } {
                if ($conflict) {
                    $change = if ($Mission.Faction -eq 'Government') { -8 } else { 8 }
                    $conflict.GovernmentControl = [ALPMath]::Clamp(($conflict.GovernmentControl + $change), 0, 100)
                    $conflict.Intensity = [ALPMath]::Clamp(($conflict.Intensity + 5), 0, 100)
                    if ($conflict.Status -eq 'Ceasefire') {
                        $conflict.Status = 'Active'
                        $conflict.CeasefireDay = $null
                        Add-ALPLog $Game "Fighting resumed in $($Game.Countries[$conflict.CountryId].Name)." 'Major'
                    }
                }
                else {
                    $rival = $Game.Powers[$Mission.Target]
                    $rival.Readiness = [ALPMath]::Clamp(($rival.Readiness - 6), 0, 100)
                    $rival.Equipment = [ALPMath]::Clamp(($rival.Equipment - 3), 0, 100)
                }
            }
            'Peacekeeping' { $Game.Tension = [ALPMath]::Clamp(($Game.Tension - 1), 0, 100) }
        }
    }
    else {
        if ($def.unit) { $power.Readiness = [ALPMath]::Clamp(($power.Readiness - 4), 0, 100) }
        if ($def.category -in 'Military', 'SpaceCombat') { $Game.Tension = [ALPMath]::Clamp(($Game.Tension + 2), 0, 100) }
    }
    $result = if ($success) { 'succeeded' } else { 'failed' }
    Add-ALPLog $Game "$($power.ShortName): $($def.name) $result." $(if ($power.IsPlayer) { 'Major' } else { 'Info' }) $power.Id
    [void]$Game.Missions.Remove($Mission)
}

function Update-ALPOperationsDay {
    param([hashtable]$Game)
    $rules = (Get-ALPOperationsData).conflict
    if (($Game.Day % 7) -eq 0) {
        foreach ($id in (Get-ALPCountryOrder $Game)) {
            $country = $Game.Countries[$id]
            if (-not $country.Owner -and $country.Unrest -ge $rules.unrestThreshold -and -not (Get-ALPConflict $Game $id)) {
                $Game.ConflictUnrestDays[$id] = [int]$Game.ConflictUnrestDays[$id] + 7
                if ($Game.ConflictUnrestDays[$id] -ge $rules.sustainedDays) { [void](Start-ALPConflict $Game $id) }
            }
            else { $Game.ConflictUnrestDays[$id] = 0 }
        }
    }
    foreach ($conflict in @($Game.Conflicts | Where-Object Status -in @('Active', 'Ceasefire') | Sort-Object Id)) {
        $country = $Game.Countries[$conflict.CountryId]
        if ($country.Owner -or $Game.Day -ge ([int]$conflict.StartDay + [int]$rules.durationDays) -or ($conflict.Status -eq 'Ceasefire' -and $Game.Day -ge ($conflict.CeasefireDay + 90)) -or $conflict.GovernmentControl -le 5 -or $conflict.GovernmentControl -ge 95) {
            $conflict.Status = 'Resolved'
            $Game.ConflictCooldowns[$conflict.CountryId] = $Game.Day + [int]$rules.cooldownDays
            Add-ALPLog $Game "The conflict in $($country.Name) has ended." 'Major'
            continue
        }
        if ($conflict.Status -eq 'Active' -and $conflict.Intensity -le 20) {
            $conflict.Status = 'Ceasefire'
            $conflict.CeasefireDay = $Game.Day
            Add-ALPLog $Game "A ceasefire has begun in $($country.Name)." 'Major'
        }
        if (($Game.Day % 7) -eq 0) {
            $peacekeepers = @($Game.Missions | Where-Object { $_.Type -eq 'Peacekeeping' -and $_.Target -eq $conflict.CountryId }).Count
            if ($conflict.Status -eq 'Active') {
                $conflict.Intensity = [ALPMath]::Clamp(($conflict.Intensity + (Get-ALPRandom $Game) - 0.45 - [Math]::Min(2, $peacekeepers) * 0.7), 0, 100)
                $country.Unrest = [ALPMath]::Clamp(($country.Unrest + 0.25 - [Math]::Min(2, $peacekeepers) * 0.2), 0, 100)
                $country.Stability = [ALPMath]::Clamp(($country.Stability - 0.15), 0, 100)
            }
        }
    }
    foreach ($asset in @($Game.SpaceAssets | Sort-Object Id)) {
        $def = (Get-ALPOperationsData).ById[$asset.Type]
        $power = $Game.Powers[$asset.PowerId]
        $power.Treasury -= $power.Gdp * [double]$def.upkeepPct / 100 / 365
        if ($Game.Day -ge $asset.EndDay) {
            [void]$Game.SpaceAssets.Remove($asset)
            Add-ALPLog $Game "$($power.ShortName): $($def.name) reached the end of its service life." 'Info' $power.Id
        }
    }
    foreach ($mission in @($Game.Missions | Sort-Object Id)) {
        $def = (Get-ALPOperationsData).ById[$mission.Type]
        $power = $Game.Powers[$mission.PowerId]
        if ($def.category -eq 'Peacekeeping' -and -not (Get-ALPConflict $Game $mission.Target)) {
            [void]$Game.Missions.Remove($mission)
            Add-ALPLog $Game "$($power.ShortName): peacekeepers returned after the conflict ended." 'Info' $power.Id
            continue
        }
        if ($def.category -eq 'Military' -and $mission.Faction -and -not (Get-ALPConflict $Game $mission.Target)) {
            [void]$Game.Missions.Remove($mission)
            Add-ALPLog $Game "$($power.ShortName): mission cancelled because the conflict ended." 'Info' $power.Id
            continue
        }
        if ($mission.Type -eq 'AntiSatellite' -and -not @($Game.SpaceAssets | Where-Object { $_.Id -eq $mission.AssetId -and $_.PowerId -eq $mission.Target }).Count) {
            [void]$Game.Missions.Remove($mission)
            Add-ALPLog $Game "$($power.ShortName): anti-satellite operation cancelled because its target is gone." 'Info' $power.Id
            continue
        }
        if ($def.category -eq 'Peacekeeping') { $power.Treasury -= $power.Gdp * [double]$def.upkeepPct / 100 / 365 }
        if ($Game.Day -ge $mission.EndDay) { Complete-ALPMission $Game $mission }
    }
}

function Invoke-ALPAIOperations {
    param([hashtable]$Game, [hashtable]$Power)
    if ((Get-ALPDebtRatio $Power) -gt 1.0 -or $Power.InfluencePoints -lt 25) { return }
    $hasPort = @($Power.CompletedProjects | Where-Object Id -eq 'Spaceport').Count -gt 0
    if (-not $hasPort -and (Get-ALPRandom $Game) -lt 0.02 -and -not (Test-ALPProject $Game $Power 'Spaceport')) {
        [void](Start-ALPProject $Game $Power.Id 'Spaceport')
    }
    if ($hasPort -and (Get-ALPRandom $Game) -lt 0.035) {
        $type = Get-ALPRandomItem $Game @('ReconSatellite', 'CommsSatellite', 'SpaceStation', 'ScienceMission', 'PrestigeMission')
        $preview = Get-ALPMissionPreview $Game $Power.Id $type
        if ($preview.Allowed) { [void](Start-ALPMission $Game $Power.Id $type) }
    }
    $conflicts = @($Game.Conflicts | Where-Object Status -eq 'Active' | Sort-Object Id)
    if ($conflicts.Count -and (Get-ALPRandom $Game) -lt 0.05) {
        $conflict = Get-ALPRandomItem $Game $conflicts
        $type = if ($Game.Tension -gt 60 -or [double]$Power.Ai.risk -lt 0.5) { 'Peacekeeping' } elseif ((Get-ALPRandom $Game) -lt 0.5) { 'Airstrike' } else { 'SpecialForces' }
        $faction = if ($type -ne 'Peacekeeping') { 'Opposition' } else { '' }
        $preview = Get-ALPMissionPreview $Game $Power.Id $type $conflict.CountryId $faction
        if ($preview.Allowed) { [void](Start-ALPMission $Game $Power.Id $type $conflict.CountryId $faction) }
    }
    $assets = @($Game.SpaceAssets | Where-Object { $_.PowerId -ne $Power.Id -and $_.Type -in 'ReconSatellite', 'CommsSatellite' } | Sort-Object Id)
    if ($hasPort -and $assets.Count -and $Game.Tension -lt 55 -and [double]$Power.Ai.risk -gt 0.6 -and (Get-ALPRandom $Game) -lt 0.005) {
        $asset = Get-ALPRandomItem $Game $assets
        $preview = Get-ALPMissionPreview $Game $Power.Id 'AntiSatellite' $asset.PowerId '' $asset.Id
        if ($preview.Allowed) { [void](Start-ALPMission $Game $Power.Id 'AntiSatellite' $asset.PowerId '' $asset.Id) }
    }
    $rivals = @(Get-ALPRivals $Game $Power.Id)
    if ($rivals.Count -and $Game.Tension -lt 45 -and [double]$Power.Ai.risk -ge 0.65 -and (Get-ALPRandom $Game) -lt 0.003) {
        $target = Get-ALPRandomItem $Game $rivals
        $type = Get-ALPRandomItem $Game @('Airstrike', 'SpecialForces')
        $preview = Get-ALPMissionPreview $Game $Power.Id $type $target
        if ($preview.Allowed) { [void](Start-ALPMission $Game $Power.Id $type $target) }
    }
}
