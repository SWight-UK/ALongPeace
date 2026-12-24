BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\ALongPeace.psd1') -Force
}

Describe 'Game data' {
    It 'loads eight playable powers with valid members' {
        InModuleScope ALongPeace {
            $data = Get-ALPData
            $data.Powers.Count | Should -Be 8
            $ids = @($data.World | ForEach-Object { $_.id })
            foreach ($p in $data.Powers) {
                @($p.members).Count | Should -BeGreaterThan 0
                foreach ($m in $p.members) { $ids | Should -Contain $m }
            }
        }
    }

    It 'has no member state claimed by two powers' {
        InModuleScope ALongPeace {
            $all = @((Get-ALPData).Powers | ForEach-Object { $_.members })
            ($all | Group-Object | Where-Object Count -gt 1) | Should -BeNullOrEmpty
        }
    }

    It 'has research prerequisites that exist' {
        InModuleScope ALongPeace {
            $data = Get-ALPData
            foreach ($r in $data.Research) {
                foreach ($req in $r.requires) { $data.ResearchById.ContainsKey($req) | Should -BeTrue -Because "$($r.id) requires $req" }
                $r.field | Should -BeIn 'Economy', 'Domestic', 'Military'
            }
        }
    }

    It 'has policy exclusions that reference real policies' {
        InModuleScope ALongPeace {
            $data = Get-ALPData
            foreach ($pair in $data.PolicyExclusions) { foreach ($id in $pair) { $data.PolicyById.ContainsKey($id) | Should -BeTrue } }
            foreach ($p in $data.Policies) { $p.category | Should -BeIn 'Economic', 'Domestic', 'Scientific', 'Military', 'Diplomatic' }
        }
    }

    It 'has crises with valid options and default' {
        InModuleScope ALongPeace {
            foreach ($t in (Get-ALPData).Crises) {
                $t.options.Count | Should -BeGreaterThan 1 -Because $t.id
                $d = Get-ALPCrisisDefaultIndex $t
                $d | Should -BeLessThan $t.options.Count
                foreach ($o in $t.options) {
                    if ($null -ne $o.chance) { ($null -ne $o.success -and $null -ne $o.failure) | Should -BeTrue -Because "$($t.id)/$($o.label)" }
                }
            }
        }
    }
}

Describe 'Map projection' {
    It 'projects the flat map centre to the middle' {
        InModuleScope ALongPeace {
            $p = Convert-ALPLatLonToMap -Lat 0 -Lon 0 -Mode Flat -Width 1000 -Height 500
            $p.X | Should -BeGreaterThan 495
            $p.X | Should -BeLessThan 505
            $p.Visible | Should -BeTrue
        }
    }

    It 'hides the far side of the globe' {
        InModuleScope ALongPeace {
            (Convert-ALPLatLonToMap -Lat 0 -Lon 180 -Mode Globe -CenterLat 0 -CenterLon 0).Visible | Should -BeFalse
            (Convert-ALPLatLonToMap -Lat 10 -Lon 10 -Mode Globe -CenterLat 0 -CenterLon 0).Visible | Should -BeTrue
        }
    }

    It 'finds countries by coordinate' -TestCases @(
        @{ Lat = 55.75; Lon = 37.62; Id = 'RUS' }
        @{ Lat = -15.8; Lon = -47.9; Id = 'BRA' }
        @{ Lat = 39.9; Lon = 116.4; Id = 'CHN' }
    ) {
        InModuleScope ALongPeace -Parameters $_ { Find-ALPCountryAt $Lat $Lon | Should -Be $Id }
    }

    It 'returns nothing in open ocean' {
        InModuleScope ALongPeace { Find-ALPCountryAt -30 -140 | Should -BeNullOrEmpty }
    }
}

Describe 'New game' {
    It 'starts as <Id>' -TestCases @('SOV', 'USA', 'GBR', 'CHN', 'IND', 'EUR', 'BRA', 'BND' | ForEach-Object { @{ Id = $_ } }) {
        $g = New-ALPGame -PlayerId $Id -Seed 3
        $g.PlayerId | Should -Be $Id
        $g.Powers[$Id].IsPlayer | Should -BeTrue
        $g.Powers.Count | Should -Be 8
        $g.Countries.Count | Should -BeGreaterThan 150
        $g.Rankings.Count | Should -Be 8
        $g.Powers[$Id].Gdp | Should -BeGreaterThan 0
    }
}

Describe 'Simulation' {
    It 'runs a year without errors or nuclear war' {
        $g = New-ALPGame -PlayerId USA -Seed 11
        { Invoke-ALPDays -Game $g -Days 365 -ErrorAction Stop } | Should -Not -Throw
        $g.Day | Should -Be 365
        $g.Over | Should -BeFalse
        foreach ($p in $g.Powers.Values) {
            $p.Gdp | Should -BeGreaterThan 0
            $p.Approval | Should -BeGreaterOrEqual 0
            $p.Approval | Should -BeLessOrEqual 100
        }
    }

    It 'is deterministic for the same seed' {
        $a = New-ALPGame -PlayerId SOV -Seed 99
        $b = New-ALPGame -PlayerId SOV -Seed 99
        Invoke-ALPDays -Game $a -Days 90
        Invoke-ALPDays -Game $b -Days 90
        $b.Rng | Should -Be $a.Rng
        $b.Tension | Should -Be $a.Tension
        $b.Powers.USA.Gdp | Should -Be $a.Powers.USA.Gdp
        $b.Log.Count | Should -Be $a.Log.Count
    }

    It 'ends in nuclear war at tension 100' {
        $g = New-ALPGame -PlayerId USA -Seed 1
        $g.Tension = 100
        Invoke-ALPDay -Game $g
        $g.Over | Should -BeTrue
        $g.EndReason | Should -Be 'Nuclear war'
        $d = $g.Day
        Invoke-ALPDay -Game $g
        $g.Day | Should -Be $d
    }

    It 'runs AI turns for every power' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId EUR -Seed 5
            foreach ($id in ($g.Powers.Keys | Sort-Object)) { { Invoke-ALPAITurn $g $g.Powers[$id] } | Should -Not -Throw }
        }
    }
}

Describe 'Decisions' {
    BeforeEach {
        $script:g = New-ALPGame -PlayerId USA -Seed 21
        $script:p = $g.Powers.USA
        $script:independent = @($g.Countries.Values | Where-Object { -not $_.Owner } | Sort-Object Id)[0].Id
        $script:member = @($p.Members)[1]
    }

    It 'spends influence on a successful action and sets a cooldown' {
        $p.InfluencePoints = 50
        $r = Invoke-ALPAction -Game $g -PowerId USA -Action Aid -Target $independent
        $r.Success | Should -BeTrue
        $p.InfluencePoints | Should -Be 47
        $again = Invoke-ALPAction -Game $g -PowerId USA -Action Aid -Target $independent
        $again.Success | Should -BeFalse
        $again.Message | Should -Match 'Available again'
    }

    It 'refuses actions without enough influence' {
        $p.InfluencePoints = 0
        (Invoke-ALPAction -Game $g -PowerId USA -Action Covert -Target $independent).Message | Should -Match 'influence points'
    }

    It 'refuses member actions on foreign countries' {
        $p.InfluencePoints = 50
        (Invoke-ALPAction -Game $g -PowerId USA -Action Invest -Target 'RUS').Message | Should -Match 'member states'
        (Invoke-ALPAction -Game $g -PowerId USA -Action Invest -Target $member).Success | Should -BeTrue
    }

    It 'refuses power actions against itself' {
        $p.InfluencePoints = 50
        (Invoke-ALPAction -Game $g -PowerId USA -Action Summit -Target USA).Success | Should -BeFalse
        (Invoke-ALPAction -Game $g -PowerId USA -Action Summit -Target SOV).Success | Should -BeTrue
    }

    It 'normalises the budget to 100' {
        Set-ALPBudget -Game $g -PowerId USA -Budget @{ Economy = 10; Welfare = 10; Science = 10; Military = 10; Security = 10; Influence = 10 }
        ($p.Budget.Values | Measure-Object -Sum).Sum | Should -BeGreaterThan 99.5
        ($p.Budget.Values | Measure-Object -Sum).Sum | Should -BeLessThan 100.5
        $p.Budget.Economy | Should -BeGreaterThan 16
    }

    It 'clamps fiscal policy and changes only bound values' {
        $spend = $p.SpendRate
        Set-ALPFiscalPolicy -Game $g -PowerId USA -TaxRate 0.9
        $p.TaxRate | Should -Be 0.6
        $p.SpendRate | Should -Be $spend
    }

    It 'enacts and repeals a policy' {
        $p.InfluencePoints = 200
        $policy = (Get-ALPData).Policies[0].id
        (Set-ALPPolicy -Game $g -PowerId USA -PolicyId $policy).Success | Should -BeTrue
        $p.ActivePolicies | Should -Contain $policy
        (Set-ALPPolicy -Game $g -PowerId USA -PolicyId $policy -Enabled $false).Success | Should -BeTrue
        $p.ActivePolicies | Should -Not -Contain $policy
        (Set-ALPPolicy -Game $g -PowerId USA -PolicyId $policy).Message | Should -Match 'Recently repealed'
    }

    It 'starts research and halves progress when switching' {
        $available = @(Get-ALPAvailableResearch -Game $g -PowerId USA)
        $available.Count | Should -BeGreaterThan 1
        (Start-ALPResearch -Game $g -PowerId USA -ProjectId $available[0].id).Success | Should -BeTrue
        $p.ResearchProgress = 40
        [void](Start-ALPResearch -Game $g -PowerId USA -ProjectId $available[1].id)
        $p.ResearchProgress | Should -Be 20
    }

    It 'sets posture and alert, raising tension when a nuclear power goes on alert' {
        $before = $g.Tension
        Set-ALPMilitaryPosture -Game $g -PowerId USA -Posture Forward -Alert 2
        $p.Posture | Should -Be 'Forward'
        $p.Alert | Should -Be 2
        $g.Tension | Should -BeGreaterThan $before
    }

    It 'provides an action preview without executing it' {
        $p.InfluencePoints = 50
        $preview = Get-ALPActionPreview -Game $g -PowerId USA -Action Aid -Target $independent
        $preview.Allowed | Should -BeTrue
        $preview.InfluenceCost | Should -Be 3
        $preview.InfluenceAfter | Should -Be 47
        $p.InfluencePoints | Should -Be 50
    }
}

Describe 'AI difficulty' {
    It 'defaults to normal and accepts easy and hard modes' {
        $normal = New-ALPGame -PlayerId USA -Seed 2
        $easy = New-ALPGame -PlayerId USA -Seed 2 -Difficulty Easy
        $hard = New-ALPGame -PlayerId USA -Seed 2 -Difficulty Hard
        $normal.Difficulty | Should -Be 'Normal'
        $easy.Difficulty | Should -Be 'Easy'
        $hard.Difficulty | Should -Be 'Hard'
    }

    It 'gives hard-mode AI a different influence result than normal mode' {
        InModuleScope ALongPeace {
            $normal = New-ALPGame -PlayerId USA -Seed 2 -Difficulty Normal
            $hard = New-ALPGame -PlayerId USA -Seed 2 -Difficulty Hard
            Invoke-ALPAITurn $normal $normal.Powers.SOV
            Invoke-ALPAITurn $hard $hard.Powers.SOV
            [double]$hard.Powers.SOV.InfluencePoints | Should -Not -Be [double]$normal.Powers.SOV.InfluencePoints
        }
    }
}

Describe 'Crises' {
    It 'creates, describes and resolves a crisis' {
        $g = New-ALPGame -PlayerId SOV -Seed 8
        $crisis = $null
        for ($i = 0; $i -lt 20 -and -not $crisis; $i++) { $crisis = New-ALPCrisis -Game $g -Power $g.Powers.SOV }
        $crisis | Should -Not -BeNullOrEmpty
        $g.ActiveCrises.Add($crisis)
        $options = @(Get-ALPCrisisOptions -Game $g -Crisis $crisis)
        $options.Count | Should -BeGreaterThan 1
        @($options | Where-Object IsDefault).Count | Should -Be 1
        $advice = Select-ALPCrisisOption -Game $g -Crisis $crisis -NoNoise
        $advice | Should -BeLessThan $options.Count
        $r = Resolve-ALPCrisis -Game $g -CrisisId $crisis.Id -Option $advice
        $r.Success | Should -BeTrue
        $g.ActiveCrises.Count | Should -Be 0
    }

    It 'applies the default when the deadline passes' {
        $g = New-ALPGame -PlayerId SOV -Seed 8
        $crisis = $null
        for ($i = 0; $i -lt 20 -and -not $crisis; $i++) { $crisis = New-ALPCrisis -Game $g -Power $g.Powers.SOV }
        $g.ActiveCrises.Add($crisis)
        $g.Day = $crisis.Deadline
        InModuleScope ALongPeace -Parameters @{ g = $g } { Update-ALPCrises $g }
        @($g.ActiveCrises | Where-Object { $_.Id -eq $crisis.Id }).Count | Should -Be 0
        @($g.Log | Where-Object { $_.Text -match 'No decision was taken' }).Count | Should -BeGreaterThan 0
    }
}

Describe 'Save and load' {
    It 'round-trips a game and keeps playing identically' {
        $g = New-ALPGame -PlayerId CHN -Seed 77
        Invoke-ALPDays -Game $g -Days 40
        $path = Join-Path $TestDrive 'test.alpsave.json'
        Save-ALPGame -Game $g -Path $path
        $l = Import-ALPGame -Path $path
        $l.Day | Should -Be 40
        $l.Rng | Should -Be $g.Rng
        $l.Powers.CHN.Members.Count | Should -Be $g.Powers.CHN.Members.Count
        Invoke-ALPDays -Game $g -Days 30
        Invoke-ALPDays -Game $l -Days 30
        $l.Rng | Should -Be $g.Rng
        [Math]::Round($l.Tension, 6) | Should -Be ([Math]::Round($g.Tension, 6))
    }
}

Describe 'User interface' -Tag 'UI' {
    It 'opens, plays 30 days, builds every panel and closes' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'WPF requires Windows' }
        $r = Start-ALongPeace -SmokeTest -Seed 42 -PlayerId GBR
        $r.Errors | Should -BeNullOrEmpty
        $r.Shown | Should -BeTrue
        $r.Days | Should -BeGreaterOrEqual 30
        $r.PanelsBuilt | Should -Be 7
        $r.VisiblePolygons | Should -BeGreaterThan 50
    }

    It 'builds space, conflict and rival-operation controls for active scenarios' {
        if (-not $IsWindows) { Set-ItResult -Skipped -Because 'WPF requires Windows' }
        InModuleScope ALongPeace {
            $script:ALPSmokeSetup = {
                param($game)
                $game.Powers.USA.InfluencePoints = 200
                $game.Powers.USA.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
                $selected = @($game.Countries.Values | Where-Object { -not $_.Owner } | Sort-Object Id)[0].Id
                [void](Start-ALPConflict $game $selected 'Test')
                $game.SpaceAssets.Add(@{ Id = 1; Type = 'ReconSatellite'; PowerId = 'SOV'; EndDay = 1000 })
                $game.NextAssetId = 2
                [void](Start-ALPMission $game USA Peacekeeping NGA)
                [void](Start-ALPMission $game USA ScienceMission)
            }
            try {
                $result = Start-ALongPeace -SmokeTest -Seed 42 -PlayerId USA
                $result.Errors | Should -BeNullOrEmpty
                $result.PanelsBuilt | Should -Be 7
                $game = $script:UI.Game
                $country = $script:UI.SelectedId
                (New-UIMissionButton $game 'ReconSatellite').IsEnabled | Should -BeTrue
                (New-UIMissionButton $game 'Airstrike' $country 'Opposition').IsEnabled | Should -BeTrue
                $game.Powers.USA.Units.Armour = 0
                (New-UIMissionButton $game 'Peacekeeping' $country).IsEnabled | Should -BeFalse
                (New-UIMissionButton $game 'AntiSatellite' 'SOV' '' 1).IsEnabled | Should -BeTrue
            }
            finally { $script:ALPSmokeSetup = $null }
        }
    }
}
