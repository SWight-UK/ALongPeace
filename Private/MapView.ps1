# WPF world map. Interaction model (wheel zoom towards cursor, right-drag pan, left-drag globe
# rotation, clamped pan) adapted from PSExchangeClock (MIT, (c) 2026 Steven Wight).

$script:ALPNeutralColor = '#3A4A5A'
$script:ALPOceanColor = '#0B1A2A'

function Initialize-ALPMapTypes {
    if ('ALPMapGeometry' -as [type]) { return }
    $refs = @([System.Windows.Media.PointCollection].Assembly.Location, [System.Windows.Point].Assembly.Location)
    Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
public static class ALPMapGeometry
{
    public static System.Windows.Media.PointCollection ToPoints(double[] xy)
    {
        var pc = new System.Windows.Media.PointCollection(xy.Length / 2);
        for (int i = 0; i < xy.Length; i += 2) pc.Add(new System.Windows.Point(xy[i], xy[i + 1]));
        pc.Freeze();
        return pc;
    }
}
'@
}

function Get-ALPBrush {
    param([string]$Color)
    if (-not $script:ALPBrushCache) { $script:ALPBrushCache = @{} }
    $brush = $script:ALPBrushCache[$Color]
    if (-not $brush) {
        $brush = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($Color))
        $brush.Freeze()
        $script:ALPBrushCache[$Color] = $brush
    }
    $brush
}

function Get-ALPBlendColor {
    <#
    .SYNOPSIS
        Linear blend between two #RRGGBB colours; T = 0 returns From, T = 1 returns To.
    #>
    param([string]$From, [string]$To, [double]$T)
    $T = [ALPMath]::Clamp($T, 0, 1)
    $a = [Convert]::ToInt32($From.TrimStart('#'), 16)
    $b = [Convert]::ToInt32($To.TrimStart('#'), 16)
    $r = [int](((($a -shr 16) -band 255) * (1 - $T)) + ((($b -shr 16) -band 255) * $T))
    $g = [int](((($a -shr 8) -band 255) * (1 - $T)) + ((($b -shr 8) -band 255) * $T))
    $bl = [int](((($a) -band 255) * (1 - $T)) + ((($b) -band 255) * $T))
    '#{0:X2}{1:X2}{2:X2}' -f $r, $g, $bl
}

function Get-ALPHeatColor {
    param([double]$Value)
    $v = [ALPMath]::Clamp($Value, 0, 100)
    if ($v -lt 50) { Get-ALPBlendColor '#B23A3A' '#C9A33A' ($v / 50) } else { Get-ALPBlendColor '#C9A33A' '#3A9A5A' (($v - 50) / 50) }
}

function Get-ALPCountryMapColor {
    <#
    .SYNOPSIS
        Colour of a country for the given map mode (Alignment, Stability, Unrest, Influence).
    #>
    param([hashtable]$Game, [hashtable]$Country, [string]$ColorMode)
    $neutral = $script:ALPNeutralColor
    switch ($ColorMode) {
        'Stability' { return (Get-ALPHeatColor $Country.Stability) }
        'Unrest' { return (Get-ALPHeatColor (100 - $Country.Unrest)) }
        'Influence' {
            $player = $Game.Powers[$Game.PlayerId]
            if ($Country.Owner -eq $player.Id) { return $player.Color }
            if ($Country.Owner) { return '#2A323C' }
            return (Get-ALPBlendColor $neutral $player.Color ([double]$Country.Influence[$player.Id] / 70))
        }
        default {
            if ($Country.Owner) { return $Game.Powers[$Country.Owner].Color }
            if ($Country.AlignedTo) {
                $strength = 0.55 + ([double]$Country.Influence[$Country.AlignedTo] - 35) / 100
                return (Get-ALPBlendColor $neutral $Game.Powers[$Country.AlignedTo].Color $strength)
            }
            $best = $null; $bestValue = -1.0; $second = -1.0
            foreach ($k in $Country.Influence.Keys) {
                $v = [double]$Country.Influence[$k]
                if ($v -gt $bestValue) { $second = $bestValue; $bestValue = $v; $best = $k }
                elseif ($v -gt $second) { $second = $v }
            }
            if ($bestValue -ge 25 -and ($bestValue - $second) -ge 5) { return (Get-ALPBlendColor $neutral $Game.Powers[$best].Color 0.25) }
            return $neutral
        }
    }
}

function Initialize-ALPMapView {
    <#
    .SYNOPSIS
        Builds country polygons on a WPF canvas and wires zoom, pan, rotation, hover and selection.
    #>
    param(
        [System.Windows.Controls.Canvas]$Canvas,
        [scriptblock]$OnSelect,
        [scriptblock]$OnHover,
        [double]$CenterLat = 35,
        [double]$CenterLon = 20
    )
    Initialize-ALPMapTypes
    $state = @{
        Canvas = $Canvas; Mode = 'Globe'; CenterLat = $CenterLat; CenterLon = $CenterLon
        Zoom = 1.0; PanX = 0.0; PanY = 0.0; Rings = [System.Collections.Generic.List[object]]::new()
        Markers = [System.Collections.Generic.List[object]]::new(); Selected = $null; Hovered = $null
        OnSelect = $OnSelect; OnHover = $OnHover; Dragging = $null; DragStart = $null; DragOrigin = $null; Moved = $false
        Game = $null; ColorMode = 'Alignment'; ShowIcons = $true; IconSignature = $null; Centroids = $null
    }
    $script:ALPMap = $state
    $Canvas.Children.Clear()
    $Canvas.Background = [System.Windows.Media.Brushes]::Transparent
    $Canvas.ClipToBounds = $false

    $ocean = [System.Windows.Shapes.Ellipse]::new()
    $ocean.Fill = Get-ALPBrush $script:ALPOceanColor
    $ocean.Stroke = Get-ALPBrush '#2E4A66'
    $ocean.StrokeThickness = 1.5
    $ocean.IsHitTestVisible = $false
    [void]$Canvas.Children.Add($ocean)
    $state.Ocean = $ocean
    $flatOcean = [System.Windows.Shapes.Rectangle]::new()
    $flatOcean.Fill = Get-ALPBrush $script:ALPOceanColor
    $flatOcean.IsHitTestVisible = $false
    [void]$Canvas.Children.Add($flatOcean)
    $state.FlatOcean = $flatOcean

    $stroke = Get-ALPBrush '#16202B'
    foreach ($c in (Get-ALPData).World) {
        foreach ($ring in $c.rings) {
            $n = $ring.Count
            $lats = [double[]]::new($n); $lons = [double[]]::new($n)
            for ($i = 0; $i -lt $n; $i++) { $lats[$i] = [double]$ring[$i][0]; $lons[$i] = [double]$ring[$i][1] }
            $poly = [System.Windows.Shapes.Polygon]::new()
            $poly.Tag = $c.id
            $poly.Fill = Get-ALPBrush $script:ALPNeutralColor
            $poly.Stroke = $stroke
            $poly.StrokeThickness = 0.6
            $poly.StrokeLineJoin = 'Round'
            [void]$Canvas.Children.Add($poly)
            $state.Rings.Add(@{ CountryId = $c.id; Lats = $lats; Lons = $lons; Polygon = $poly })
        }
    }

    $state.Islands = [System.Collections.Generic.List[object]]::new()
    foreach ($c in (Get-ALPSmallCountries)) {
        $dot = [System.Windows.Shapes.Ellipse]::new()
        $dot.Width = 7; $dot.Height = 7
        $dot.Tag = [string]$c.id
        $dot.ToolTip = [string]$c.name
        $dot.Fill = Get-ALPBrush $script:ALPNeutralColor
        $dot.Stroke = Get-ALPBrush '#9FB3C8'
        $dot.StrokeThickness = 0.8
        [System.Windows.Controls.Panel]::SetZIndex($dot, 5)
        [void]$Canvas.Children.Add($dot)
        $state.Islands.Add(@{ CountryId = [string]$c.id; Shape = $dot; Lat = [double]$c.labelLat; Lon = [double]$c.labelLon; HalfW = 3.5; HalfH = 3.5 })
    }

    $Canvas.Add_SizeChanged({ Update-ALPMapGeometry })
    $Canvas.Add_MouseWheel({
            param($s, $e)
            $m = $script:ALPMap
            $old = $m.Zoom
            $m.Zoom = if ($e.Delta -gt 0) { [Math]::Min($m.Zoom * 1.15, 8.0) } else { [Math]::Max($m.Zoom / 1.15, 1.0) }
            if ($m.Zoom -le 1.01) { $m.Zoom = 1.0; $m.PanX = 0.0; $m.PanY = 0.0 }
            else {
                $pos = $e.GetPosition($m.Canvas.Parent)
                $scale = $m.Zoom / $old
                $m.PanX = $pos.X - $scale * ($pos.X - $m.PanX)
                $m.PanY = $pos.Y - $scale * ($pos.Y - $m.PanY)
            }
            Set-ALPMapTransform
            $e.Handled = $true
        })
    $Canvas.Add_MouseLeftButtonDown({ param($s, $e) Start-ALPMapDrag $e 'Left' })
    $Canvas.Add_MouseRightButtonDown({ param($s, $e) Start-ALPMapDrag $e 'Right' })
    $Canvas.Add_MouseMove({ param($s, $e) Move-ALPMapDrag $e })
    $Canvas.Add_MouseLeftButtonUp({ param($s, $e) Stop-ALPMapDrag $e 'Left' })
    $Canvas.Add_MouseRightButtonUp({ param($s, $e) Stop-ALPMapDrag $e 'Right' })
    $Canvas.Add_MouseLeave({ if ($script:ALPMap.OnHover) { & $script:ALPMap.OnHover $null } })
    $state
}

function Start-ALPMapDrag {
    param($E, [string]$Button)
    $m = $script:ALPMap
    $m.Dragging = $Button
    $m.DragStart = $E.GetPosition($m.Canvas.Parent)
    $m.DragOrigin = @{ PanX = $m.PanX; PanY = $m.PanY; Lat = $m.CenterLat; Lon = $m.CenterLon }
    $m.Moved = $false
    [void]$m.Canvas.CaptureMouse()
}

function Move-ALPMapDrag {
    param($E)
    $m = $script:ALPMap
    if (-not $m.Dragging) {
        $id = Get-ALPMapElementCountry $E.OriginalSource
        if ($id -ne $m.Hovered) {
            $m.Hovered = $id
            if ($m.OnHover) { & $m.OnHover $id }
        }
        return
    }
    $pos = $E.GetPosition($m.Canvas.Parent)
    $dx = $pos.X - $m.DragStart.X; $dy = $pos.Y - $m.DragStart.Y
    if (-not $m.Moved -and [Math]::Abs($dx) + [Math]::Abs($dy) -lt 4) { return }
    $m.Moved = $true
    if ($m.Dragging -eq 'Left' -and $m.Mode -eq 'Globe') {
        $factor = 0.3 / $m.Zoom
        $m.CenterLon = $m.DragOrigin.Lon - $dx * $factor
        while ($m.CenterLon -gt 180) { $m.CenterLon -= 360 }
        while ($m.CenterLon -lt -180) { $m.CenterLon += 360 }
        $m.CenterLat = [ALPMath]::Clamp($m.DragOrigin.Lat + $dy * $factor, -80, 80)
        Update-ALPMapGeometry
    }
    elseif ($m.Zoom -gt 1.0) {
        $m.PanX = $m.DragOrigin.PanX + $dx
        $m.PanY = $m.DragOrigin.PanY + $dy
        Set-ALPMapTransform
    }
}

function Stop-ALPMapDrag {
    param($E, [string]$Button)
    $m = $script:ALPMap
    if ($m.Dragging -ne $Button) { return }
    $m.Dragging = $null
    $m.Canvas.ReleaseMouseCapture()
    if ($Button -eq 'Left' -and -not $m.Moved) {
        $hit = $m.Canvas.InputHitTest($E.GetPosition($m.Canvas))
        $id = Get-ALPMapElementCountry $hit
        Set-ALPMapSelection $id
        if ($m.OnSelect) { & $m.OnSelect $id }
    }
}

function Set-ALPMapTransform {
    $m = $script:ALPMap
    $canvas = $m.Canvas
    if ($canvas.RenderTransform -isnot [System.Windows.Media.TransformGroup]) {
        $tg = [System.Windows.Media.TransformGroup]::new()
        $tg.Children.Add([System.Windows.Media.ScaleTransform]::new())
        $tg.Children.Add([System.Windows.Media.TranslateTransform]::new())
        $canvas.RenderTransform = $tg
    }
    $st = $canvas.RenderTransform.Children[0]; $tt = $canvas.RenderTransform.Children[1]
    $st.ScaleX = $m.Zoom; $st.ScaleY = $m.Zoom
    if ($m.Zoom -le 1.01) { $m.PanX = 0.0; $m.PanY = 0.0 }
    else {
        $maxX = $canvas.ActualWidth * ($m.Zoom - 1); $maxY = $canvas.ActualHeight * ($m.Zoom - 1)
        $m.PanX = [Math]::Max(- $maxX, [Math]::Min(0, $m.PanX))
        $m.PanY = [Math]::Max(- $maxY, [Math]::Min(0, $m.PanY))
    }
    $tt.X = $m.PanX; $tt.Y = $m.PanY
    $thickness = 0.6 / $m.Zoom
    foreach ($r in $m.Rings) {
        $r.Polygon.StrokeThickness = if ($r.CountryId -eq $m.Selected) { 2.2 / $m.Zoom } else { $thickness }
    }
    foreach ($mk in @($m.Markers) + @($m.Islands)) { $mk.Shape.RenderTransform = [System.Windows.Media.ScaleTransform]::new(1 / $m.Zoom, 1 / $m.Zoom, $mk.HalfW, $mk.HalfH) }
}

function Set-ALPMapProjection {
    param([ValidateSet('Flat', 'Globe')][string]$Mode)
    $m = $script:ALPMap
    $m.Mode = $Mode
    $m.Zoom = 1.0; $m.PanX = 0.0; $m.PanY = 0.0
    Set-ALPMapTransform
    Update-ALPMapGeometry
}

function Set-ALPMapCenter {
    param([double]$Lat, [double]$Lon)
    $m = $script:ALPMap
    $m.CenterLat = [ALPMath]::Clamp($Lat, -80, 80)
    $m.CenterLon = $Lon
    if ($m.Mode -eq 'Globe') { Update-ALPMapGeometry }
}

function Update-ALPMapGeometry {
    $m = $script:ALPMap
    if (-not $m) { return }
    $w = $m.Canvas.ActualWidth; $h = $m.Canvas.ActualHeight
    if ($w -lt 10 -or $h -lt 10) { return }
    $mode = if ($m.Mode -eq 'Globe') { 1 } else { 0 }
    $centerLon = if ($mode -eq 1) { $m.CenterLon } else { 0.0 }
    $cx = 0.0; $cy = 0.0; $scale = 0.0
    [ALPProjection]::Frame($mode, $w, $h, [ref]$cx, [ref]$cy, [ref]$scale)
    if ($mode -eq 1) {
        $m.Ocean.Visibility = 'Visible'; $m.FlatOcean.Visibility = 'Collapsed'
        $m.Ocean.Width = $scale * 2; $m.Ocean.Height = $scale * 2
        [System.Windows.Controls.Canvas]::SetLeft($m.Ocean, $cx - $scale)
        [System.Windows.Controls.Canvas]::SetTop($m.Ocean, $cy - $scale)
    }
    else {
        $m.Ocean.Visibility = 'Collapsed'; $m.FlatOcean.Visibility = 'Visible'
        $m.FlatOcean.Width = $scale * 360; $m.FlatOcean.Height = $scale * 180
        [System.Windows.Controls.Canvas]::SetLeft($m.FlatOcean, $cx - $scale * 180)
        [System.Windows.Controls.Canvas]::SetTop($m.FlatOcean, $cy - $scale * 90)
    }
    $visible = 0
    foreach ($r in $m.Rings) {
        $xy = [ALPProjection]::Project($r.Lats, $r.Lons, $mode, $w, $h, $m.CenterLat, $centerLon, [ref]$visible)
        if ($visible -eq 0) {
            if ($r.Polygon.Visibility -ne 'Collapsed') { $r.Polygon.Visibility = 'Collapsed' }
            continue
        }
        $r.Polygon.Points = [ALPMapGeometry]::ToPoints($xy)
        if ($r.Polygon.Visibility -ne 'Visible') { $r.Polygon.Visibility = 'Visible' }
    }
    foreach ($mk in $m.Markers) {
        if ($mk.Kind -ne 'Capital' -and -not $m.ShowIcons) {
            if ($mk.Shape.Visibility -ne 'Collapsed') { $mk.Shape.Visibility = 'Collapsed' }
            continue
        }
        $xy = [ALPProjection]::Project([double[]]@($mk.Lat), [double[]]@($mk.Lon), $mode, $w, $h, $m.CenterLat, $centerLon, [ref]$visible)
        $mk.Shape.Visibility = if ($visible -gt 0) { 'Visible' } else { 'Collapsed' }
        [System.Windows.Controls.Canvas]::SetLeft($mk.Shape, $xy[0] - $mk.HalfW)
        [System.Windows.Controls.Canvas]::SetTop($mk.Shape, $xy[1] - $mk.HalfH)
    }
    foreach ($mk in $m.Islands) {
        $xy = [ALPProjection]::Project([double[]]@($mk.Lat), [double[]]@($mk.Lon), $mode, $w, $h, $m.CenterLat, $centerLon, [ref]$visible)
        $mk.Shape.Visibility = if ($visible -gt 0) { 'Visible' } else { 'Collapsed' }
        [System.Windows.Controls.Canvas]::SetLeft($mk.Shape, $xy[0] - $mk.HalfW)
        [System.Windows.Controls.Canvas]::SetTop($mk.Shape, $xy[1] - $mk.HalfH)
    }
}

function Get-ALPSmallCountries {
    <#
    .SYNOPSIS
        Returns world-map countries whose land area is too small to see or click at world zoom.
    #>
    param([double]$MaxArea = 0.6)
    foreach ($c in (Get-ALPData).World) {
        $area = 0.0
        foreach ($ring in $c.rings) {
            $n = $ring.Count; $a = 0.0
            for ($i = 0; $i -lt $n; $i++) {
                $j = ($i + 1) % $n
                $a += [double]$ring[$i][1] * [double]$ring[$j][0] - [double]$ring[$j][1] * [double]$ring[$i][0]
            }
            $area += [Math]::Abs($a) / 2
        }
        if ($area -lt $MaxArea) { $c }
    }
}

function Set-ALPMapMarkers {
    <#
    .SYNOPSIS
        Draws a capital marker for every great power, then the icon layer.
    #>
    param([hashtable]$Game)
    $m = $script:ALPMap
    foreach ($mk in $m.Markers) { $m.Canvas.Children.Remove($mk.Shape) }
    $m.Markers.Clear()
    foreach ($id in @($Game.Powers.Keys | Sort-Object)) {
        $p = $Game.Powers[$id]
        $shape = [System.Windows.Shapes.Ellipse]::new()
        $shape.Width = 8; $shape.Height = 8
        $shape.Fill = Get-ALPBrush $p.Color
        $shape.Stroke = [System.Windows.Media.Brushes]::White
        $shape.StrokeThickness = $(if ($p.IsPlayer) { 2 } else { 1 })
        $shape.Tag = $(if ($p.Members.Count) { [string]$p.Members[0] } else { $null })
        $shape.ToolTip = "$($p.Capital.name) - capital of the $($p.Name)"
        [System.Windows.Controls.Panel]::SetZIndex($shape, 30)
        [void]$m.Canvas.Children.Add($shape)
        $m.Markers.Add(@{ Shape = $shape; Lat = [double]$p.Capital.lat; Lon = [double]$p.Capital.lon; Kind = 'Capital'; HalfW = 4.0; HalfH = 4.0 })
    }
    $m.IconSignature = $null
    Update-ALPMapIcons $Game -Force
}

function Set-ALPMapSelection {
    param([string]$CountryId)
    $m = $script:ALPMap
    $m.Selected = $CountryId
    $white = [System.Windows.Media.Brushes]::White
    $normal = Get-ALPBrush '#16202B'
    foreach ($r in $m.Rings) {
        $isSelected = $CountryId -and $r.CountryId -eq $CountryId
        $r.Polygon.Stroke = if ($isSelected) { $white } else { $normal }
        $r.Polygon.StrokeThickness = $(if ($isSelected) { 2.2 } else { 0.6 }) / $m.Zoom
    }
    $dotStroke = Get-ALPBrush '#9FB3C8'
    foreach ($mk in $m.Islands) {
        $isSelected = $CountryId -and $mk.CountryId -eq $CountryId
        $mk.Shape.Stroke = if ($isSelected) { $white } else { $dotStroke }
        $mk.Shape.StrokeThickness = if ($isSelected) { 2.0 } else { 0.8 }
    }
}

function Update-ALPMapColors {
    <#
    .SYNOPSIS
        Recolours the map from the game state using the current colour mode.
    #>
    param([hashtable]$Game, [string]$ColorMode)
    $m = $script:ALPMap
    if (-not $m) { return }
    if ($ColorMode) { $m.ColorMode = $ColorMode }
    $m.Game = $Game
    $colors = @{}
    foreach ($id in $Game.Countries.Keys) { $colors[$id] = Get-ALPCountryMapColor $Game $Game.Countries[$id] $m.ColorMode }
    foreach ($r in $m.Rings) {
        $color = $colors[$r.CountryId]
        if (-not $color) { $color = $script:ALPNeutralColor }
        $brush = Get-ALPBrush $color
        if (-not [object]::ReferenceEquals($r.Polygon.Fill, $brush)) { $r.Polygon.Fill = $brush }
    }
    foreach ($mk in $m.Islands) {
        $color = $colors[$mk.CountryId]
        if (-not $color) { $color = $script:ALPNeutralColor }
        $brush = Get-ALPBrush $color
        if (-not [object]::ReferenceEquals($mk.Shape.Fill, $brush)) { $mk.Shape.Fill = $brush }
    }
}
