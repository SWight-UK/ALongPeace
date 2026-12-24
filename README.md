# A Long Peace

A real-time, pausable grand-strategy game for PowerShell 7 + WPF, in the spirit of
*Balance of Power*, *Crisis in the Kremlin* and *Shadow President*.

It is 2026. The Soviet Union never fell. Some Warsaw Pact states broke away, but the
Cold War never really ended — it just got old. Lead one of eight powers and run
the whole state: the economy, the home front, science, the armed forces and
diplomacy. The game has no fixed victory. Climb the world rankings, hold your
country together, and keep world tension below 100. At 100 the long peace ends in
nuclear war.

![Map: alignment view on the globe](docs/screenshot.png)

## Quick start

```powershell
Install-Module ALongPeace -Scope CurrentUser
Import-Module ALongPeace
Start-ALongPeace                      # opens the start screen
Start-ALongPeace -PlayerId USA -Seed 7 # skips the start screen, reproducible game
```

For a local checkout, import `.\ALongPeace.psd1` instead.

Requires Windows and PowerShell 7.2 or later. WPF needs an STA thread, which is
the default in `pwsh`.

## Playable powers

| Id | Power | Government | Traits |
|----|-------|------------|--------|
| SOV | Soviet Union | One-party | Superpower, nuclear, multinational, command legacy |
| USA | United States | Democracy | Superpower, nuclear, reserve currency |
| GBR | United Kingdom | Democracy | Nuclear, financial centre, intelligence service |
| CHN | People's Republic of China | One-party | Nuclear, manufacturing base, rising power |
| IND | Republic of India | Democracy | Nuclear, rising power, non-aligned tradition |
| EUR | Eurozone Union | Democracy | Nuclear, single market, coalition |
| BRA | Federative Republic of Brazil | Democracy | Resource power, rising power, non-aligned |
| BND | Bandung Concord | Democracy | Rising power, non-aligned, maritime hub |

## How to play

- **Time.** Time runs on its own. Use the toolbar or the keyboard: **Space** pauses and resumes, **1/2/3** set the speed.
- **Economy.** Set taxes and total spending, and split the budget across Economy, Welfare, Science, Military, Security and Influence. One-off measures include stimulus, money printing, infrastructure and privatisation. Running deficits builds up debt, and debt brings interest and inflation.
- **Domestic.**
  - Public approval, elite support and regime stability are what keep you in power. Democracies face elections every four years. One-party states risk coups when elite support collapses.
  - Member states can rise up and secede if their unrest stays high. You can invest in them, grant autonomy or send security forces.
- **Science.** Choose from 14 research projects. They raise your technology level and give permanent bonuses. You can also steal technology from rivals.
- **Military.**
  - Set your posture (Defensive, Deterrent or Forward) and your DEFCON alert level.
  - One-off options: exercises, emergency procurement and nuclear modernisation.
  - You can intervene in unstable countries.
  - Independent countries can develop conflicts between government and opposition factions. Select a conflict to launch airstrikes or special-forces operations against either side, or deploy neutral peacekeepers even during fighting.
  - Airstrikes and special forces can also target rival powers from the Diplomacy panel. These actions raise world tension, especially against a great power.
  - Missions commit an air wing or armoured formation until completion or recall. Costs are paid upfront and are not refunded on cancellation; peacekeepers also cost upkeep while deployed.
  - Forward postures and high alert levels raise world tension.
- **Diplomacy.**
  - Click any country on the map. You can give aid, run cultural outreach, sign trade agreements, send military advisers, run covert operations or impose sanctions.
  - A country aligns with a power once that power's influence is at least 35 and 10 points ahead of anyone else.
  - With other great powers you can hold summits, propose arms-control treaties, impose sanctions or spy.
- **Policies.** There are 14 ongoing national policies across the five fields. Each costs influence points (IP) to enact, and some cannot be active at the same time.
- **Development.** Build major projects such as high-speed rail, power grids, deep-water ports, nuclear power, science cities, spaceports and air defences. You can also set conscription (manpower) and equipment readiness, build armour, air wings, missiles, submarines and carrier groups, and deploy fleets to sea zones.
- **Space.** Build a spaceport under **Economy → National infrastructure**, then use the Science panel to launch reconnaissance and communications satellites, a crewed space station, and scientific or prestige missions. Satellites and stations have operating costs and service lives; they can be decommissioned. Reconnaissance improves operation success, communications increases influence income, and a station supports research. Anti-satellite operations against rival satellites are available from the Diplomacy panel and raise tension. Each power can run five missions at once and maintain or launch up to three assets of each type.
- **More actions.** Science exchanges, lobbying, propaganda, arms sales and funding the opposition.
- **Crises.** There are 31 random crisis types: strikes, coups, spy scandals, border incidents, pandemics, cyber attacks, secession movements and more. Each has a deadline. If you don't decide in time, the default option happens. Your advisers' recommended option has a green border.
- **Year end.** On 1 January the game pauses and shows a year-in-review report. You then set the year's agenda, through a State of the Union address in democracies or a Party Congress in one-party states.
- **Tooltips.** Hover over a slider, button or research project to see its exact effects and ETA.
- **Map icons.** The map shows cities, armies, fleets and major infrastructure. You can switch the icons off from the map toolbar.

### Space and military missions

1. For a space mission, build a **Spaceport** in **Economy → National infrastructure** and wait for construction to finish. Choose a mission in **Science → Space programme**. Anti-satellite operations also require a spaceport; choose an existing rival satellite in **Diplomacy → Great-power relations**.
2. To act in a foreign conflict, select the country on the map. Its active-conflict controls appear in Diplomacy and Military. Choose peacekeeping or an airstrike/special-forces operation against the **Government** or **Opposition** faction. Direct attacks on another power are available under **Diplomacy → Great-power relations**.
3. Hover over a mission to see its cost, duration, success chance and any committed force. Review the confirmation before starting it. Active missions appear in the Science or Military panel, where you can cancel or recall them; upfront costs are not refunded. Successful satellites and stations appear in Science and can be decommissioned there.

Conflicts can arise in independent countries after sustained high unrest or a failed response to a client coup. Their intensity and government control change over time. Peacekeepers can deploy during fighting and reduce intensity; lower intensity can lead to a ceasefire. An attack during a ceasefire can restart fighting. When a conflict ends, its peacekeepers return and remaining faction operations are cancelled.

| Mission | Duration | Base success chance | Requirements and effects |
|---------|----------|---------------------|--------------------------|
| Reconnaissance satellite | 120 days | 85% | Spaceport; improves military, peacekeeping and anti-satellite mission chances |
| Communications satellite | 120 days | 85% | Spaceport; improves influence income |
| Crewed space station | 540 days | 75% | Spaceport; improves research output |
| Scientific space mission | 240 days | 80% | Spaceport; advances research or technology |
| Prestige space mission | 180 days | 80% | Spaceport; boosts approval and influence income on success |
| Anti-satellite operation | 30 days | 65% | Spaceport and a rival satellite; raises tension |
| Airstrike | 14 days | 70% | Available air wing; targets a conflict faction or another power |
| Special-forces operation | 21 days | 65% | Available armoured formation; targets a conflict faction or another power |
| Peacekeeping | 180 days | 80% | Available armoured formation and a foreign conflict; ongoing upkeep |

These are base chances: reconnaissance satellites improve operational chances, while conflict intensity reduces the peacekeeping chance. The preview shows the current chance; it is recalculated and locked in when the mission starts. Space assets have upkeep and expire after their service lives. Each power can have five active missions and up to three built or in-progress assets of each type.

### Map controls

- Left-drag rotates the globe. In flat-map mode it pans when zoomed in.
- The mouse wheel zooms toward the cursor.
- Right-drag pans.
- Click a country to select it. Small island states and territories, such as Mauritius or the Falklands, are shown as dots.
- The map-mode menu switches the colouring between alignment, stability, unrest and influence.

### Saving

Saves are JSON files (`*.alpsave.json`), stored in `Documents\ALongPeace` by default. The game also autosaves on the 1st of each month, keeping 3 rotating slots, and the start screen offers **Continue** to resume the latest one.
Existing version 1 and 2 saves are upgraded when loaded. The old scripted `Peacekeeping` and `SpaceProgramme` actions now return guidance instead of applying instant effects; use `Get-ALPMissionPreview` and `Start-ALPMission` for the timed replacements.

## Project layout

```
ALongPeace.psd1/.psm1   module manifest and loader
Public/                 Start-ALongPeace (the game window)
Private/Core.ps1        simulation: economy, politics, research, military, tension, rankings, save/load
Private/Actions.ps1     the decision API (actions, budget, fiscal policy, policies, research, posture)
Private/Operations.ps1  conflicts, space assets and timed military/space missions
Private/Crises.ps1      crisis engine and adviser heuristic
Private/AI.ps1          rule-based AI for the other seven powers
Private/Map*.ps1        globe/flat projection and WPF map control
Private/UI*.ps1         window, panels and controller
Data/*.json             powers, scenario, policies, research, crises, operations, world map
Tests/                  Pester tests
tools/                  Natural Earth map converter
```

The simulation is pure PowerShell and doesn't need WPF, so you can script it:

```powershell
$g = New-ALPGame -PlayerId CHN -Seed 1
Invoke-ALPAction -Game $g -PowerId CHN -Action Aid -Target PAK
Invoke-ALPDays -Game $g -Days 365
$g.Rankings | Format-Table
```

For example, to preview and start a timed airstrike against a great power:

```powershell
Import-Module .\ALongPeace.psd1
$g = New-ALPGame -PlayerId USA -Seed 7
$preview = Get-ALPMissionPreview -Game $g -PowerId USA -MissionId Airstrike -Target SOV
$preview | Format-List
if ($preview.Allowed) {
    $mission = Start-ALPMission -Game $g -PowerId USA -MissionId Airstrike -Target SOV
    if ($mission.Success) {
        Invoke-ALPDays -Game $g -Days $preview.Days
        $g.Log | Select-Object -Last 5
    } else {
        Write-Warning $mission.Message
    }
}
```

`Start-ALPMission` returns a mission ID. To cancel an in-progress mission, pass it to `Stop-ALPMission -Game $g -PowerId USA -MissionId $mission.MissionId`. For a conflict target, use the country ID as `-Target` and select `-Faction Government` or `-Faction Opposition`; peacekeeping needs the country ID but no faction. Anti-satellite missions use the rival power ID as `-Target` and the satellite's ID as `-AssetId`. Use `Remove-ALPSpaceAsset` to decommission an owned asset.

## Tests

```powershell
Invoke-Pester S:\Games\ALongPeace\Tests
```

The headless suite can be run without WPF smoke tests:

```powershell
pwsh -ExecutionPolicy Bypass -Command "Import-Module Pester -MinimumVersion 5.5 -MaximumVersion 5.99; `$cfg = New-PesterConfiguration; `$cfg.Run.Path = './Tests'; `$cfg.Filter.ExcludeTag = 'UI'; Invoke-Pester -Configuration `$cfg"
```

Run a reproducible long-term balance matrix:

```powershell
pwsh -ExecutionPolicy Bypass -File ./tools/Invoke-ALPBalanceTest.ps1 -PowerIds SOV,USA -Seeds 1,7,21 -Years 10 -OutPath ./balance-results.json
```

## Credits

- The map projection, map interaction and map converter are adapted from **PSExchangeClock** (MIT).
- Country shapes come from **Natural Earth** (public domain). The map uses the 1:110m set, with small island states and territories added from the 1:50m set; these show as small clickable dots.
- See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Licensed under MIT; see [LICENSE](LICENSE).
