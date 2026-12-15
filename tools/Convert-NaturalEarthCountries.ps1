<#
.SYNOPSIS
    Converts Natural Earth admin-0 country polygons into the compact map data used by A Long Peace.

.DESCRIPTION
    Adapted from PSExchangeClock's Convert-NaturalEarthToPS.ps1 (MIT License,
    Copyright (c) 2026 Steven Wight). Natural Earth data is public domain.
    Output coordinates are [lat, lon] pairs, simplified with Douglas-Peucker.
    Countries missing from the 1:110m set (small island states, territories) are added from
    the 1:50m set, and countries listed in -DetailedIds (e.g. Palestine, so Gaza is present)
    take their 1:50m outline.
    Countries missing from the 1:110m set (small island states, territories) are added from
    the 1:50m set, and countries listed in -DetailedIds (e.g. Palestine, so Gaza is present)
    take their 1:50m outline.

.EXAMPLE
    .\tools\Convert-NaturalEarthCountries.ps1 -SourcePath C:\data\ne_110m_admin_0_countries.geojson
#>
[CmdletBinding()]
param(
    [string]$SourcePath,
    [string]$SourceUrl = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_admin_0_countries.geojson',
    [double]$Tolerance = 0.12,
    [double]$MinRingArea = 0.08,
    [string]$SupplementPath,
    [string]$SupplementUrl = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson',
    [double]$SupplementTolerance = 0.02,
    [double]$SupplementMinRingArea = 0.002,
    [string[]]$DetailedIds = @('PSX'),
    [string[]]$Excluded = @('ATA', 'ATF', 'HMD', 'ATC', 'IOA', 'KAS'),
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\Data\world-countries.json')
)

$ErrorActionPreference = 'Stop'

function Get-PerpendicularDistance {
    param([double[]]$Point, [double[]]$LineStart, [double[]]$LineEnd)
    $dx = $LineEnd[0] - $LineStart[0]
    $dy = $LineEnd[1] - $LineStart[1]
    $lenSq = $dx * $dx + $dy * $dy
    if ($lenSq -eq 0) {
        $dx2 = $Point[0] - $LineStart[0]
        $dy2 = $Point[1] - $LineStart[1]
        return [Math]::Sqrt($dx2 * $dx2 + $dy2 * $dy2)
    }
    $num = [Math]::Abs($dy * $Point[0] - $dx * $Point[1] + $LineEnd[0] * $LineStart[1] - $LineEnd[1] * $LineStart[0])
    return $num / [Math]::Sqrt($lenSq)
}

function Invoke-SimplifyPolyline {
    param([double[][]]$Points, [double]$Epsilon)
    if ($Points.Count -le 2) { return , $Points }
    $first = $Points[0]
    $last = $Points[$Points.Count - 1]
    $maxDist = 0.0
    $maxIdx = 0
    for ($i = 1; $i -lt ($Points.Count - 1); $i++) {
        $d = Get-PerpendicularDistance -Point $Points[$i] -LineStart $first -LineEnd $last
        if ($d -gt $maxDist) { $maxDist = $d; $maxIdx = $i }
    }
    if ($maxDist -gt $Epsilon) {
        $left = Invoke-SimplifyPolyline -Points $Points[0..$maxIdx] -Epsilon $Epsilon
        $right = Invoke-SimplifyPolyline -Points $Points[$maxIdx..($Points.Count - 1)] -Epsilon $Epsilon
        $result = [System.Collections.Generic.List[double[]]]::new()
        foreach ($p in $left) { $result.Add($p) }
        for ($i = 1; $i -lt $right.Count; $i++) { $result.Add($right[$i]) }
        return , $result.ToArray()
    }
    return , @($first, $last)
}

function Get-RingArea {
    param([double[][]]$Coords)
    $area = 0.0
    for ($i = 0; $i -lt $Coords.Count; $i++) {
        $j = ($i + 1) % $Coords.Count
        $area += $Coords[$i][1] * $Coords[$j][0] - $Coords[$j][1] * $Coords[$i][0]
    }
    [Math]::Abs($area) / 2.0
}

function Get-ExteriorRings {
    param($Geometry)
    $polygons = [System.Collections.Generic.List[object]]::new()
    if ($Geometry.type -eq 'Polygon') { $polygons.Add($Geometry.coordinates) }
    else { foreach ($poly in $Geometry.coordinates) { $polygons.Add($poly) } }
    $rings = [System.Collections.Generic.List[object]]::new()
    foreach ($poly in $polygons) {
        $coords = foreach ($pt in $poly[0]) { , @([double]$pt[1], [double]$pt[0]) }
        if ($coords.Count -ge 3) { $rings.Add([double[][]]$coords) }
    }
    , $rings
}

function ConvertTo-ALPCountry {
    param($Feature, [double]$Epsilon, [double]$MinArea)
    $p = $Feature.properties
    $ringList = Get-ExteriorRings -Geometry $Feature.geometry
    $largest = $null; $largestArea = -1.0
    foreach ($candidate in $ringList) {
        $candidateArea = Get-RingArea -Coords $candidate
        if ($candidateArea -gt $largestArea) { $largest = $candidate; $largestArea = $candidateArea }
    }
    $kept = [System.Collections.Generic.List[object]]::new()
    foreach ($candidate in $ringList) {
        if ([object]::ReferenceEquals($candidate, $largest) -or (Get-RingArea -Coords $candidate) -ge $MinArea) { $kept.Add($candidate) }
    }
    $rings = [System.Collections.Generic.List[object]]::new()
    foreach ($ring in $kept) {
        $simple = Invoke-SimplifyPolyline -Points $ring -Epsilon $Epsilon
        if ($simple.Count -lt 4) { $simple = $ring }
        $rounded = [System.Collections.Generic.List[object]]::new()
        foreach ($point in $simple) { $rounded.Add(@([Math]::Round($point[0], 2), [Math]::Round($point[1], 2))) }
        $rings.Add($rounded.ToArray())
    }
    if ($rings.Count -eq 0) { return }
    [ordered]@{
        id        = $p.ADM0_A3
        name      = $p.NAME
        continent = $p.CONTINENT
        subregion = $p.SUBREGION
        pop       = [long]$p.POP_EST
        gdp       = [Math]::Round([double]$p.GDP_MD / 1000, 1)
        labelLat  = [Math]::Round([double]$p.LABEL_Y, 2)
        labelLon  = [Math]::Round([double]$p.LABEL_X, 2)
        rings     = $rings.ToArray()
    }
}

function Get-GeoJson {
    param([string]$Path, [string]$Url)
    if (-not $Path) {
        $Path = Join-Path ([IO.Path]::GetTempPath()) (Split-Path $Url -Leaf)
        if (-not (Test-Path -LiteralPath $Path)) { Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing }
    }
    Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
}

$geo = Get-GeoJson -Path $SourcePath -Url $SourceUrl
$detail = Get-GeoJson -Path $SupplementPath -Url $SupplementUrl
$detailById = @{}
foreach ($feature in $detail.features) { $detailById[[string]$feature.properties.ADM0_A3] = $feature }

$seen = @{}
$countries = [System.Collections.Generic.List[object]]::new()
foreach ($feature in $geo.features) {
    $id = [string]$feature.properties.ADM0_A3
    if ($id -in $Excluded) { continue }
    $seen[$id] = $true
    $c = if ($id -in $DetailedIds -and $detailById[$id]) {
        ConvertTo-ALPCountry $detailById[$id] $SupplementTolerance $SupplementMinRingArea
    }
    else { ConvertTo-ALPCountry $feature $Tolerance $MinRingArea }
    if ($c) { $countries.Add($c) }
}
$added = 0
foreach ($feature in ($detail.features | Sort-Object { $_.properties.ADM0_A3 })) {
    $id = [string]$feature.properties.ADM0_A3
    if ($seen[$id] -or $id -in $Excluded) { continue }
    $c = ConvertTo-ALPCountry $feature $SupplementTolerance $SupplementMinRingArea
    if ($c) { $countries.Add($c); $added++ }
}

[ordered]@{
    meta      = [ordered]@{
        source      = 'Natural Earth 1:110m Admin 0 - Countries, supplemented with 1:50m small states'
        sourceUrl   = 'https://www.naturalearthdata.com/'
        license     = 'Public Domain'
        tolerance   = $Tolerance
        generatedBy = 'tools/Convert-NaturalEarthCountries.ps1'
        countries   = $countries.Count
    }
    countries = $countries.ToArray()
} | ConvertTo-Json -Depth 8 -Compress | Set-Content -LiteralPath $OutputPath -Encoding utf8

Write-Host "Wrote $($countries.Count) countries ($added from 1:50m) to $OutputPath"