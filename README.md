# Stund

En liten tidsapp för Mac som bor i menyraden – en egen ersättare för Harvest med bara det som behövs.

- **Menyraden:** play/paus längst till vänster och tiden bredvid. Klicka på play/paus för att stoppa eller fortsätta senaste posten (högerklick gör samma sak). Klicka på tiden för att öppna panelen.
- **Panelen:** välj projekt, skriv en kommentar och starta klockan. Skriv en tid i det lilla fältet (`1:30`, `1,5` eller `90m`) för att lägga in tid i efterhand. Bläddra mellan dagar, fortsätt, redigera (dubbelklick) eller ta bort poster.
- **Tidsrapport:** välj period (bland annat 1–15 och 16–sista, eller eget intervall), kund, projekt och mall. Spara som PDF eller skriv ut.
- **Mallar:** rapporten formges i HTML och CSS. Mallarna ligger i `~/Library/Application Support/Stund/Mallar`.
- **Harvest:** projekt och historik hämtas in under Inställningar. Importen går att köra flera gånger.
- **Claude och DAY:** tillägget `Stund.mcpb` låter Claude och dashboarden DAY läsa tiderna.

All data ligger i en enda fil: `~/Library/Application Support/Stund/stund.json`.

## Bygga

Kräver macOS 13 eller senare och Xcode (eller Command Line Tools: `xcode-select --install`).

```bash
./scripts/build-app.sh        # → build/Stund.app, build/Stund.zip och build/Stund.mcpb
cp -R build/Stund.app /Applications/
```

Under utveckling: `swift run Stund` startar appen direkt, `swift test` och `node Tests/js/run.js` kör testerna.

GitHub Actions bygger appen på varje push till `main`. En tagg `v1.2.3` skapar en release.

> Appen är ad hoc-signerad. Laddar du ner den i stället för att bygga själv blockerar Gatekeeper
> den första gången: högerklicka och välj **Öppna**, eller kör
> `xattr -dr com.apple.quarantine /Applications/Stund.app`.

## Formge tidsrapporten

En mall är en vanlig HTML-fil med CSS i `<style>`. I rapportfönstret: **Ny mall från den här…** kopierar den valda mallen och öppnar kopian. Spara i din editor och växla tillbaka till Stund, så ritas förhandsvisningen om. Bilder och typsnitt som ligger i mallmappen går att länka med relativa sökvägar (`<img src="logo.svg">`).

Sidmarginalen sätts i mallen: `<meta name="stund:margin" content="18">` (millimeter). Pappersformatet är A4.

Mallspråket:

| Skriv | Betyder |
|---|---|
| `{{namn}}` | ett värde |
| `{{#lista}} … {{/lista}}` | upprepas för varje rad, eller visas om värdet finns |
| `{{^lista}} … {{/lista}}` | visas om listan är tom eller värdet saknas |
| `{{! text }}` | kommentar, skrivs inte ut |

Värden i mallen:

| Värde | Exempel |
|---|---|
| `title` | Tidsrapport |
| `period.label`, `period.from`, `period.to` | 1–15 november 2026, 2026-11-01, 2026-11-15 |
| `generated` | 16 november 2026 |
| `sender.name`, `sender.details`, `sender.lines` | från Inställningar. `sender.lines` är en lista, skriv `{{.}}` för raden |
| `client`, `project` | kundens namn om rapporten gäller en kund, annars tomt |
| `showAmounts` | sant om belopp ska visas och det finns något att visa |
| `total.hours`, `total.time` | 23,50 och 23:30 |
| `total.amount`, `total.vat`, `total.inclVat`, `total.vatPercent` | 27 612,50 kr … |
| `total.days`, `total.entries` | antal dagar och poster |
| `entries` | alla poster i datumordning |
| `days` | per dag: `label`, `date`, `hours`, `time`, `amount`, `entries` |
| `projects` | per projekt: `name`, `client`, `rate`, `hours`, `time`, `amount`, `entries` |
| `manyProjects`, `manyClients`, `empty` | sant/falskt |

Varje post (i `entries`) har: `date`, `dateLabel` (mån 9 nov), `dateShort` (9/11), `weekday`, `project`, `client`, `comment`, `hasComment`, `task`, `hours` (1,50), `time` (1:30), `rate`, `amount` och `firstOfDay`.

## Koppla till Claude och DAY

1. Bygg appen. Då skapas `build/Stund.mcpb`.
2. Dubbelklicka på filen, eller dra den till **Inställningar → Tillägg** i Claude-appen på Macen.
3. Tillägget ger tre verktyg som bara läser: `time_entries`, `projects` och `status`.

`time_entries` svarar i samma form som Projektpuls `harvest_time_entries` (`total`, `byDay`, `entries`), så DAY kan byta källa utan att räkna om något.

## Struktur

| Mapp | Innehåll |
|---|---|
| `Sources/StundKit` | Data, klocka, rapport och Harvest-import |
| `Sources/Stund` | Menyradsappen (AppKit + SwiftUI) |
| `Resources/report/render.js` | Rapportmotorn. Samma fil körs i appen och i testerna |
| `Resources/Mallar` | Startmallarna som kopieras till mallmappen |
| `bridge` | Tillägget till Claude (Node, inga beroenden) |
| `Tests` | Swift-tester och `Tests/js/run.js` |

Stund © DAY Studio AB.
