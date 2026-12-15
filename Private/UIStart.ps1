$script:ALPFactionClick = {
    param($s, $e)
    Start-ALPGameSession (New-ALPGame -PlayerId $s.Tag -Seed (Get-Random -Minimum 1 -Maximum 2000000000))
}

function Build-ALPFactionCards {
    $ui = $script:UI
    $ui.FactionCards.Children.Clear()
    foreach ($p in (Get-ALPData).Powers) {
        $btn = [System.Windows.Controls.Button]::new()
        $btn.Width = 280; $btn.Height = 170; $btn.Margin = '6'
        $btn.HorizontalContentAlignment = 'Stretch'
        $btn.BorderBrush = Get-ALPBrush $p.color
        $btn.BorderThickness = '2'
        $btn.Tag = $p.id
        $sp = [System.Windows.Controls.StackPanel]::new()
        $sp.Margin = '4'
        [void]$sp.Children.Add((New-UIText $p.name -Size 15 -Bold -Color $p.color))
        $gov = if ($p.government -eq 'Democracy') { 'Democracy' } else { 'One-party state' }
        [void]$sp.Children.Add((New-UIText "$gov - $(@($p.members).Count) member states" -Size 11.5 -Color '#8A99A8'))
        [void]$sp.Children.Add((New-UIText $p.description -Size 11.5 -Color '#C2CDD8'))
        $btn.Content = $sp
        $btn.Add_Click($script:ALPFactionClick)
        [void]$ui.FactionCards.Children.Add($btn)
    }
}

function Show-ALPStartScreen {
    $ui = $script:UI
    Set-ALPSpeed 0
    $ui.MessageOverlay.Visibility = 'Collapsed'
    $ui.BtnStartCancel.Visibility = if ($ui.Game -and -not $ui.Game.Over) { 'Visible' } else { 'Collapsed' }
    $auto = Get-ALPLatestAutosave (Get-ALPSaveFolder)
    if ($auto) {
        $ui.BtnStartContinue.Content = "Continue (autosave $($auto.LastWriteTime.ToString('d MMM HH:mm')))"
        $ui.BtnStartContinue.Visibility = 'Visible'
    }
    else { $ui.BtnStartContinue.Visibility = 'Collapsed' }
    $ui.StartOverlay.Visibility = 'Visible'
}

function Get-ALPSaveFolder {
    $folder = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'ALongPeace'
    if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder) }
    $folder
}

function Save-ALPGameDialog {
    $ui = $script:UI
    if (-not $ui.Game) { return }
    Set-ALPSpeed 0
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.InitialDirectory = Get-ALPSaveFolder
    $dlg.Filter = 'A Long Peace save (*.alpsave.json)|*.alpsave.json'
    $dlg.FileName = "$($ui.Game.PlayerId)-$((Get-ALPDate $ui.Game).ToString('yyyy-MM-dd')).alpsave.json"
    if ($dlg.ShowDialog($ui.Window)) {
        try {
            Save-ALPGame -Game $ui.Game -Path $dlg.FileName
            Show-ALPStatus "Saved to $($dlg.FileName)" '#9BE0B0'
        }
        catch { Show-ALPStatus "Save failed: $($_.Exception.Message)" '#FF6B6B' }
    }
}

function Open-ALPGameDialog {
    $ui = $script:UI
    Set-ALPSpeed 0
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.InitialDirectory = Get-ALPSaveFolder
    $dlg.Filter = 'A Long Peace save (*.alpsave.json)|*.alpsave.json|All files (*.*)|*.*'
    if ($dlg.ShowDialog($ui.Window)) { Open-ALPGameFile $dlg.FileName }
}

function Open-ALPGameFile {
    param([string]$Path)
    try {
        Start-ALPGameSession (Import-ALPGame -Path $Path)
        Show-ALPStatus "Loaded $([IO.Path]::GetFileName($Path)). Paused." '#9BE0B0'
    }
    catch { Show-ALPStatus "Load failed: $($_.Exception.Message)" '#FF6B6B' }
}

function Invoke-ALPAutosave {
    $ui = $script:UI
    if (-not $ui.Autosave -or -not $ui.Game -or $ui.Game.Over) { return }
    try {
        [void](Save-ALPAutosave -Game $ui.Game -Folder (Get-ALPSaveFolder))
        Show-ALPStatus "Autosaved ($((Get-ALPDate $ui.Game).ToString('d MMM yyyy')))." '#7F8C99'
    }
    catch { Show-ALPStatus "Autosave failed: $($_.Exception.Message)" '#FF6B6B' }
}

function Invoke-ALPSmokeTest {
    <#
    .SYNOPSIS
        Drives the real window headlessly-ish: shows it, plays 30 days, exercises panels and closes.
    #>
    param([string]$PlayerId, [int]$Seed)
    $ui = $script:UI
    $window = $ui.Window
    $window.ShowInTaskbar = $false
    $window.Left = -4000; $window.WindowStartupLocation = 'Manual'
    $result = [ordered]@{ Shown = $false; Days = 0; Polygons = 0; VisiblePolygons = 0; PanelsBuilt = 0; CrisesSeen = 0; Errors = $ui.Errors }
    $window.Add_ContentRendered({
            $ui = $script:UI
            try {
                Start-ALPGameSession (New-ALPGame -PlayerId $script:ALPSmokePlayer -Seed $script:ALPSmokeSeed)
                if ($script:ALPSmokeSetup) { & $script:ALPSmokeSetup $ui.Game }
                Update-ALPMapGeometry
                $script:ALPSmokeResult.Shown = $true
                Set-ALPSpeed 3
                for ($t = 0; $t -lt 40 -and $ui.Game.Day -lt 30; $t++) {
                    $ui.DayAccumulator = 1.0
                    Invoke-ALPTick
                    if (@($ui.Game.ActiveCrises | Where-Object { $_.PowerId -eq $ui.Game.PlayerId }).Count) {
                        $script:ALPSmokeResult.CrisesSeen++
                        $c = @($ui.Game.ActiveCrises | Where-Object { $_.PowerId -eq $ui.Game.PlayerId })[0]
                        [void](Resolve-ALPCrisis -Game $ui.Game -CrisisId $c.Id -Option 0)
                    }
                    Set-ALPSpeed 3
                }
                $sel = @($ui.Game.Countries.Values | Where-Object { -not $_.Owner } | Sort-Object Id)[0].Id
                Select-ALPCountry $sel
                Set-ALPMapProjection Flat
                Set-ALPMapProjection Globe
                foreach ($mode in 'Stability', 'Unrest', 'Influence', 'Alignment') { Update-ALPMapColors $ui.Game $mode }
                Update-ALPPanels -All
                foreach ($name in $script:ALPPanelBuilders.Keys) { if ($ui[$name].Children.Count -gt 0) { $script:ALPSmokeResult.PanelsBuilt++ } }
                $btn = $null
                foreach ($child in $ui.PanelDiplomacy.Children) { if ($child -is [System.Windows.Controls.WrapPanel]) { $btn = @($child.Children | Where-Object { $_.IsEnabled })[0]; if ($btn) { break } } }
                if ($btn) { $btn.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent)) }
                Update-ALPUI -Full
                $script:ALPSmokeResult.Days = $ui.Game.Day
                $script:ALPSmokeResult.Polygons = $script:ALPMap.Rings.Count
                $script:ALPSmokeResult.VisiblePolygons = @($script:ALPMap.Rings | Where-Object { $_.Polygon.Visibility -eq 'Visible' }).Count
            }
            catch { $script:UI.Errors.Add($_) }
            finally {
                if ($script:ALPSmokeSnapshot) {
                    try {
                        if ($null -ne $script:ALPSmokeTab) { $script:UI.Tabs.SelectedIndex = $script:ALPSmokeTab; Update-ALPPanels }
                        $w = $script:UI.Window
                        $w.UpdateLayout()
                        $bmp = [System.Windows.Media.Imaging.RenderTargetBitmap]::new([int]$w.ActualWidth, [int]$w.ActualHeight, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
                        $bmp.Render($w.Content)
                        $enc = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
                        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bmp))
                        $fs = [IO.File]::Create($script:ALPSmokeSnapshot)
                        try { $enc.Save($fs) } finally { $fs.Dispose() }
                    }
                    catch { $script:UI.Errors.Add($_) }
                }
                $script:UI.Window.Close()
            }
        })
    $script:ALPSmokePlayer = $PlayerId
    $script:ALPSmokeSeed = $Seed
    $script:ALPSmokeResult = $result
    [void]$window.ShowDialog()
    [pscustomobject]$result
}
