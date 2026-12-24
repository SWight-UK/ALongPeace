BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\ALongPeace.psd1') -Force
}

Describe 'Space and military operations' {
    BeforeEach {
        $script:g = New-ALPGame USA -Seed 71
        $script:p = $g.Powers.USA
        $p.InfluencePoints = 200
    }

    It 'requires a spaceport and does not spend on a rejected launch' {
        $before = $p.Treasury
        $result = Start-ALPMission $g USA ReconSatellite
        $result.Success | Should -BeFalse
        $result.Message | Should -Match 'spaceport'
        $p.InfluencePoints | Should -Be 200
        $p.Treasury | Should -Be $before
    }

    It 'launches, applies and removes satellite effects when attacked' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $p = $g.Powers.USA
            $p.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
            $result = Start-ALPMission $g USA CommsSatellite
            $result.Success | Should -BeTrue
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $g.SpaceAssets.Count | Should -Be 1
            (Get-ALPMod $g $p influenceIncome) | Should -BeGreaterThan 0
            $g.Powers.SOV.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'RUS'; Day = 0 })
            $g.Powers.SOV.InfluencePoints = 100
            (Start-ALPMission $g SOV AntiSatellite USA '' $g.SpaceAssets[0].Id).Success | Should -BeTrue
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $g.SpaceAssets.Count | Should -Be 0
            (Get-ALPMod $g $p influenceIncome) | Should -Be 0
        }
    }

    It 'reserves forces for peacekeeping and releases them on recall' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            [void](Start-ALPConflict $g NGA 'Test')
            $g.Powers.USA.Units.Armour = 1
            $result = Start-ALPMission $g USA Peacekeeping NGA
            $result.Success | Should -BeTrue
            (Start-ALPMission $g USA SpecialForces SOV).Success | Should -BeFalse
            (Remove-ALPUnit $g USA Armour).Success | Should -BeFalse
            (Stop-ALPMission $g USA $result.MissionId).Success | Should -BeTrue
            (Get-ALPMissionPreview $g USA SpecialForces SOV).Allowed | Should -BeTrue
        }
    }

    It 'resolves a faction airstrike and a direct strike on a power' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $conflict = Start-ALPConflict $g NGA 'Test'
            (Start-ALPMission $g USA Airstrike NGA Opposition).Success | Should -BeTrue
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $conflict.GovernmentControl | Should -BeGreaterThan 50
            $readiness = $g.Powers.SOV.Readiness
            (Start-ALPMission $g USA SpecialForces SOV).Success | Should -BeTrue
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $g.Powers.SOV.Readiness | Should -BeLessThan $readiness
        }
    }

    It 'round-trips an active conflict, committed mission and asset deterministically' {
        InModuleScope ALongPeace -Parameters @{ g = $g; drive = $TestDrive } {
            [void](Start-ALPConflict $g NGA 'Test')
            $g.SpaceAssets.Add(@{ Id = 1; Type = 'ReconSatellite'; PowerId = 'USA'; EndDay = 1000 })
            $g.NextAssetId = 2
            [void](Start-ALPMission $g USA Peacekeeping NGA)
            $path = Join-Path $drive 'operations.alpsave.json'
            Save-ALPGame $g $path
            $loaded = Import-ALPGame $path
            $loaded.Conflicts.Count | Should -Be 1
            $loaded.Missions.Count | Should -Be 1
            $loaded.SpaceAssets.Count | Should -Be 1
            Invoke-ALPDays $g 14
            Invoke-ALPDays $loaded 14
            $loaded.Rng | Should -Be $g.Rng
            $loaded.Conflicts[0].Intensity | Should -Be $g.Conflicts[0].Intensity
            $loaded.Powers.USA.Treasury | Should -Be $g.Powers.USA.Treasury
        }
    }

    It 'creates conflicts after sustained unrest and resolves a ceasefire' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $g.Countries.NGA.Unrest = 90
            $g.ConflictUnrestDays.NGA = 56
            $g.Day = 7
            Update-ALPOperationsDay $g
            $conflict = Get-ALPConflict $g NGA
            $conflict | Should -Not -BeNullOrEmpty
            $conflict.Factions.Count | Should -Be 2
            $conflict.Intensity = 10
            $g.Day = 8
            Update-ALPOperationsDay $g
            $conflict.Status | Should -Be 'Ceasefire'
            $g.Day = 98
            Update-ALPOperationsDay $g
            $conflict.Status | Should -Be 'Resolved'
            $g.ConflictCooldowns.NGA | Should -BeGreaterThan $g.Day
        }
    }

    It 'migrates version 2 saves without the new fields' {
        $path = Join-Path $TestDrive 'old-v2.json'
        $g.Version = 2
        foreach ($name in 'Conflicts', 'Missions', 'SpaceAssets', 'NextConflictId', 'NextMissionId', 'NextAssetId', 'ConflictUnrestDays', 'ConflictCooldowns') { $g.Remove($name) }
        $g | ConvertTo-Json -Depth 30 | Set-Content $path -Encoding utf8
        $loaded = Import-ALPGame $path
        $loaded.Version | Should -Be 3
        $loaded.Missions.Count | Should -Be 0
        $loaded.Conflicts.Count | Should -Be 0
        $loaded.SpaceAssets.Count | Should -Be 0
    }

    It 'cleans up a deployment when its conflict ends' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $conflict = Start-ALPConflict $g NGA 'Test'
            [void](Start-ALPMission $g USA Peacekeeping NGA)
            $conflict.GovernmentControl = 100
            Update-ALPOperationsDay $g
            $conflict.Status | Should -Be 'Resolved'
            $g.Missions.Count | Should -Be 0
            (Get-ALPCommittedUnits $g USA Armour) | Should -Be 0
        }
    }

    It 'rejects overbooking orbital assets and handles obsolete action calls' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $g.Powers.USA.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
            1..3 | ForEach-Object { (Start-ALPMission $g USA ReconSatellite).Success | Should -BeTrue }
            (Start-ALPMission $g USA ReconSatellite).Message | Should -Match 'limit'
            (Invoke-ALPAction $g USA SpaceProgramme).Message | Should -Match 'Space missions'
            (Get-ALPMissionPreview $g USA Airstrike).Allowed | Should -BeFalse
        }
    }

    It 'rejects malformed version 3 operations state' {
        $path = Join-Path $TestDrive 'malformed-v3.json'
        $g.Missions.Add(@{ Id = 1; PowerId = 'MISSING'; Type = 'Airstrike' })
        $g.NextMissionId = 2
        $g | ConvertTo-Json -Depth 30 | Set-Content $path -Encoding utf8
        { Import-ALPGame $path } | Should -Throw '*Invalid Missions entry*'
    }

    It 'starts an authored conflict when an intervention in a client coup fails' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            Mock Get-ALPRandom { 0.999 }
            $crisis = @{ Id = 1; TemplateId = 'ClientCoup'; PowerId = 'USA'; CountryId = 'NGA'; RivalId = 'SOV'; Title = 'Coup'; Text = ''; Deadline = 10 }
            $result = Resolve-ALPCrisisInstance $g $crisis 1
            $result.Outcome | Should -Be 'failed'
            (Get-ALPConflict $g NGA).Source | Should -Be 'Crisis'
        }
    }

    It 'lets AI start missions only when they pass the same preview checks' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            Mock Get-ALPRandom { 0.001 }
            Mock Get-ALPRandomItem { param($Game, $Items) $Items[0] }
            $ai = $g.Powers.SOV
            $ai.InfluencePoints = 200
            $ai.Treasury = 0
            $ai.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'RUS'; Day = 0 })
            [void](Start-ALPConflict $g NGA 'Test')
            Invoke-ALPAIOperations $g $ai
            @($g.Missions | Where-Object { $_.PowerId -eq 'SOV' -and $_.Type -eq 'ReconSatellite' }).Count | Should -Be 1
            @($g.Missions | Where-Object { $_.PowerId -eq 'SOV' -and $_.Target -eq 'NGA' }).Count | Should -Be 1
            (Get-ALPCommittedUnits $g SOV AirWing) | Should -BeLessOrEqual $ai.Units.AirWing
        }
    }

    It 'allows a high-risk AI to carry out a direct operation against a rival power' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            Mock Get-ALPRandom { 0.001 }
            Mock Get-ALPRandomItem { param($Game, $Items) $Items[0] }
            $ai = $g.Powers.SOV
            $ai.InfluencePoints = 200
            $ai.Treasury = 0
            $g.Tension = 20
            Invoke-ALPAIOperations $g $ai
            $strike = @($g.Missions | Where-Object { $_.PowerId -eq 'SOV' -and $_.Type -eq 'Airstrike' -and $g.Powers.ContainsKey($_.Target) })[0]
            $strike | Should -Not -BeNullOrEmpty
            $before = $g.Powers[$strike.Target].Readiness
            $strike.Chance = 1
            Complete-ALPMission $g $strike
            $g.Powers[$strike.Target].Readiness | Should -BeLessThan $before
        }
    }

    It 'lets AI deploy peacekeepers and target rival satellites' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            Mock Get-ALPRandom { 0.001 }
            Mock Get-ALPRandomItem { param($Game, $Items) $Items[0] }
            $ai = $g.Powers.SOV
            $ai.InfluencePoints = 200
            $ai.Treasury = 0
            $ai.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'RUS'; Day = 0 })
            [void](Start-ALPConflict $g NGA 'Test')
            $g.SpaceAssets.Add(@{ Id = 1; Type = 'ReconSatellite'; PowerId = 'USA'; EndDay = 1000 })
            $g.NextAssetId = 2
            $g.Tension = 70
            Invoke-ALPAIOperations $g $ai
            @($g.Missions | Where-Object { $_.PowerId -eq 'SOV' -and $_.Type -eq 'Peacekeeping' }).Count | Should -Be 1
            $g.Tension = 20
            Invoke-ALPAIOperations $g $ai
            @($g.Missions | Where-Object { $_.PowerId -eq 'SOV' -and $_.Type -eq 'AntiSatellite' -and $_.AssetId -eq 1 }).Count | Should -Be 1
        }
    }

    It 'applies station research, scientific and prestige mission outcomes' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $p = $g.Powers.USA
            $p.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
            [void](Start-ALPMission $g USA SpaceStation)
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            (Get-ALPMod $g $p research) | Should -BeGreaterThan 0
            (Remove-ALPSpaceAsset $g USA $g.SpaceAssets[0].Id).Success | Should -BeTrue
            (Get-ALPMod $g $p research) | Should -Be 0
            $p.CurrentResearch = (Get-ALPAvailableResearch $g USA | Select-Object -First 1).id
            [void](Start-ALPMission $g USA ScienceMission)
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $p.ResearchProgress | Should -Be 25
            $approval = $p.Approval
            [void](Start-ALPMission $g USA PrestigeMission)
            $g.Missions[0].Chance = 1
            Complete-ALPMission $g $g.Missions[0]
            $p.Approval | Should -BeGreaterThan $approval
        }
    }

    It 'does not create an asset after a failed launch' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $g.Powers.USA.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
            [void](Start-ALPMission $g USA ReconSatellite)
            $g.Missions[0].Chance = 0
            Complete-ALPMission $g $g.Missions[0]
            $g.SpaceAssets.Count | Should -Be 0
            $g.Missions.Count | Should -Be 0
            $g.Log[-1].Text | Should -Match 'failed'
        }
    }

    It 'applies readiness and escalation penalties after a failed strike' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $readiness = $g.Powers.USA.Readiness
            $tension = $g.Tension
            [void](Start-ALPMission $g USA Airstrike SOV)
            $g.Missions[0].Chance = 0
            Complete-ALPMission $g $g.Missions[0]
            $g.Powers.USA.Readiness | Should -BeLessThan $readiness
            $g.Tension | Should -BeGreaterThan $tension
        }
    }

    It 'ends an anti-satellite mission when another operation removes its target' {
        InModuleScope ALongPeace -Parameters @{ g = $g } {
            $g.Powers.USA.CompletedProjects.Add(@{ Id = 'Spaceport'; Country = 'USA'; Day = 0 })
            $g.SpaceAssets.Add(@{ Id = 1; Type = 'ReconSatellite'; PowerId = 'SOV'; EndDay = 100 })
            $g.NextAssetId = 2
            [void](Start-ALPMission $g USA AntiSatellite SOV '' 1)
            (Remove-ALPSpaceAsset $g SOV 1).Success | Should -BeTrue
            Update-ALPOperationsDay $g
            $g.Missions.Count | Should -Be 0
        }
    }
}
