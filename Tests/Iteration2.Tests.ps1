BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\ALongPeace.psd1') -Force
}

Describe 'New actions' {
    It 'Propaganda costs influence and boosts approval temporarily' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 3
            $p = $g.Powers.USA
            $p.InfluencePoints = 50
            $r = Invoke-ALPAction $g USA 'Propaganda'
            $r.Success | Should -BeTrue
            $p.InfluencePoints | Should -Be 44
            (Get-ALPMod $g $p 'approval') | Should -BeGreaterThan 0
        }
    }

    It 'Peacekeeping requires unrest in the target' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 3
            $g.Powers.USA.InfluencePoints = 100
            $c = $g.Countries.NGA
            $c.Unrest = 10
            Test-ALPAction $g $g.Powers.USA 'Peacekeeping' 'NGA' | Should -Not -BeNullOrEmpty
            $c.Unrest = 60
            Test-ALPAction $g $g.Powers.USA 'Peacekeeping' 'NGA' | Should -BeNullOrEmpty
            (Invoke-ALPAction $g USA 'Peacekeeping' 'NGA').Success | Should -BeTrue
            $c.Unrest | Should -BeLessThan 60
        }
    }

    It 'Science exchange advances both powers research' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId EUR -Seed 3
            $g.Powers.EUR.InfluencePoints = 50
            $g.Powers.EUR.CurrentResearch = (Get-ALPAvailableResearch $g EUR | Select-Object -First 1).id
            $before = $g.Powers.EUR.ResearchProgress
            (Invoke-ALPAction $g EUR 'ScienceExchange' 'IND').Success | Should -BeTrue
            $g.Powers.EUR.ResearchProgress | Should -BeGreaterThan $before
        }
    }
}

Describe 'Development' {
    It 'gives every power starting forces, conscription and equipment' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId SOV -Seed 5
            foreach ($p in $g.Powers.Values) {
                $p.Units | Should -Not -BeNullOrEmpty
                $p.UnitStrength | Should -BeGreaterThan 0
                $p.Conscription | Should -BeIn 'Volunteer', 'Selective', 'Universal', 'Mobilised'
                $p.Equipment | Should -BeGreaterThan 0
            }
            (Get-ALPDevelopmentData).homePorts.Keys.Count | Should -Be 8
        }
    }

    It 'builds infrastructure over time and applies its effects' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 5
            $p = $g.Powers.USA
            $p.InfluencePoints = 50
            $treasury = $p.Treasury
            (Start-ALPProject -Game $g -PowerId USA -ProjectId 'ScienceCity').Success | Should -BeTrue
            (Start-ALPProject -Game $g -PowerId USA -ProjectId 'ScienceCity').Success | Should -BeFalse
            $p.Projects[0].Country | Should -Not -BeNullOrEmpty
            $p.Projects[0].Remaining = 1
            Update-ALPDevelopmentDay $g $p
            $p.Projects.Count | Should -Be 0
            $p.CompletedProjects[0].Id | Should -Be 'ScienceCity'
            $p.StaticMods.research | Should -BeGreaterOrEqual 0.15
            $p.Treasury | Should -BeLessThan $treasury
        }
    }

    It 'produces units that raise effective strength' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId CHN -Seed 5
            $p = $g.Powers.CHN
            $before = Get-ALPEffectiveStrength $g $p
            (Add-ALPUnitOrder -Game $g -PowerId CHN -UnitId 'Carrier').Success | Should -BeTrue
            $p.UnitQueue[0].Remaining = 1
            $carriers = [int]$p.Units.Carrier
            Update-ALPDevelopmentDay $g $p
            $p.Units.Carrier | Should -Be ($carriers + 1)
            (Get-ALPEffectiveStrength $g $p) | Should -BeGreaterThan $before
            (Get-ALPUpkeep $p) | Should -BeGreaterThan 0
        }
    }

    It 'changes conscription with cost and cooldown' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 5
            $p = $g.Powers.USA
            $p.InfluencePoints = 50
            (Set-ALPConscription -Game $g -PowerId USA -Level 'Universal').Success | Should -BeTrue
            $p.InfluencePoints | Should -Be 45
            $p.StaticMods.approval | Should -BeLessThan 0
            (Set-ALPConscription -Game $g -PowerId USA -Level 'Volunteer').Success | Should -BeFalse
        }
    }

    It 'deployed fleets build influence along the coast' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 5
            foreach ($q in $g.Powers.Values) { $q.Deployments = @{} }
            $p = $g.Powers.USA
            $p.InfluencePoints = 50
            (Set-ALPFleetDeployment -Game $g -PowerId USA -ZoneId 'PersianGulf' -Mode Deploy).Success | Should -BeTrue
            $before = [double]$g.Countries.SAU.Influence.USA
            Update-ALPFleets $g
            [double]$g.Countries.SAU.Influence.USA | Should -BeGreaterThan $before
            (Set-ALPFleetDeployment -Game $g -PowerId USA -ZoneId 'PersianGulf' -Mode Recall).Success | Should -BeTrue
            (Get-ALPDeployedFleets $p) | Should -Be 0
        }
    }

    It 'round-trips development state through save and load' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 5
            $g.Powers.USA.InfluencePoints = 80
            [void](Start-ALPProject -Game $g -PowerId USA -ProjectId 'Housing')
            [void](Add-ALPUnitOrder -Game $g -PowerId USA -UnitId 'Armour')
            [void](Set-ALPFleetDeployment -Game $g -PowerId USA -ZoneId 'Caribbean' -Mode Deploy)
            $path = Join-Path $TestDrive 'dev.json'
            Save-ALPGame $g $path
            $g2 = Import-ALPGame $path
            $g2.Powers.USA.Projects.Count | Should -Be 1
            $g2.Powers.USA.UnitQueue.Count | Should -Be 1
            $g2.Powers.USA.Deployments.Caribbean | Should -Be 1
            Invoke-ALPDays $g2 10
            $g2.Powers.USA.Projects[0].Remaining | Should -BeLessThan $g.Powers.USA.Projects[0].Remaining
        }
    }

    It 'loads old saves without development fields' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId GBR -Seed 5
            foreach ($p in $g.Powers.Values) { foreach ($k in 'Units', 'UnitBaseline', 'UnitQueue', 'Projects', 'CompletedProjects', 'Conscription', 'Equipment', 'Deployments', 'UnitStrength') { $p.Remove($k) } }
            $path = Join-Path $TestDrive 'old.json'
            Save-ALPGame $g $path
            $g2 = Import-ALPGame $path
            $g2.Powers.GBR.Units.Carrier | Should -Be 1
            Invoke-ALPDays $g2 3
            $g2.Day | Should -Be 3
        }
    }
}

Describe 'Iteration 2 crises' {
    It 'Every new crisis template can be started and resolved for some power' {
        InModuleScope ALongPeace {
            $ids = 'CyberAttack', 'Pandemic', 'MarketCrash', 'SatelliteIncident', 'BorderClash', 'TerrorAttack', 'CorruptionScandal', 'StudentProtests', 'HarvestFailure', 'ElectionInterference', 'EmbassySiege', 'OlympicBoycott', 'NavalStandoff', 'WeaponsOverrun'
            foreach ($id in $ids) {
                $g = New-ALPGame -PlayerId USA -Seed 5
                foreach ($p in $g.Powers.Values) {
                    $p.Stability = 30; $p.Approval = 30; $p.Elite = 30; $p.Inflation = 12
                    $p.Deployments = @{ Mediterranean = 2 }
                }
                $g.Tension = 60
                foreach ($c in $g.Countries.Values) { $c.Unrest = 70 }
                $crisis = $null
                foreach ($pid2 in @($g.Powers.Keys | Sort-Object)) {
                    $crisis = New-ALPCrisis $g $g.Powers[$pid2] -TemplateId $id
                    if ($crisis) { break }
                }
                $crisis | Should -Not -BeNullOrEmpty -Because "$id should trigger"
                $g.ActiveCrises.Add($crisis)
                (Resolve-ALPCrisis $g $crisis.Id 0).Success | Should -BeTrue -Because $id
            }
        }
    }

    It 'Special templates never appear in random selection' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 9
            for ($i = 0; $i -lt 300; $i++) {
                $c = New-ALPCrisis $g $g.Powers.SOV
                if ($c) { $c.TemplateId | Should -Not -BeIn @('StateOfTheUnion', 'PartyCongress') }
            }
        }
    }

    It 'Equipment effect changes equipment level' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 9
            $before = $g.Powers.USA.Equipment
            Invoke-ALPCrisisEffects $g @{ PowerId = 'USA'; CountryId = $null; RivalId = $null; Title = 't' } @{ equipment = -10 }
            $g.Powers.USA.Equipment | Should -BeLessThan $before
        }
    }
}

Describe 'Year end' {
    It 'Produces a report and an agenda crisis on 1 January' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 4
            for ($i = 0; $i -lt 400 -and -not $g.YearReport; $i++) {
                $g.ActiveCrises.Clear()
                Invoke-ALPDay $g
            }
            $g.YearReport | Should -Not -BeNullOrEmpty
            $g.YearReport.Text | Should -Match 'World rank'
            $agenda = @($g.ActiveCrises | Where-Object { $_.TemplateId -eq 'StateOfTheUnion' })
            $agenda.Count | Should -Be 1
            @($g.ActiveCrises | Where-Object { $_.PowerId -ne 'USA' }).Count | Should -Be 0
            $g.YearStats.Powers.USA.Gdp | Should -Be $g.Powers.USA.Gdp
            (Resolve-ALPCrisis $g $agenda[0].Id 1).Success | Should -BeTrue
        }
    }

    It 'One-party states get a Party Congress' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId SOV -Seed 4
            (New-ALPCrisis $g $g.Powers.SOV -TemplateId 'PartyCongress') | Should -Not -BeNullOrEmpty
            (New-ALPCrisis $g $g.Powers.SOV -TemplateId 'StateOfTheUnion') | Should -BeNullOrEmpty
        }
    }

    It 'Old saves without year stats load with a snapshot' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 4
            $g.Remove('YearStats')
            $path = Join-Path $TestDrive 'old.json'
            Save-ALPGame $g $path
            (Import-ALPGame $path).YearStats.Powers.USA | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'Save format' {
    It 'Writes version 2 and migrates a legacy save' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 4
            $path = Join-Path $TestDrive 'versioned.alpsave.json'
            Save-ALPGame $g $path
            $saved = Get-Content $path -Raw | ConvertFrom-Json -AsHashtable -Depth 30
            [int]$saved.Version | Should -Be 2

            $saved.Remove('Version')
            $saved | ConvertTo-Json -Depth 30 -Compress | Set-Content $path -Encoding utf8
            (Import-ALPGame $path).Version | Should -Be 1
        }
    }

    It 'Rejects malformed and unsupported saves clearly' {
        InModuleScope ALongPeace {
            $bad = Join-Path $TestDrive 'bad.alpsave.json'
            Set-Content $bad '{bad json' -Encoding utf8
            { Import-ALPGame $bad } | Should -Throw '*not valid JSON*'

            $g = New-ALPGame -PlayerId USA -Seed 4
            $unsupported = Join-Path $TestDrive 'unsupported.alpsave.json'
            $g.Version = 999
            $g | ConvertTo-Json -Depth 30 -Compress | Set-Content $unsupported -Encoding utf8
            { Import-ALPGame $unsupported } | Should -Throw '*Unsupported save format version*'

            $missing = Join-Path $TestDrive 'missing.alpsave.json'
            '{"Version":2}' | Set-Content $missing -Encoding utf8
            { Import-ALPGame $missing } | Should -Throw '*missing required game field*'
        }
    }

    It 'Keeps the existing save when serialization fails' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 4
            $path = Join-Path $TestDrive 'safe-save.alpsave.json'
            Save-ALPGame $g $path
            $before = Get-FileHash $path
            $temp = Join-Path $TestDrive '.safe-save.alpsave.json.tmp'
            [void](New-Item -ItemType Directory -Path $temp)
            { Save-ALPGame $g $path } | Should -Throw
            (Get-FileHash $path).Hash | Should -Be $before.Hash
        }
    }
}

Describe 'Autosave' {
    It 'Rotates three autosave slots, newest first' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId USA -Seed 4
            $folder = Join-Path $TestDrive 'saves'
            [void](New-Item -ItemType Directory -Path $folder)
            for ($i = 1; $i -le 5; $i++) {
                $g.Day = $i * 30
                [void](Save-ALPAutosave -Game $g -Folder $folder)
            }
            @(Get-ChildItem $folder -Filter 'autosave-*.alpsave.json').Count | Should -Be 3
            (Import-ALPGame (Join-Path $folder 'autosave-1.alpsave.json')).Day | Should -Be 150
            (Import-ALPGame (Join-Path $folder 'autosave-3.alpsave.json')).Day | Should -Be 90
            (Get-ALPLatestAutosave $folder).Name | Should -Be 'autosave-1.alpsave.json'
            Test-Path (Join-Path $folder 'autosave-new.tmp') | Should -BeFalse
        }
    }

    It 'Reports no autosave in an empty folder' {
        InModuleScope ALongPeace { Get-ALPLatestAutosave $TestDrive | Should -BeNullOrEmpty }
    }
}

Describe 'Tooltips' {
    It 'Budget tooltips explain every key with live numbers' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId GBR -Seed 4
            foreach ($k in @($script:ALPBudgetKeys) + 'Tax', 'Spend') {
                $tip = Get-ALPBudgetTip $g $g.Powers.GBR $k
                $tip | Should -Not -BeNullOrEmpty -Because $k
                $tip | Should -Match '\d' -Because $k
            }
        }
    }
}

Describe 'Map icons' {
    It 'Describes cities, forces, fleets and infrastructure' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId GBR -Seed 7
            $g.Powers.GBR.InfluencePoints = 200
            [void](Start-ALPProject -Game $g -PowerId GBR -ProjectId HighSpeedRail)
            $g.Powers.GBR.CompletedProjects.Add(@{ Id = 'AirDefence'; Country = 'GBR'; Day = 0 })
            [void](Set-ALPFleetDeployment -Game $g -PowerId GBR -ZoneId NorthAtlantic -Mode Deploy)
            $specs = @(Get-ALPMapIconSpecs $g)
            @($specs | Where-Object Kind -eq 'City').Count | Should -Be @((Get-ALPDevelopmentData).cities).Count
            @($specs | Where-Object Kind -eq 'Forces').Count | Should -Be 8
            @($specs | Where-Object { $_.Kind -eq 'Fleet' -and $_.Tip -match 'North Atlantic' }).Count | Should -Be 1
            $infra = @($specs | Where-Object { $_.Kind -eq 'Infra' -and $_.CountryId -eq 'GBR' })
            $infra.Count | Should -Be 1
            $infra[0].Tip | Should -Match 'Built'
            $infra[0].Tip | Should -Match 'Under construction'
            foreach ($s in $specs) { $s.Tip | Should -Not -BeNullOrEmpty }
        }
    }

    It 'Icon signature changes when forces change' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId GBR -Seed 7
            $before = Get-ALPMapIconSignature $g
            $g.Powers.GBR.Units.Armour = [int]$g.Powers.GBR.Units.Armour + 1
            Get-ALPMapIconSignature $g | Should -Not -Be $before
        }
    }
}

Describe 'World map coverage' {
    It 'Includes small island states, Gaza and British overseas territories' {
        InModuleScope ALongPeace {
            $g = New-ALPGame -PlayerId GBR -Seed 1
            foreach ($id in 'MUS', 'COM', 'MDV', 'SYC', 'SGP', 'MLT') { $g.Countries.ContainsKey($id) | Should -BeTrue -Because $id }
            $psx = (Get-ALPData).World | Where-Object id -EQ 'PSX'
            @($psx.rings).Count | Should -Be 2
            $g.Countries.FLK.Owner | Should -Be 'GBR'
            $g.Powers.GBR.Members | Should -Contain 'FLK'
            @(Get-ALPSmallCountries).id | Should -Contain 'MUS'
        }
    }
}
