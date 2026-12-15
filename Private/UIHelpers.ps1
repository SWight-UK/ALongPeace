$script:ALPEffectLabels = @{
    growth = 'growth'; unemployment = 'unemployment'; approval = 'approval'; elite = 'elite support'; stability = 'stability'
    spendRate = 'spending'; inflation = 'inflation'; research = 'research speed'; unrest = 'member unrest'; tension = 'tension/day'
    readiness = 'readiness'; militaryEfficiency = 'military efficiency'; influenceIncome = 'influence income'; tech = 'technology'
    covert = 'covert ops'; covertDefence = 'counter-intelligence'; crisisIntel = 'crisis intelligence'; deterrence = 'deterrence'
}
$script:ALPKindColors = @{ Critical = '#FF6B6B'; Crisis = '#FFA94D'; Major = '#FFD166'; Warning = '#F4A6A6'; Action = '#8EC5FF'; Info = '#8A99A8' }

function Format-ALPMoney {
    param([double]$Billions)
    $sign = if ($Billions -lt 0) { '-' } else { '' }
    $v = [Math]::Abs($Billions)
    if ($v -ge 1000) { return "$sign`$$([Math]::Round($v / 1000, 2))tn" }
    if ($v -ge 10) { return "$sign`$$([Math]::Round($v))bn" }
    "$sign`$$([Math]::Round($v, 1))bn"
}

function Format-ALPEffects {
    param($Effects)
    if (-not $Effects) { return '' }
    $parts = foreach ($k in ($Effects.Keys | Sort-Object)) {
        $v = [double]$Effects[$k]
        if ($v -eq 0) { continue }
        $label = if ($script:ALPEffectLabels[$k]) { $script:ALPEffectLabels[$k] } else { $k }
        $scaled = switch ($k) {
            { $_ -in 'spendRate' } { '{0:+0.#;-0.#}% GDP' -f ($v * 100) }
            { $_ -in 'research', 'militaryEfficiency', 'influenceIncome', 'covert', 'covertDefence', 'deterrence' } { '{0:+0;-0}%' -f ($v * 100) }
            default { '{0:+0.##;-0.##}' -f $v }
        }
        "$label $scaled"
    }
    $parts -join ', '
}

function New-UIText {
    param([string]$Text, [double]$Size = 12.5, [switch]$Bold, [string]$Color = '#D8E1EA', [switch]$NoWrap, [string]$Margin = '0,2,0,2')
    $tb = [System.Windows.Controls.TextBlock]::new()
    $tb.Text = $Text
    $tb.FontSize = $Size
    $tb.Foreground = Get-ALPBrush $Color
    if ($Bold) { $tb.FontWeight = 'SemiBold' }
    if (-not $NoWrap) { $tb.TextWrapping = 'Wrap' }
    $tb.Margin = $Margin
    $tb
}

function New-UIHeader {
    param([string]$Text)
    New-UIText $Text -Size 14 -Bold -Color '#9FD3FF' -Margin '0,12,0,4'
}

function New-UIRow {
    param([string]$Label, [string]$Value, [string]$Color = '#D8E1EA', [string]$Tip)
    $g = [System.Windows.Controls.Grid]::new()
    $c1 = [System.Windows.Controls.ColumnDefinition]::new(); $c1.Width = '170'
    $c2 = [System.Windows.Controls.ColumnDefinition]::new()
    $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
    $l = New-UIText $Label -Color '#8A99A8' -NoWrap -Margin '0,1,0,1'
    $v = New-UIText $Value -Color $Color -Margin '0,1,0,1'
    [System.Windows.Controls.Grid]::SetColumn($v, 1)
    [void]$g.Children.Add($l); [void]$g.Children.Add($v)
    if ($Tip) { $g.ToolTip = $Tip }
    $g
}

function New-UIBar {
    param([string]$Label, [double]$Value, [string]$Color, [string]$Text, [double]$Max = 100, [string]$Tip)
    if (-not $Color) { $Color = Get-ALPHeatColor ($Value / $Max * 100) }
    $g = [System.Windows.Controls.Grid]::new()
    $g.Margin = '0,2,0,2'
    foreach ($w in '170', '*', '70') { $cd = [System.Windows.Controls.ColumnDefinition]::new(); $cd.Width = $w; $g.ColumnDefinitions.Add($cd) }
    $l = New-UIText $Label -Color '#8A99A8' -NoWrap -Margin '0'
    $pb = [System.Windows.Controls.ProgressBar]::new()
    $pb.Minimum = 0; $pb.Maximum = $Max; $pb.Value = [ALPMath]::Clamp($Value, 0, $Max)
    $pb.Height = 10; $pb.Foreground = Get-ALPBrush $Color; $pb.Background = Get-ALPBrush '#1E2833'; $pb.BorderThickness = 0
    $pb.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($pb, 1)
    $t = New-UIText $(if ($Text) { $Text } else { [Math]::Round($Value).ToString() }) -NoWrap -Margin '6,0,0,0'
    [System.Windows.Controls.Grid]::SetColumn($t, 2)
    [void]$g.Children.Add($l); [void]$g.Children.Add($pb); [void]$g.Children.Add($t)
    if ($Tip) { $g.ToolTip = $Tip }
    $g
}

function New-UIButton {
    param([string]$Text, $Tag, [scriptblock]$OnClick, [string]$Tip, [bool]$Enabled = $true, [string]$Accent)
    $b = [System.Windows.Controls.Button]::new()
    $b.Content = $Text
    $b.Tag = $Tag
    $b.IsEnabled = $Enabled
    if ($Tip) { $b.ToolTip = $Tip; [System.Windows.Controls.ToolTipService]::SetShowOnDisabled($b, $true) }
    if ($Accent) { $b.BorderBrush = Get-ALPBrush $Accent; $b.BorderThickness = '2' }
    if ($OnClick) { $b.Add_Click($OnClick) }
    $b
}

function New-UIWrap {
    $w = [System.Windows.Controls.WrapPanel]::new()
    $w.Margin = '0,2,0,4'
    $w
}

function New-UICard {
    param([string]$Accent = '#2E4A66')
    $border = [System.Windows.Controls.Border]::new()
    $border.BorderBrush = Get-ALPBrush $Accent
    $border.BorderThickness = '1'
    $border.Background = Get-ALPBrush '#131C26'
    $border.CornerRadius = '4'
    $border.Padding = '8,6,8,6'
    $border.Margin = '0,3,0,3'
    $sp = [System.Windows.Controls.StackPanel]::new()
    $border.Child = $sp
    $border
}

function New-UIActionButton {
    <#
    .SYNOPSIS
        Creates a button for a one-off action; disabled with the reason as tooltip when unavailable.
    #>
    param([hashtable]$Game, [string]$Action, [string]$Target, [string]$Label)
    $def = $script:ALPActions[$Action]
    $player = $Game.Powers[$Game.PlayerId]
    $reason = Test-ALPAction $Game $player $Action $Target
    $text = if ($Label) { $Label } else { $def.Name }
    if ($def.IP -gt 0) { $text += " ($($def.IP) IP)" }
    $tip = $def.Description
    if ($reason) { $tip += "`n`nUnavailable: $reason" }
    New-UIButton $text @{ Action = $Action; Target = $Target } $script:ALPActionClick $tip (-not $reason)
}

$script:ALPActionClick = {
    param($s, $e)
    $t = $s.Tag
    $result = Invoke-ALPAction -Game $script:UI.Game -PowerId $script:UI.Game.PlayerId -Action $t.Action -Target $t.Target
    Show-ALPStatus $result.Message $(if ($result.Success) { '#8EC5FF' } else { '#F4A6A6' })
    Update-ALPUI -Full
}

$script:ALPPolicyClick = {
    param($s, $e)
    $t = $s.Tag
    $result = Set-ALPPolicy -Game $script:UI.Game -PowerId $script:UI.Game.PlayerId -PolicyId $t.Id -Enabled $t.Enable
    Show-ALPStatus $result.Message $(if ($result.Success) { '#8EC5FF' } else { '#F4A6A6' })
    Update-ALPUI -Full
}

function Add-UIPolicies {
    <#
    .SYNOPSIS
        Adds enact/repeal rows for every policy in a category.
    #>
    param([System.Windows.Controls.Panel]$Panel, [hashtable]$Game, [string]$Category)
    $data = Get-ALPData
    $player = $Game.Powers[$Game.PlayerId]
    [void]$Panel.Children.Add((New-UIHeader "$Category policies"))
    foreach ($p in $data.Policies) {
        if ($p.category -ne $Category) { continue }
        $active = $player.ActivePolicies -contains $p.id
        $card = New-UICard $(if ($active) { '#4FA36B' } else { '#24364A' })
        $sp = $card.Child
        [void]$sp.Children.Add((New-UIText "$($p.name)$(if ($active) { '  - ACTIVE' })" -Bold -Color $(if ($active) { '#9BE0B0' } else { '#D8E1EA' })))
        [void]$sp.Children.Add((New-UIText $p.description -Color '#A9B6C3' -Size 11.5))
        [void]$sp.Children.Add((New-UIText (Format-ALPEffects (Get-ALPEffectsWithTraits $p $player)) -Color '#C9B37A' -Size 11.5))
        $cost = [double]$p.enactCost.influencePoints
        $reason = $null
        if (-not $active) {
            if ($player.InfluencePoints -lt $cost) { $reason = "Needs $cost influence points." }
            foreach ($pair in $data.PolicyExclusions) {
                if ($pair -contains $p.id) {
                    $other = @($pair | Where-Object { $_ -ne $p.id })[0]
                    if ($player.ActivePolicies -contains $other) { $reason = "Conflicts with $($data.PolicyById[$other].name)." }
                }
            }
            $cd = $player.Cooldowns["Policy|$($p.id)"]
            if ($cd -and [int]$cd -gt $Game.Day) { $reason = 'Recently repealed.' }
        }
        $label = if ($active) { 'Repeal' } else { "Enact ($cost IP)" }
        $fx = Format-ALPEffects (Get-ALPEffectsWithTraits $p $player)
        $spend = if ($p.effects.spendRate) { "`nAdds $([Math]::Round([double]$p.effects.spendRate * 100, 1))% of GDP to spending ($(Format-ALPMoney ($player.Gdp * [double]$p.effects.spendRate))/yr)." } else { '' }
        $tip = if ($reason) { $reason }
        elseif ($active) { "Repeal: removes these ongoing effects: $fx.`nCannot be re-enacted for 60 days." }
        else { "Enact for $cost IP (you have $([Math]::Floor($player.InfluencePoints))).`nOngoing effects while active: $fx.$spend" }
        $btn = New-UIButton $label @{ Id = $p.id; Enable = (-not $active) } $script:ALPPolicyClick $tip (-not $reason)
        $btn.HorizontalAlignment = 'Left'
        [void]$sp.Children.Add($btn)
        [void]$Panel.Children.Add($card)
    }
}

function Show-ALPStatus {
    param([string]$Text, [string]$Color = '#D8E1EA')
    if (-not $script:UI) { return }
    $script:UI.Status.Text = $Text
    $script:UI.Status.Foreground = Get-ALPBrush $Color
    $script:UI.StatusUntil = [DateTime]::UtcNow.AddSeconds(6)
}
