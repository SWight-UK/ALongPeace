function Start-ALongPeace {
    <#
    .SYNOPSIS
        Launches the A Long Peace strategy game window.
    .PARAMETER PlayerId
        Skip the start screen and lead this power (SOV, USA, GBR, CHN, IND, EUR, BRA, BND).
    .PARAMETER Seed
        Random seed for a reproducible game.
    .PARAMETER SmokeTest
        Builds the UI, simulates 30 days, exercises every panel, closes the window and returns a result object.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('SOV', 'USA', 'GBR', 'CHN', 'IND', 'EUR', 'BRA', 'BND')][string]$PlayerId,
        [int]$Seed = (Get-Random -Minimum 1 -Maximum 2000000000),
        [switch]$SmokeTest
    )
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
        throw 'A Long Peace needs an STA thread. Run it from pwsh/powershell normally (not with -MTA).'
    }
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    $window = [System.Windows.Markup.XamlReader]::Parse($script:ALPWindowXaml)
    $ui = @{
        Window = $window; Game = $null; SpeedIndex = 0; DayAccumulator = 0.0; Errors = [System.Collections.Generic.List[object]]::new()
        PendingBudget = @{}; SeenCrises = [System.Collections.Generic.List[object]]::new(); Seed = $Seed; Autosave = -not $SmokeTest
    }
    foreach ($name in @('MainGrid', 'BtnPause', 'BtnSpeed1', 'BtnSpeed2', 'BtnSpeed3', 'BtnSave', 'BtnLoad', 'BtnNew', 'TxtDate', 'PlayerSwatch', 'TxtPlayer',
            'TxtStats', 'TensionBar', 'TxtTension', 'MapHost', 'MapCanvas', 'CmbMapMode', 'BtnProjection', 'BtnCenter', 'ChkMapIcons', 'TxtHover', 'TxtStatus', 'Tabs',
            'CrisisPanel', 'ChkWorldNews', 'LstLog', 'StartOverlay', 'FactionCards', 'BtnStartContinue', 'BtnStartLoad', 'BtnStartCancel', 'MessageOverlay',
            'TxtMessageTitle', 'TxtMessageBody', 'BtnMessageNew', 'BtnMessageClose') + @($script:ALPPanelBuilders.Keys)) {
        $ui[$name] = $window.FindName($name)
    }
    $ui.Status = $ui.TxtStatus
    $script:UI = $ui

    [void](Initialize-ALPMapView -Canvas $ui.MapCanvas -OnSelect { param($id) Select-ALPCountry $id } -OnHover { param($id) $script:UI.TxtHover.Text = Get-ALPHoverText $id })

    $ui.BtnPause.Add_Click({ Set-ALPSpeed 0 })
    $ui.BtnSpeed1.Add_Click({ Set-ALPSpeed 1 })
    $ui.BtnSpeed2.Add_Click({ Set-ALPSpeed 2 })
    $ui.BtnSpeed3.Add_Click({ Set-ALPSpeed 3 })
    $ui.BtnSave.Add_Click({ Save-ALPGameDialog })
    $ui.BtnLoad.Add_Click({ Open-ALPGameDialog })
    $ui.BtnStartLoad.Add_Click({ Open-ALPGameDialog })
    $ui.BtnStartContinue.Add_Click({ Open-ALPGameFile (Get-ALPLatestAutosave (Get-ALPSaveFolder)).FullName })
    $ui.BtnNew.Add_Click({ Show-ALPStartScreen })
    $ui.BtnMessageNew.Add_Click({ Show-ALPStartScreen })
    $ui.BtnMessageClose.Add_Click({ $script:UI.MessageOverlay.Visibility = 'Collapsed' })
    $ui.BtnStartCancel.Add_Click({ $script:UI.StartOverlay.Visibility = 'Collapsed' })
    $ui.BtnProjection.Add_Click({
            $m = $script:ALPMap
            $next = if ($m.Mode -eq 'Globe') { 'Flat' } else { 'Globe' }
            Set-ALPMapProjection $next
            $script:UI.BtnProjection.Content = if ($next -eq 'Globe') { 'Flat map' } else { 'Globe' }
        })
    $ui.BtnCenter.Add_Click({
            $g = $script:UI.Game
            if ($g) { $cap = $g.Powers[$g.PlayerId].Capital; Set-ALPMapCenter ([double]$cap.lat) ([double]$cap.lon) }
        })
    $ui.CmbMapMode.Add_SelectionChanged({
            $ui = $script:UI
            if ($ui.Game) { Update-ALPMapColors $ui.Game ([string]$ui.CmbMapMode.SelectedItem.Content) }
        })
    $ui.ChkWorldNews.Add_Click({ Update-ALPLog -Rebuild })
    $ui.ChkMapIcons.Add_Click({ Set-ALPMapIconsVisible ([bool]$script:UI.ChkMapIcons.IsChecked) })
    $ui.Tabs.Add_SelectionChanged({
            param($s, $e)
            if ($e.OriginalSource -eq $script:UI.Tabs -and $script:UI.Game) { Update-ALPPanels }
        })
    $window.Add_PreviewKeyDown({
            param($s, $e)
            $ui = $script:UI
            if ($e.OriginalSource -is [System.Windows.Controls.Primitives.TextBoxBase]) { return }
            switch ($e.Key) {
                'Space' { if ($ui.SpeedIndex -eq 0) { Set-ALPSpeed $(if ($ui.LastSpeed) { $ui.LastSpeed } else { 1 }) } else { $ui.LastSpeed = $ui.SpeedIndex; Set-ALPSpeed 0 }; $e.Handled = $true }
                'D1' { Set-ALPSpeed 1 } 'D2' { Set-ALPSpeed 2 } 'D3' { Set-ALPSpeed 3 }
            }
        })

    Build-ALPFactionCards
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(250)
    $timer.Add_Tick({ Invoke-ALPTick })
    $ui.Timer = $timer
    $window.Add_Closed({ $script:UI.Timer.Stop() })

    if ($SmokeTest) { return Invoke-ALPSmokeTest -PlayerId $(if ($PlayerId) { $PlayerId } else { 'SOV' }) -Seed $Seed }

    $window.Add_ContentRendered({
            param($s, $e)
            Update-ALPMapGeometry
        })
    if ($PlayerId) { Start-ALPGameSession (New-ALPGame -PlayerId $PlayerId -Seed $Seed) }
    else { Show-ALPStartScreen }
    $timer.Start()
    [void]$window.ShowDialog()
    $timer.Stop()
    if ($ui.Errors.Count) { Write-Warning "$($ui.Errors.Count) error(s) occurred; first: $($ui.Errors[0])" }
}
