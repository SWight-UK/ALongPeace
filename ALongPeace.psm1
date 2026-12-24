foreach ($folder in 'Private', 'Public') {
    $path = Join-Path $PSScriptRoot $folder
    if (Test-Path $path) {
        foreach ($file in Get-ChildItem -Path $path -Filter '*.ps1' | Sort-Object Name) { . $file.FullName }
    }
}

Export-ModuleMember -Function @(
    'Start-ALongPeace'
    'New-ALPGame'
    'Invoke-ALPDay'
    'Invoke-ALPDays'
    'Invoke-ALPAction'
    'Get-ALPActionDefinitions'
    'Get-ALPActionPreview'
    'Get-ALPMissionPreview'
    'Start-ALPMission'
    'Stop-ALPMission'
    'Remove-ALPSpaceAsset'
    'Set-ALPBudget'
    'Set-ALPFiscalPolicy'
    'Set-ALPPolicy'
    'Get-ALPAvailableResearch'
    'Start-ALPResearch'
    'Set-ALPMilitaryPosture'
    'Get-ALPCrisisOptions'
    'Resolve-ALPCrisis'
    'Select-ALPCrisisOption'
    'New-ALPCrisis'
    'Save-ALPGame'
    'Import-ALPGame'
    'Get-ALPData'
)
