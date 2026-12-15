# Map projection maths adapted from PSExchangeClock (MIT, (c) 2026 Steven Wight):
# equirectangular and orthographic "globe" projections. Improvements here: compiled for speed,
# back-hemisphere points are clamped to the globe's limb (so polygons are not torn) and a
# centred 2:1 equirectangular frame is used.
if (-not ('ALPProjection' -as [type])) {
    Add-Type -TypeDefinition @'
using System;

public static class ALPProjection
{
    const double Deg = Math.PI / 180.0;

    public static void Frame(int mode, double width, double height, out double cx, out double cy, out double scale)
    {
        cx = width / 2.0;
        cy = height / 2.0;
        if (mode == 1) { scale = Math.Min(width, height) / 2.0 * 0.92; }
        else { scale = Math.Min(width / 360.0, height / 180.0); }
    }

    // Returns interleaved x,y screen coordinates. visible = number of points on the front hemisphere.
    public static double[] Project(double[] lat, double[] lon, int mode, double width, double height,
                                   double centerLat, double centerLon, out int visible)
    {
        double cx, cy, scale;
        Frame(mode, width, height, out cx, out cy, out scale);
        int n = lat.Length;
        double[] xy = new double[n * 2];
        visible = 0;
        if (mode == 0)
        {
            for (int i = 0; i < n; i++)
            {
                double l = lon[i] - centerLon;
                while (l < -180) l += 360;
                while (l > 180) l -= 360;
                xy[2 * i] = cx + l * scale;
                xy[2 * i + 1] = cy - lat[i] * scale;
            }
            visible = n;
            return xy;
        }
        double sinC = Math.Sin(centerLat * Deg), cosC0 = Math.Cos(centerLat * Deg);
        for (int i = 0; i < n; i++)
        {
            double la = lat[i] * Deg, dl = (lon[i] - centerLon) * Deg;
            double cosLa = Math.Cos(la), sinLa = Math.Sin(la), cosDl = Math.Cos(dl);
            double cosc = sinC * sinLa + cosC0 * cosLa * cosDl;
            double x = cosLa * Math.Sin(dl);
            double y = cosC0 * sinLa - sinC * cosLa * cosDl;
            if (cosc < 0)
            {
                double len = Math.Sqrt(x * x + y * y);
                if (len > 1e-9) { x /= len; y /= len; } else { x = 0; y = 1; }
            }
            else { visible++; }
            xy[2 * i] = cx + x * scale;
            xy[2 * i + 1] = cy - y * scale;
        }
        return xy;
    }

    // Converts a screen point back to latitude/longitude. Returns false when outside the map.
    public static bool Unproject(double x, double y, int mode, double width, double height,
                                 double centerLat, double centerLon, out double lat, out double lon)
    {
        double cx, cy, scale;
        Frame(mode, width, height, out cx, out cy, out scale);
        lat = 0; lon = 0;
        if (mode == 0)
        {
            lat = (cy - y) / scale;
            lon = (x - cx) / scale + centerLon;
            while (lon < -180) lon += 360;
            while (lon > 180) lon -= 360;
            return Math.Abs(lat) <= 90 && Math.Abs((x - cx) / scale) <= 180;
        }
        double px = (x - cx) / scale, py = (cy - y) / scale;
        double rho = Math.Sqrt(px * px + py * py);
        if (rho > 1) return false;
        double c = Math.Asin(rho);
        double sinC = Math.Sin(centerLat * Deg), cosC0 = Math.Cos(centerLat * Deg);
        if (rho < 1e-12) { lat = centerLat; lon = centerLon; return true; }
        lat = Math.Asin(Math.Cos(c) * sinC + py * Math.Sin(c) * cosC0 / rho) / Deg;
        lon = centerLon + Math.Atan2(px * Math.Sin(c), rho * cosC0 * Math.Cos(c) - py * sinC * Math.Sin(c)) / Deg;
        while (lon < -180) lon += 360;
        while (lon > 180) lon -= 360;
        return true;
    }

    // Detects rings that wrap across the map edge in the flat projection after re-centring.
    public static bool WrapsAround(double[] xy, double width)
    {
        for (int i = 2; i < xy.Length; i += 2)
        {
            if (Math.Abs(xy[i] - xy[i - 2]) > width / 3.0) return true;
        }
        return false;
    }

    public static bool PointInRing(double lat, double lon, double[] lats, double[] lons)
    {
        bool inside = false;
        for (int i = 0, j = lats.Length - 1; i < lats.Length; j = i++)
        {
            if (((lats[i] > lat) != (lats[j] > lat)) &&
                (lon < (lons[j] - lons[i]) * (lat - lats[i]) / (lats[j] - lats[i]) + lons[i]))
            {
                inside = !inside;
            }
        }
        return inside;
    }
}
'@
}

function Convert-ALPLatLonToMap {
    <#
    .SYNOPSIS
        Projects one latitude/longitude to map coordinates. Mode is Flat or Globe.
    #>
    [CmdletBinding()]
    param(
        [double]$Lat, [double]$Lon,
        [ValidateSet('Flat', 'Globe')][string]$Mode = 'Flat',
        [double]$Width = 1000, [double]$Height = 500,
        [double]$CenterLat = 0, [double]$CenterLon = 0
    )
    $visible = 0
    $xy = [ALPProjection]::Project([double[]]@($Lat), [double[]]@($Lon), $(if ($Mode -eq 'Globe') { 1 } else { 0 }), $Width, $Height, $CenterLat, $CenterLon, [ref]$visible)
    [pscustomobject]@{ X = $xy[0]; Y = $xy[1]; Visible = ($visible -eq 1) }
}

function Find-ALPCountryAt {
    <#
    .SYNOPSIS
        Returns the id of the country containing a latitude/longitude, or $null.
    #>
    [CmdletBinding()]
    param([double]$Lat, [double]$Lon)
    if (-not $script:ALPRingCache) { $script:ALPRingCache = Get-ALPRingCache }
    foreach ($ring in $script:ALPRingCache) {
        if ($Lat -lt $ring.MinLat -or $Lat -gt $ring.MaxLat -or $Lon -lt $ring.MinLon -or $Lon -gt $ring.MaxLon) { continue }
        if ([ALPProjection]::PointInRing($Lat, $Lon, $ring.Lats, $ring.Lons)) { return $ring.CountryId }
    }
    $null
}

function Get-ALPRingCache {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($c in (Get-ALPData).World) {
        foreach ($ring in $c.rings) {
            $n = $ring.Count
            $lats = [double[]]::new($n); $lons = [double[]]::new($n)
            for ($i = 0; $i -lt $n; $i++) { $lats[$i] = [double]$ring[$i][0]; $lons[$i] = [double]$ring[$i][1] }
            $list.Add(@{
                    CountryId = $c.id; Lats = $lats; Lons = $lons
                    MinLat = [Linq.Enumerable]::Min($lats); MaxLat = [Linq.Enumerable]::Max($lats)
                    MinLon = [Linq.Enumerable]::Min($lons); MaxLon = [Linq.Enumerable]::Max($lons)
                })
        }
    }
    , $list.ToArray()
}
