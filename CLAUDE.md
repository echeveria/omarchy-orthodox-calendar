# Orthodox Calendar: notes for working on this plugin

An Omarchy shell plugin (`stoyan.orthodox-calendar`): an Orthodox cross in the bar that opens a card with the church calendar of the day. It lives in `~/.config/omarchy/plugins/stoyan.orthodox-calendar/`, which is also this git repository (`echeveria/omarchy-orthodox-calendar`) and the marketplace listing's source. Follow the `omarchy-make-plugin` skill for anything about the shell's kit.

## Files

- `BarWidget.qml`: the widget, the card, the two fetchers, everything visual.
- `Model.js`: pure functions (dates, URLs, parsing, recognising orthocal's English). No QML in it, so `tests/model.test.mjs` runs it under node. Put logic here whenever it can be pure.
- `Strings.qml`: the catalog loader. Like `Commons.Translations`, but with an `override` language so the card can speak another language than the desktop.
- `OrthodoxCross.qml`: the icon, drawn with rectangles because no icon font has the three-bar cross.
- `i18n/<code>.json`: one flat catalog per language. `en` is the fallback.
- `preview.png`: the marketplace card image.

## Where the data comes from

| Shown | Source |
|---|---|
| Day title, feasts, saints, tone, readings, old-style date | `orthocal.info/api/{gregorian\|julian}/Y/M/D/` (English only) |
| Fasting rule for laypeople, season, monastic rule, moon phase | OCMA-API, `ocma-api-e9870f.gitlab.io/data/{new\|old}/YEAR.json`, one file per year |
| Fasting, when the OCMA file cannot be had | orthocal's own fasting fields |
| Anything not in English | the catalog, never an API |

- The civil date goes in orthocal's path for both calendars; `julian` answers with the old calendar's day.
- OCMA's old-calendar files are keyed by Julian date, so `Model.fastYear` picks the file by Julian year and the parsed map is keyed by civil date (`date_new`).
- OCMA has no saints, feasts or readings; those fields are empty placeholders in every language.
- orthocal's `pascha_distance` is counted from the previous Pascha until the Triodion begins, then from the coming one.

## Translating orthocal's English

Nothing is machine-translated. `Model.js` recognises the shapes orthocal writes and names a catalog key; a catalog that lacks the key leaves the English as it came.

- Day titles: `titleKey` for named days ("Lazarus Saturday"), `titleRule` for numbered ones ("Tuesday of the 28th week after Pentecost").
- Feasts: `feastKeys` gives `feast.movable.<pascha distance>` and `feast.fixed.<church month>-<church day>`.
- Readings: `localizeReference` swaps book names (`book.<slug>`), `sourceParts` names the service.
- Saints stay in English until a catalog carries them. That needs a real dataset; do not invent one.

Adding a language: write `i18n/<code>.json` (the test requires it to cover every key the Bulgarian catalog has), add it to `LANGUAGES` and `LANGUAGE_CHOICES` in `Model.js`, to the `language` options in `manifest.json`, to the catalog list in the test, and to the README. If its church keeps the old calendar, add the code to `OLD_CALENDAR_LANGUAGES`.

Wording the owner has settled: Bulgarian says "зехтин", not "елей".

## Settings

`calendar` (`Auto`, `New`, `Old`; Auto is old for Russian, new otherwise), `language` (`System`, `English`, `Български`, `Русский`), `backgroundRefresh`. The card's two footer buttons save the first two with `omarchy bar set`, and the widget picks the change up live.

## Checking a change

```bash
node tests/model.test.mjs
omarchy plugin validate .
omarchy agent look plugin .          # renders the bar icon and lists QML errors; it cannot show the card
```

To see the card: `omarchy-shell shell summon stoyan.orthodox-calendar`, capture with `grim -g "x,y WxH" file.png`, then `omarchy-shell shell hide stoyan.orthodox-calendar`. Capture only the card's corner of the screen; the rest is the owner's open windows.

## Things that have bitten

- **The running shell keeps old QML and JS.** Catalog edits show at once, but a change to `.qml` or `Model.js` did not load on save or with `reloadPlugins` here. Run `omarchy-restart-shell` (the bar blinks) and say that you did.
- **A delegate's handler dies with the delegate.** Closing a list from inside one of its rows destroys the row and its scope mid-handler (`ReferenceError: root is not defined`). Read what you need from `modelData` first, close last.
- **`\uXXXX` in a tool call arrives decoded.** Written through a heredoc it became raw control characters in the source. Use `\x..`, `String.fromCharCode`, or write the file with a script.
- **Plugin `console.log` goes to the journal**: `journalctl --user -b --since "-1 min" | grep <marker>`. QML warnings for this plugin show there too.
- **`hyprctl dispatch` takes Lua here**: `hyprctl dispatch 'hl.dsp.focus({ workspace = "3" })'`.
- `qmllint` cannot resolve `qs.*` imports outside Quickshell; its import warnings are noise.

## Rules this plugin keeps

- Every `Text` is `Text.PlainText`. Text bound for the bar's tooltip goes through `Model.plain`.
- Network: fixed HTTPS hosts only, through `curl` with `--proto =https`, a timeout and `--max-filesize`, as an argv array. Responses are size-capped, validated against the date or year asked for, and bounded before display. Nothing is written to disk.
- `root.bar.run` only ever gets a command built from the widget's own constant values (`choose` checks the value against its list).

## Releasing to the marketplace

The listing is verified per exact commit. Any commit pushed after the verified one shows the listing as "Update unverified", so do not push between releases; collect changes and release together.

1. Bump `version` in `manifest.json`, update the README, run the checks.
2. Refresh `preview.png` if the card changed: on an empty workspace, with the language set to English, summon the card and take a full-screen `grim`. Look at the image before committing; never publish one with the owner's windows in it.
3. Commit and push, then open a "[Verify]: Orthodox Calendar <version>" issue on `omacom/omarchy-plugin-marketplace` in the form of `VERIFICATION.md` ("Verify and publish a newer upstream commit", plugin ID, repository URL, the full 40-character HEAD SHA). The bot validates; a maintainer approves.

Pushing and filing the issue act in the owner's name: ask first, every time.
