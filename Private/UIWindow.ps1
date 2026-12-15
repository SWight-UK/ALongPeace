$script:ALPWindowXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="A Long Peace" Width="1560" Height="940" MinWidth="1100" MinHeight="700"
        Background="#0E141B" Foreground="#D8E1EA" FontFamily="Segoe UI" WindowStartupLocation="CenterScreen">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Background" Value="#1C2A38"/>
      <Setter Property="Foreground" Value="#D8E1EA"/>
      <Setter Property="BorderBrush" Value="#2E4A66"/>
      <Setter Property="Padding" Value="8,3"/>
      <Setter Property="Margin" Value="0,2,6,2"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="3" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#28405A"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="#5C6B7A"/><Setter TargetName="b" Property="Background" Value="#141D27"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Foreground" Value="#D8E1EA"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <Border x:Name="b" Background="#141D27" BorderBrush="#2E4A66" BorderThickness="1,1,1,0" Padding="6,4" Margin="0,0,1,0" CornerRadius="3,3,0,0">
              <ContentPresenter ContentSource="Header"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#24384D"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ToolTip">
      <Setter Property="Background" Value="#1C2A38"/><Setter Property="Foreground" Value="#D8E1EA"/><Setter Property="MaxWidth" Value="360"/>
      <Setter Property="ContentTemplate"><Setter.Value><DataTemplate><TextBlock Text="{Binding}" TextWrapping="Wrap"/></DataTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid>
    <Grid x:Name="MainGrid">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="230"/>
      </Grid.RowDefinitions>
      <Border Grid.Row="0" Background="#121B24" BorderBrush="#24364A" BorderThickness="0,0,0,1" Padding="10,6">
        <DockPanel LastChildFill="True">
          <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
            <Button x:Name="BtnPause" Content="Pause" Width="56"/>
            <Button x:Name="BtnSpeed1" Content="1x" Width="38"/>
            <Button x:Name="BtnSpeed2" Content="2x" Width="38"/>
            <Button x:Name="BtnSpeed3" Content="4x" Width="38"/>
            <Rectangle Width="12"/>
            <Button x:Name="BtnSave" Content="Save"/>
            <Button x:Name="BtnLoad" Content="Load"/>
            <Button x:Name="BtnNew" Content="New game"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <TextBlock x:Name="TxtDate" FontSize="18" FontWeight="SemiBold" Width="150" VerticalAlignment="Center"/>
            <Border x:Name="PlayerSwatch" Width="14" Height="14" CornerRadius="7" Margin="0,0,6,0" VerticalAlignment="Center"/>
            <TextBlock x:Name="TxtPlayer" FontSize="15" FontWeight="SemiBold" Margin="0,0,16,0" VerticalAlignment="Center"/>
            <TextBlock x:Name="TxtStats" FontSize="12.5" Foreground="#A9B6C3" VerticalAlignment="Center"/>
            <TextBlock Text="  Tension" Foreground="#8A99A8" Margin="14,0,6,0" VerticalAlignment="Center"/>
            <ProgressBar x:Name="TensionBar" Width="140" Height="12" Minimum="0" Maximum="100" Background="#1E2833" BorderThickness="0" VerticalAlignment="Center"/>
            <TextBlock x:Name="TxtTension" Margin="6,0,0,0" Width="34" VerticalAlignment="Center"/>
          </StackPanel>
        </DockPanel>
      </Border>
      <Grid Grid.Row="1">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="500"/>
        </Grid.ColumnDefinitions>
        <Border x:Name="MapHost" Grid.Column="0" ClipToBounds="True" Background="#0A0F14">
          <Grid>
            <Canvas x:Name="MapCanvas"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="8">
              <ComboBox x:Name="CmbMapMode" Width="120" SelectedIndex="0">
                <ComboBoxItem Content="Alignment"/><ComboBoxItem Content="Stability"/><ComboBoxItem Content="Unrest"/><ComboBoxItem Content="Influence"/>
              </ComboBox>
              <Button x:Name="BtnProjection" Content="Flat map" Margin="6,0,0,0"/>
              <Button x:Name="BtnCenter" Content="Centre on home"/>
              <CheckBox x:Name="ChkMapIcons" Content="Icons" IsChecked="True" Foreground="#D8E1EA" VerticalAlignment="Center" Margin="8,0,0,0"
                        ToolTip="Show cities, forces, fleets and infrastructure on the map. Hover an icon for details."/>
            </StackPanel>
            <Border HorizontalAlignment="Left" VerticalAlignment="Bottom" Margin="8" Background="#CC0E141B" CornerRadius="3" Padding="8,4">
              <TextBlock x:Name="TxtHover" Text="Drag to rotate, wheel to zoom, click a country." Foreground="#A9B6C3"/>
            </Border>
            <TextBlock x:Name="TxtStatus" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="8" FontSize="13" FontWeight="SemiBold" TextWrapping="Wrap" MaxWidth="520"/>
          </Grid>
        </Border>
        <TabControl x:Name="Tabs" Grid.Column="1" Background="#101820" BorderBrush="#2E4A66" Padding="0">
          <TabItem Header="Overview"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelOverview" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="Economy"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelEconomy" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="Domestic"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelDomestic" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="Science"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelScience" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="Military"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelMilitary" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="Diplomacy"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelDiplomacy" Margin="10"/></ScrollViewer></TabItem>
          <TabItem Header="World"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelWorld" Margin="10"/></ScrollViewer></TabItem>
        </TabControl>
      </Grid>
      <Grid Grid.Row="2">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="560"/>
        </Grid.ColumnDefinitions>
        <Border Grid.Column="0" BorderBrush="#FFA94D" BorderThickness="0,2,0,0" Background="#15110C">
          <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="CrisisPanel" Margin="10,6"/></ScrollViewer>
        </Border>
        <DockPanel Grid.Column="1" Background="#0F161E">
          <DockPanel DockPanel.Dock="Top" Margin="8,4">
            <CheckBox x:Name="ChkWorldNews" DockPanel.Dock="Right" Content="World news" Foreground="#A9B6C3"/>
            <TextBlock Text="News" FontWeight="SemiBold" Foreground="#9FD3FF"/>
          </DockPanel>
          <ListBox x:Name="LstLog" Background="#0F161E" BorderThickness="0" Foreground="#D8E1EA" ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
        </DockPanel>
      </Grid>
    </Grid>
    <Border x:Name="StartOverlay" Background="#F20B1016" Visibility="Collapsed">
      <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center" MaxWidth="1200">
        <TextBlock Text="A LONG PEACE" FontSize="44" FontWeight="Bold" Foreground="#9FD3FF" HorizontalAlignment="Center"/>
        <TextBlock Text="The Soviet Union never fell. The Cold War never ended - it just got old. Choose the power you will lead."
                   FontSize="15" Foreground="#A9B6C3" HorizontalAlignment="Center" Margin="0,6,0,20" TextWrapping="Wrap"/>
        <WrapPanel x:Name="FactionCards" HorizontalAlignment="Center"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,16,0,0">
          <Button x:Name="BtnStartContinue" Content="Continue" Visibility="Collapsed"/>
          <Button x:Name="BtnStartLoad" Content="Load saved game"/>
          <Button x:Name="BtnStartCancel" Content="Back to game" Visibility="Collapsed"/>
        </StackPanel>
      </StackPanel>
    </Border>
    <Border x:Name="MessageOverlay" Background="#E60B1016" Visibility="Collapsed">
      <Border Background="#131C26" BorderBrush="#FF6B6B" BorderThickness="2" CornerRadius="6" Padding="24" MaxWidth="620" VerticalAlignment="Center" HorizontalAlignment="Center">
        <StackPanel>
          <TextBlock x:Name="TxtMessageTitle" FontSize="26" FontWeight="Bold" Foreground="#FF8A8A"/>
          <TextBlock x:Name="TxtMessageBody" FontSize="14" TextWrapping="Wrap" Margin="0,10,0,16" Foreground="#D8E1EA"/>
          <StackPanel Orientation="Horizontal">
            <Button x:Name="BtnMessageNew" Content="New game"/>
            <Button x:Name="BtnMessageClose" Content="Close"/>
          </StackPanel>
        </StackPanel>
      </Border>
    </Border>
  </Grid>
</Window>
'@

$script:ALPSpeeds = @(0, 1, 3, 7)
$script:ALPPanelBuilders = [ordered]@{
    PanelOverview  = 'Build-ALPOverviewPanel'
    PanelEconomy   = 'Build-ALPEconomyPanel'
    PanelDomestic  = 'Build-ALPDomesticPanel'
    PanelScience   = 'Build-ALPSciencePanel'
    PanelMilitary  = 'Build-ALPMilitaryPanel'
    PanelDiplomacy = 'Build-ALPDiplomacyPanel'
    PanelWorld     = 'Build-ALPWorldPanel'
}
