function Get-ALPYearSnapshot {
    param([hashtable]$Game)
    $snap = @{ Tension = $Game.Tension; Powers = @{} }
    $sphere = @{}
    foreach ($c in $Game.Countries.Values) { if (-not $c.Owner -and $c.AlignedTo) { $sphere[$c.AlignedTo] = [int]$sphere[$c.AlignedTo] + 1 } }
    foreach ($p in $Game.Powers.Values) {
        $snap.Powers[$p.Id] = @{
            Gdp = $p.Gdp; Approval = $p.Approval; Stability = $p.Stability; Elite = $p.Elite; Rank = $p.Rank; Score = $p.Score
            Strength = (Get-ALPEffectiveStrength $Game $p); Tech = $p.Tech; Debt = (Get-ALPDebtRatio $p); Sphere = [int]$sphere[$p.Id]
            Inflation = $p.Inflation; Unemployment = $p.Unemployment
        }
    }
    $snap
}

function Format-ALPChange {
    param([double]$Now, [double]$Before, [int]$Digits = 0, [string]$Suffix = '')
    $d = [Math]::Round($Now - $Before, $Digits)
    if ($d -eq 0) { $d = 0 }
    $sign = if ($d -gt 0) { '+' } elseif ($d -lt 0) { '' } else { '+' }
    "$([Math]::Round($Now, $Digits))$Suffix ($sign$d)"
}

function Get-ALPYearReport {
    <#
    .SYNOPSIS
        Builds the player's end-of-year summary comparing the new snapshot with the previous one.
    #>
    param([hashtable]$Game, [hashtable]$Previous, [hashtable]$Current, [int]$Year)
    $id = $Game.PlayerId
    $p = $Game.Powers[$id]
    $a = $Previous.Powers[$id]
    $b = $Current.Powers[$id]
    $growth = if ($a.Gdp -gt 0) { ($b.Gdp / $a.Gdp - 1) * 100 } else { 0 }
    $lines = [System.Collections.Generic.List[string]]::new()
    $rankNote = if ($b.Rank -lt $a.Rank) { 'up from' } elseif ($b.Rank -gt $a.Rank) { 'down from' } else { 'unchanged from' }
    $lines.Add("World rank: #$($b.Rank) ($rankNote #$($a.Rank)), score $(Format-ALPChange $b.Score $a.Score 1)")
    $lines.Add("Economy: GDP $(Format-ALPMoney $b.Gdp) ($([Math]::Round($growth, 1))% growth), inflation $([Math]::Round($b.Inflation, 1))%, unemployment $([Math]::Round($b.Unemployment, 1))%")
    $lines.Add("Public debt: $([Math]::Round($b.Debt * 100))% of GDP (was $([Math]::Round($a.Debt * 100))%)")
    $lines.Add("Approval $(Format-ALPChange $b.Approval $a.Approval), elite support $(Format-ALPChange $b.Elite $a.Elite), stability $(Format-ALPChange $b.Stability $a.Stability)")
    $lines.Add("Military strength $(Format-ALPChange $b.Strength $a.Strength), technology $(Format-ALPChange $b.Tech $a.Tech 2)")
    $lines.Add("Sphere of influence: $($b.Sphere) aligned countries (was $($a.Sphere))")
    $lines.Add("World tension: $(Format-ALPChange $Current.Tension $Previous.Tension)")
    $lines.Add('')
    $top = @($Game.Rankings | Select-Object -First 3 | ForEach-Object { "#$($_.Rank) $($_.Name)" }) -join ', '
    $lines.Add("Leading powers: $top")
    $verdict = if ($b.Rank -lt $a.Rank -and $b.Approval -ge $a.Approval) { 'A good year. Your rivals will be studying your methods.' }
    elseif ($b.Rank -gt $a.Rank) { 'A difficult year. The world has noticed.' }
    elseif ($b.Approval -lt 40) { 'The people are restless. Next year must be better.' }
    else { 'A year of steady government.' }
    $lines.Add($verdict)
    $agenda = if ($p.Government -eq 'Democracy') { 'The State of the Union address is due' } else { 'The Party Congress is convening' }
    $lines.Add('')
    $lines.Add("$agenda - choose the government's priorities for $($Year + 1).")
    [pscustomobject]@{ Year = $Year; Title = "$Year in review - $($p.Name)"; Text = ($lines -join "`n") }
}

function Invoke-ALPYearEnd {
    <#
    .SYNOPSIS
        Runs on 1 January: snapshots the year, prepares the player's report and opens each power's annual agenda.
    #>
    param([hashtable]$Game)
    Update-ALPRankings $Game
    $year = (Get-ALPDate $Game).Year - 1
    $current = Get-ALPYearSnapshot $Game
    $previous = if ($Game.YearStats) { $Game.YearStats } else { $current }
    $Game.YearReport = Get-ALPYearReport $Game $previous $current $year
    $Game.YearStats = $current
    Add-ALPLog $Game "The year $year has ended. $($Game.Powers[$Game.PlayerId].ShortName) ranks #$($Game.Powers[$Game.PlayerId].Rank)." 'Major' $Game.PlayerId

    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $power = $Game.Powers[$id]
        $templateId = if ($power.Government -eq 'Democracy') { 'StateOfTheUnion' } else { 'PartyCongress' }
        $crisis = New-ALPCrisis $Game $power -TemplateId $templateId
        if (-not $crisis) { continue }
        if ($power.IsPlayer) {
            $Game.ActiveCrises.Add($crisis)
            Add-ALPLog $Game $crisis.Title 'Crisis' $id
        }
        else {
            [void](Resolve-ALPCrisisInstance $Game $crisis (Select-ALPCrisisOption $Game $crisis))
        }
    }
}
