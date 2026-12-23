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
  - Forward postures and high alert levels raise world tension.
- **Diplomacy.**
  - Click any country on the map. You can give aid, run cultural outreach, sign trade agreements, send military advisers, run covert operations or impose sanctions.
  - A country aligns with a power once that power's influence is at least 35 and 10 points ahead of anyone else.
  - With other great powers you can hold summits, propose arms-control treaties, impose sanctions or spy.
- **Policies.** There are 14 ongoing national policies across the five fields. Each costs influence points (IP) to enact, and some cannot be active at the same time.
- **Development.** Build major projects such as high-speed rail, power grids, deep-water ports, nuclear power, science cities, spaceports and air defences. You can also set conscription (manpower) and equipment readiness, build armour, air wings, missiles, submarines and carrier groups, and deploy fleets to sea zones.
- **More actions.** Space programmes, science exchanges, lobbying, propaganda, arms sales, funding the opposition and peacekeeping missions.
- **Crises.** There are 31 random crisis types: strikes, coups, spy scandals, border incidents, pandemics, cyber attacks, secession movements and more. Each has a deadline. If you don't decide in time, the default option happens. Your advisers' recommended option has a green border.
- **Year end.** On 1 January the game pauses and shows a year-in-review report. You then set the year's agenda, through a State of the Union address in democracies or a Party Congress in one-party states.
- **Tooltips.** Hover over a slider, button or research project to see its exact effects and ETA.
- **Map icons.** The map shows cities, armies, fleets and major infrastructure. You can switch the icons off from the map toolbar.

### Map controls

- Left-drag rotates the globe. In flat-map mode it pans when zoomed in.
- The mouse wheel zooms toward the cursor.
- Right-drag pans.
- Click a country to select it. Small island states and territories, such as Mauritius or the Falklands, are shown as dots.
- The map-mode menu switches the colouring between alignment, stability, unrest and influence.

### Saving

Saves are JSON files (`*.alpsave.json`), stored in `Documents\ALongPeace` by default. The game also autosaves on the 1st of each month, keeping 3 rotating slots, and the start screen offers **Continue** to resume the latest one.

## Project layout

```
ALongPeace.psd1/.psm1   module manifest and loader
Public/                 Start-ALongPeace (the game window)
Private/Core.ps1        simulation: economy, politics, research, military, tension, rankings, save/load
Private/Actions.ps1     the decision API (actions, budget, fiscal policy, policies, research, posture)
Private/Crises.ps1      crisis engine and adviser heuristic
Private/AI.ps1          rule-based AI for the other seven powers
Private/Map*.ps1        globe/flat projection and WPF map control
Private/UI*.ps1         window, panels and controller
Data/*.json             powers, scenario, policies, research, crises, world map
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
