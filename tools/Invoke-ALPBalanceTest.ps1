[CmdletBinding()]
param(
    [ValidateSet('SOV', 'USA', 'GBR', 'CHN', 'IND', 'EUR', 'BRA', 'BND')]
    [string[]]$PowerIds = @('SOV', 'USA', 'GBR', 'CHN', 'IND', 'EUR', 'BRA', 'BND'),
    [int[]]$Seeds = @(1, 7, 21),
    [ValidateRange(1, 50)]
    [int]$Years = 10,
    [string]$OutPath
)

$modulePath = Join-Path $PSScriptRoot '..\ALongPeace.psd1'
Import-Module $modulePath -Force
$results = [System.Collections.Generic.List[object]]::new()

foreach ($powerId in $PowerIds) {
    foreach ($seed in $Seeds) {
        $game = New-ALPGame -PlayerId $powerId -Seed $seed
        $violations = [System.Collections.Generic.List[string]]::new()
        $samples = [System.Collections.Generic.List[object]]::new()
        $started = [datetime]::UtcNow

        for ($year = 1; $year -le $Years -and -not $game.Over; $year++) {
            Invoke-ALPDays -Game $game -Days 365
            foreach ($power in $game.Powers.Values) {
                foreach ($name in 'Gdp', 'Approval', 'Elite', 'Stability', 'Inflation', 'Unemployment', 'Readiness', 'Tech', 'Treasury') {
                    $value = [double]$power[$name]
                    if (-not [double]::IsFinite($value)) {
                        $violations.Add("${powerId}/${seed} year ${year}: ${name} is not finite")
                    }
                }
                foreach ($name in 'Approval', 'Elite', 'Stability', 'Readiness') {
                    $value = [double]$power[$name]
                    if ($value -lt 0 -or $value -gt 100) {
                        $violations.Add("${powerId}/${seed} year ${year}: ${name}=$value")
                    }
                }
            }
            if ($year -in 1, 5, 10, 25, 50) {
                $player = $game.Powers[$powerId]
                $debtRatio = if ([double]$player.Gdp -gt 0) {
                    [Math]::Max(0, -[double]$player.Treasury) / [double]$player.Gdp
                }
                else { 0 }
                $samples.Add([pscustomobject]@{
                    Year = $year
                    Gdp = [Math]::Round([double]$player.Gdp, 3)
                    DebtRatio = [Math]::Round([double]$debtRatio, 4)
                    Inflation = [Math]::Round([double]$player.Inflation, 3)
                    Stability = [Math]::Round([double]$player.Stability, 3)
                    Rank = [int]$player.Rank
                    Tension = [Math]::Round([double]$game.Tension, 3)
                })
            }
        }

        $elapsed = ([datetime]::UtcNow - $started).TotalSeconds
        $results.Add([pscustomobject]@{
            PowerId = $powerId
            Seed = $seed
            RequestedYears = $Years
            CompletedYears = [int][Math]::Floor($game.Day / 365)
            Over = [bool]$game.Over
            EndReason = $game.EndReason
            FinalRank = [int]$game.Powers[$powerId].Rank
            FinalGdp = [Math]::Round([double]$game.Powers[$powerId].Gdp, 3)
            Tension = [Math]::Round([double]$game.Tension, 3)
            Violations = @($violations)
            Samples = @($samples)
            ElapsedSeconds = [Math]::Round($elapsed, 3)
        })
    }
}

$report = [pscustomobject]@{
    GeneratedAt = [datetime]::UtcNow.ToString('o')
    Years = $Years
    PowerCount = $PowerIds.Count
    SeedCount = $Seeds.Count
    Results = @($results)
}

if ($OutPath) {
    $report | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $OutPath -Encoding utf8
}

$report.Results | Format-Table PowerId, Seed, RequestedYears, CompletedYears, Over, EndReason, FinalRank, FinalGdp, Tension, ElapsedSeconds -AutoSize
if (@($results | Where-Object { $_.Violations.Count -gt 0 }).Count -gt 0) {
    throw 'One or more balance invariants failed.'
}
