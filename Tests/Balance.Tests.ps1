BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\ALongPeace.psd1') -Force
}

Describe 'Long-run simulation invariants' -Tag 'Balance' {
    It 'Keeps every state in bounds for one year across all powers' -TestCases @(
        @{ Id = 'SOV' }, @{ Id = 'USA' }, @{ Id = 'GBR' }, @{ Id = 'CHN' },
        @{ Id = 'IND' }, @{ Id = 'EUR' }, @{ Id = 'BRA' }, @{ Id = 'BND' }
    ) {
        param($Id)

        $game = New-ALPGame -PlayerId $Id -Seed 11
        Invoke-ALPDays -Game $game -Days 365
        foreach ($power in $game.Powers.Values) {
            foreach ($name in 'Gdp', 'Approval', 'Elite', 'Stability', 'Inflation', 'Unemployment', 'Readiness', 'Tech') {
                [double]::IsFinite([double]$power[$name]) | Should -BeTrue -Because "$Id $name should be finite"
            }
            foreach ($name in 'Approval', 'Elite', 'Stability', 'Readiness') {
                [double]$power[$name] | Should -BeGreaterOrEqual 0
                [double]$power[$name] | Should -BeLessOrEqual 100
            }
        }
    }

    It 'Runs ten years deterministically for the same seed' {
        $a = New-ALPGame -PlayerId USA -Seed 123
        $b = New-ALPGame -PlayerId USA -Seed 123
        Invoke-ALPDays -Game $a -Days (365 * 10)
        Invoke-ALPDays -Game $b -Days (365 * 10)

        $b.Rng | Should -Be $a.Rng
        $b.Tension | Should -Be $a.Tension
        $b.Powers.USA.Gdp | Should -Be $a.Powers.USA.Gdp
        $b.Powers.USA.Stability | Should -BeGreaterOrEqual 0
        $b.Powers.USA.Stability | Should -BeLessOrEqual 100
    }
}
