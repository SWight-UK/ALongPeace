$script:ALPMissionClick = {
    param($s, $e)
    $t = $s.Tag
    $g = $script:UI.Game
    if ($t.Cancel) {
        $result = Stop-ALPMission -Game $g -PowerId $g.PlayerId -MissionId $t.Cancel
    }
    elseif ($t.Decommission) {
        $result = Remove-ALPSpaceAsset -Game $g -PowerId $g.PlayerId -AssetId $t.Decommission
    }
    else {
        $preview = Get-ALPMissionPreview -Game $g -PowerId $g.PlayerId -MissionId $t.Type -Target $t.Target -Faction $t.Faction -AssetId $t.AssetId
        if (-not $preview.Allowed) { Show-ALPStatus $preview.Reason '#F4A6A6'; Update-ALPUI -Full; return }
        $prompt = "$($preview.Name)`n`nCost: $(Format-ALPMoney $preview.Cost), $($preview.InfluenceCost) IP.`nDuration: $($preview.Days) days. Success chance: $([Math]::Round($preview.Chance * 100))%.`n$($preview.Description)"
        if ($t.Target) { $prompt += "`nTarget: $($t.Target)$(if ($t.Faction) { " - $($t.Faction)" })$(if ($t.AssetId) { " - asset #$($t.AssetId)" })." }
        if ($preview.Unit) { $prompt += "`nCommits one $($preview.Unit) formation." }
        if ($preview.Upkeep -gt 0) { $prompt += "`nUpkeep: $(Format-ALPMoney $preview.Upkeep)/year." }
        if ($t.Type -in 'Airstrike', 'SpecialForces', 'AntiSatellite') { $prompt += "`n`nThis operation raises world tension and may cause escalation." }
        if ([System.Windows.MessageBox]::Show($script:UI.Window, $prompt, 'Confirm mission', 'YesNo', 'Warning') -ne 'Yes') { return }
        $result = Start-ALPMission -Game $g -PowerId $g.PlayerId -MissionId $t.Type -Target $t.Target -Faction $t.Faction -AssetId $t.AssetId
    }
    Show-ALPStatus $result.Message $(if ($result.Success) { '#8EC5FF' } else { '#F4A6A6' })
    Update-ALPUI -Full
}

function New-UIMissionButton {
    param([hashtable]$Game, [string]$Type, [string]$Target, [string]$Faction, [int]$AssetId, [string]$Label)
    $preview = Get-ALPMissionPreview -Game $Game -PowerId $Game.PlayerId -MissionId $Type -Target $Target -Faction $Faction -AssetId $AssetId
    $tip = "$($preview.Description)`nCost: $(Format-ALPMoney $preview.Cost), $($preview.InfluenceCost) IP. Duration: $($preview.Days) days. Success chance: $([Math]::Round($preview.Chance * 100))%."
    if ($preview.Unit) { $tip += "`nCommits one $($preview.Unit) formation." }
    if ($preview.Upkeep -gt 0) { $tip += "`nOngoing upkeep: $(Format-ALPMoney $preview.Upkeep)/year." }
    if ($Type -eq 'AntiSatellite') { $tip += "`nRaises tension on launch and possibly on completion." }
    if ($Type -in 'Airstrike', 'SpecialForces') { $tip += "`nRaises world tension; direct attacks on powers are especially dangerous." }
    if ($preview.Reason) { $tip += "`nUnavailable: $($preview.Reason)" }
    $text = if ($Label) { $Label } else { $preview.Name }
    New-UIButton "$text ($($preview.InfluenceCost) IP)" @{ Type = $Type; Target = $Target; Faction = $Faction; AssetId = $AssetId } $script:ALPMissionClick $tip $preview.Allowed
}

function Add-UIActiveMissions {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game, [string[]]$Categories)
    $defs = (Get-ALPOperationsData).ById
    $missions = @($Game.Missions | Where-Object { $_.PowerId -eq $Game.PlayerId -and $defs[$_.Type].category -in $Categories } | Sort-Object Id)
    if (-not $missions.Count) { return }
    [void]$Panel.Children.Add((New-UIHeader 'Active missions'))
    foreach ($mission in $missions) {
        $def = $defs[$mission.Type]
        $target = if ($mission.Target) { " - $($mission.Target) $($mission.Faction)" } else { '' }
        $wrap = New-UIWrap
        [void]$wrap.Children.Add((New-UIText "$($def.name)$target`: $([Math]::Max(0, $mission.EndDay - $Game.Day)) days" -Color '#A9B6C3'))
        [void]$wrap.Children.Add((New-UIButton 'Cancel / recall' @{ Cancel = $mission.Id } $script:ALPMissionClick 'Releases forces; money and influence already spent are not refunded.'))
        [void]$Panel.Children.Add($wrap)
    }
}

function Add-UISpaceOperations {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game)
    [void]$Panel.Children.Add((New-UIHeader 'Space programme'))
    [void]$Panel.Children.Add((New-UIText 'A completed spaceport is required for launches and anti-satellite operations.' -Color '#A9B6C3'))
    $wrap = New-UIWrap
    foreach ($type in 'ReconSatellite', 'CommsSatellite', 'SpaceStation', 'ScienceMission', 'PrestigeMission') {
        [void]$wrap.Children.Add((New-UIMissionButton $Game $type))
    }
    [void]$Panel.Children.Add($wrap)
    foreach ($asset in @($Game.SpaceAssets | Where-Object PowerId -eq $Game.PlayerId | Sort-Object Id)) {
        $assetRow = New-UIWrap
        [void]$assetRow.Children.Add((New-UIText "$($asset.Type) #$($asset.Id) - $($asset.EndDay - $Game.Day) days remaining" -Color '#9BE0B0'))
        [void]$assetRow.Children.Add((New-UIButton 'Decommission' @{ Decommission = $asset.Id } $script:ALPMissionClick 'Ends upkeep and benefits immediately.'))
        [void]$Panel.Children.Add($assetRow)
    }
    Add-UIActiveMissions $Panel $Game @('Space', 'SpaceCombat')
}

function Add-UIConflictOperations {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game, [string]$CountryId)
    $conflict = Get-ALPConflict $Game $CountryId
    if (-not $conflict) { return }
    [void]$Panel.Children.Add((New-UIHeader 'Active conflict'))
    [void]$Panel.Children.Add((New-UIText "$($conflict.Status): government control $([Math]::Round($conflict.GovernmentControl))%; intensity $([Math]::Round($conflict.Intensity))." -Color '#FFA94D'))
    $wrap = New-UIWrap
    [void]$wrap.Children.Add((New-UIMissionButton $Game 'Peacekeeping' $CountryId))
    foreach ($faction in $conflict.Factions) {
        foreach ($type in 'Airstrike', 'SpecialForces') {
            [void]$wrap.Children.Add((New-UIMissionButton $Game $type $CountryId $faction 0 "$type against $faction"))
        }
    }
    [void]$Panel.Children.Add($wrap)
}

function Add-UIRivalOperations {
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game, [string]$RivalId)
    $wrap = New-UIWrap
    foreach ($type in 'Airstrike', 'SpecialForces') {
        [void]$wrap.Children.Add((New-UIMissionButton $Game $type $RivalId))
    }
    foreach ($asset in @($Game.SpaceAssets | Where-Object { $_.PowerId -eq $RivalId -and $_.Type -in 'ReconSatellite', 'CommsSatellite' } | Sort-Object Id)) {
        [void]$wrap.Children.Add((New-UIMissionButton $Game 'AntiSatellite' $RivalId '' $asset.Id "Attack $($asset.Type) #$($asset.Id)"))
    }
    [void]$Panel.Children.Add($wrap)
}
