$script:ALPGlyphs = @{
    Forces = [string][char]0x2694   # crossed swords
    Fleet  = [string][char]0x2693   # anchor
    Infra  = [string][char]0x2699   # gear
    Build  = [string][char]0x2692   # hammer and pick
}

function Get-ALPMapElementCountry {
    <#
    .SYNOPSIS
        Returns the country id carried by a map element (country polygon or icon), or $null.
    #>
    param($Element)
    if ($Element -is [System.Windows.FrameworkElement] -and $Element.Tag -is [string]) { return [string]$Element.Tag }
    $null
}

function Get-ALPCountryCentroids {
    <#
    .SYNOPSIS
        Approximate label point per country: circular mean of the largest ring.
    #>
    $m = $script:ALPMap
    if ($m.Centroids) { return $m.Centroids }
    $largest = @{}
    foreach ($r in $m.Rings) {
        if (-not $largest.ContainsKey($r.CountryId) -or $r.Lats.Count -gt $largest[$r.CountryId].Lats.Count) { $largest[$r.CountryId] = $r }
    }
    $result = @{}
    foreach ($id in $largest.Keys) {
        $r = $largest[$id]
        $lat = 0.0; $sx = 0.0; $sy = 0.0
        for ($i = 0; $i -lt $r.Lats.Count; $i++) {
            $lat += $r.Lats[$i]
            $rad = $r.Lons[$i] * [Math]::PI / 180
            $sx += [Math]::Cos($rad); $sy += [Math]::Sin($rad)
        }
        $result[$id] = @{ Lat = $lat / $r.Lats.Count; Lon = [Math]::Atan2($sy, $sx) * 180 / [Math]::PI }
    }
    $m.Centroids = $result
    $result
}

function New-ALPMapBadge {
    param([string]$Text, [string]$Color, [string]$Tip, [string]$CountryId, [double]$Opacity = 1.0)
    $width = [Math]::Max(16, 8 + $Text.Length * 7)
    $b = [System.Windows.Controls.Border]::new()
    $b.Width = $width; $b.Height = 16
    $b.CornerRadius = '3'
    $b.Background = Get-ALPBrush '#D90E141B'
    $b.BorderBrush = Get-ALPBrush $Color
    $b.BorderThickness = '1.2'
    $b.Opacity = $Opacity
    $t = [System.Windows.Controls.TextBlock]::new()
    $t.Text = $Text
    $t.FontFamily = 'Segoe UI Symbol'
    $t.FontSize = 10.5
    $t.Foreground = Get-ALPBrush $Color
    $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
    $t.IsHitTestVisible = $false
    $b.Child = $t
    $b.Tag = $CountryId
    $b.ToolTip = $Tip
    [System.Windows.Controls.ToolTipService]::SetInitialShowDelay($b, 150)
    @{ Shape = $b; HalfW = $width / 2; HalfH = 8.0 }
}

function Get-ALPMapIconSignature {
    param([hashtable]$Game)
    $parts = foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $p = $Game.Powers[$id]
        $units = if ($p.Units) { ($p.Units.Keys | Sort-Object | ForEach-Object { "$_=$($p.Units[$_])" }) -join ',' } else { '' }
        $dep = if ($p.Deployments) { ($p.Deployments.Keys | Sort-Object | ForEach-Object { "$_=$($p.Deployments[$_])" }) -join ',' } else { '' }
        "$id|$units|$dep|$(@($p.Projects).Count)|$(@($p.CompletedProjects).Count)|$(@($p.Members).Count)"
    }
    $parts -join ';'
}

function Get-ALPMapIconSpecs {
    <#
    .SYNOPSIS
        Describes every icon to draw (no WPF objects) so the layout can be tested headlessly.
    #>
    param([hashtable]$Game)
    $dev = Get-ALPDevelopmentData
    $specs = [System.Collections.Generic.List[object]]::new()

    foreach ($city in $dev.cities) {
        $country = $Game.Countries[$city.country]
        $owner = if ($country) { if ($country.Owner) { $country.Owner } else { $country.AlignedTo } }
        $color = if ($owner) { $Game.Powers[$owner].Color } else { '#C8D2DC' }
        $cname = if ($country) { $country.Name } else { $city.country }
        $specs.Add(@{ Kind = 'City'; Lat = [double]$city.lat; Lon = [double]$city.lon; Color = $color; CountryId = $city.country; Tip = "$($city.name) ($cname)" })
    }

    $zoneSlots = @{}
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $p = $Game.Powers[$id]
        $homeId = if ($p.Members.Count) { $p.Members[0] } else { $null }
        $land = @(); $total = 0
        foreach ($u in $dev.units) {
            if ($u.id -in 'Carrier', 'Submarines') { continue }
            $n = [int]$p.Units[$u.id]
            if ($n -gt 0) { $land += "$n x $($u.name)"; $total += $n }
        }
        if ($total -gt 0) {
            $tip = "$($p.Name) - home forces`n$($land -join "`n")`nEquipment $([Math]::Round($p.Equipment)), conscription $($p.Conscription)"
            $specs.Add(@{ Kind = 'Forces'; Lat = [double]$p.Capital.lat - 3.0; Lon = [double]$p.Capital.lon; Color = $p.Color; CountryId = $homeId; Text = "$($script:ALPGlyphs.Forces)$total"; Tip = $tip })
        }

        $fleets = Get-ALPFleetCount $p
        $deployed = Get-ALPDeployedFleets $p
        $atHome = $fleets - $deployed
        $port = $dev.homePorts[$id]
        if ($atHome -gt 0 -and $port) {
            $specs.Add(@{ Kind = 'Fleet'; Lat = [double]$port.lat; Lon = [double]$port.lon; Color = $p.Color; CountryId = $homeId; Text = "$($script:ALPGlyphs.Fleet)$atHome"
                    Tip = "$($p.Name) - $atHome fleet(s) in home waters at $($port.name)`n$([int]$p.Units.Carrier) carrier group(s), $([int]$p.Units.Submarines) submarine flotilla(s) in total" })
        }
        if ($p.Deployments) {
            foreach ($zoneId in @($p.Deployments.Keys | Sort-Object)) {
                $n = [int]$p.Deployments[$zoneId]
                $zone = $dev.ZoneById[$zoneId]
                if ($n -le 0 -or -not $zone) { continue }
                $slot = [int]$zoneSlots[$zoneId]; $zoneSlots[$zoneId] = $slot + 1
                $specs.Add(@{ Kind = 'Fleet'; Lat = [double]$zone.lat - [Math]::Floor($slot / 2) * 3; Lon = [double]$zone.lon + ($slot % 2) * 5; Color = $p.Color; CountryId = $null
                        Text = "$($script:ALPGlyphs.Fleet)$n"; Tip = "$($p.Name) - $n fleet(s) deployed to the $($zone.name)`nProjects influence over coastal states." })
            }
        }

        $byCountry = [ordered]@{}
        foreach ($proj in $p.CompletedProjects) {
            if (-not $byCountry.Contains($proj.Country)) { $byCountry[$proj.Country] = @{ Done = @(); Building = @() } }
            $byCountry[$proj.Country].Done += $dev.InfraById[$proj.Id].name
        }
        foreach ($proj in $p.Projects) {
            if (-not $byCountry.Contains($proj.Country)) { $byCountry[$proj.Country] = @{ Done = @(); Building = @() } }
            $byCountry[$proj.Country].Building += "$($dev.InfraById[$proj.Id].name) ($($proj.Remaining) days left)"
        }
        foreach ($cid in $byCountry.Keys) {
            $entry = $byCountry[$cid]
            $cname = if ($Game.Countries[$cid]) { $Game.Countries[$cid].Name } else { $cid }
            $lines = @("$cname - $($p.ShortName) infrastructure")
            if ($entry.Done.Count) { $lines += "Built: $($entry.Done -join ', ')" }
            if ($entry.Building.Count) { $lines += "Under construction: $($entry.Building -join ', ')" }
            $glyph = if ($entry.Done.Count) { $script:ALPGlyphs.Infra } else { $script:ALPGlyphs.Build }
            $count = $entry.Done.Count + $entry.Building.Count
            $specs.Add(@{ Kind = 'Infra'; CentroidOf = $cid; Color = $p.Color; CountryId = $cid; Text = "$glyph$(if ($count -gt 1) { $count })"
                    Tip = ($lines -join "`n"); Opacity = $(if ($entry.Done.Count) { 1.0 } else { 0.7 }) })
        }
    }
    $specs
}

function Update-ALPMapIcons {
    <#
    .SYNOPSIS
        Rebuilds the icon layer when the underlying game state has changed.
    #>
    param([hashtable]$Game, [switch]$Force)
    $m = $script:ALPMap
    if (-not $m -or -not $Game) { return }
    $sig = Get-ALPMapIconSignature $Game
    if (-not $Force -and $sig -eq $m.IconSignature) { return }
    $m.IconSignature = $sig
    for ($i = $m.Markers.Count - 1; $i -ge 0; $i--) {
        if ($m.Markers[$i].Kind -ne 'Capital') { $m.Canvas.Children.Remove($m.Markers[$i].Shape); $m.Markers.RemoveAt($i) }
    }
    $centroids = Get-ALPCountryCentroids
    $infraSlots = @{}
    foreach ($s in (Get-ALPMapIconSpecs $Game)) {
        if ($s.Kind -eq 'City') {
            $e = [System.Windows.Shapes.Ellipse]::new()
            $e.Width = 5; $e.Height = 5
            $e.Fill = Get-ALPBrush '#E6EEF5'
            $e.Stroke = Get-ALPBrush $s.Color
            $e.StrokeThickness = 1.2
            $e.Tag = $s.CountryId
            $e.ToolTip = $s.Tip
            $mk = @{ Shape = $e; HalfW = 2.5; HalfH = 2.5 }
        }
        else { $mk = New-ALPMapBadge $s.Text $s.Color $s.Tip $s.CountryId $(if ($s.Opacity) { $s.Opacity } else { 1.0 }) }
        if ($s.CentroidOf) {
            $c = $centroids[$s.CentroidOf]
            if (-not $c) { continue }
            $slot = [int]$infraSlots[$s.CentroidOf]; $infraSlots[$s.CentroidOf] = $slot + 1
            $s.Lat = $c.Lat; $s.Lon = $c.Lon + $slot * 3
        }
        $mk.Kind = $s.Kind; $mk.Lat = [double]$s.Lat; $mk.Lon = [double]$s.Lon
        [System.Windows.Controls.Panel]::SetZIndex($mk.Shape, $(if ($s.Kind -eq 'City') { 10 } else { 20 }))
        [void]$m.Canvas.Children.Add($mk.Shape)
        $m.Markers.Add($mk)
    }
    Set-ALPMapTransform
    Update-ALPMapGeometry
}

function Set-ALPMapIconsVisible {
    param([bool]$Visible)
    $m = $script:ALPMap
    if (-not $m) { return }
    $m.ShowIcons = $Visible
    Update-ALPMapGeometry
}
