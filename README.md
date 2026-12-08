# Orthodox Calendar for Omarchy

An Orthodox cross in the Omarchy bar. Click it for the church calendar of the day:
the feasts and saints commemorated, the fasting rule, the tone and the readings.
Step to other days with the arrows; the dot returns to today.

Православен кръст в лентата на Omarchy, който отваря църковния календар за деня:
празници, светци, пост и четива.

## Install

```bash
omarchy plugin add https://github.com/echeveria/omarchy-orthodox-calendar --enable
omarchy bar put stoyan.orthodox-calendar --section right
```

## Use

- Left click: open or close the card. Middle click: fetch again after a failure.
- Hover: today's commemoration and fast.
- From a key binding: `omarchy-shell shell toggle stoyan.orthodox-calendar`.

## Settings

```bash
omarchy bar set stoyan.orthodox-calendar calendar Old            # Julian: Russia, Serbia, Georgia, Athos
omarchy bar set stoyan.orthodox-calendar calendar New            # Revised Julian: Bulgaria, Greece, Romania, OCA (default)
omarchy bar set stoyan.orthodox-calendar backgroundRefresh false --json
```

## Data and network

The calendar comes from the open [orthocal.info](https://orthocal.info) API
([source](https://github.com/brianglass/orthocal-python), MIT). It follows the
rubrics of the Orthodox Church in America, and its commemorations and reading
references are in English; the fasting rule and the interface are translated
(English and Bulgarian so far, one JSON file per language in `i18n/`). Local
practice differs between churches, so ask your parish about the fast.

The plugin talks to `https://orthocal.info` only, through `curl` with a
10-second timeout and a 1 MiB cap, and sends nothing but the date. It makes one
request per day viewed, plus one a day in the background for the tooltip unless
`backgroundRefresh` is off. Responses are validated, bounded and shown as plain
text; nothing is stored on disk.

## Dependencies

Omarchy 4.5 or newer and `curl`, both already on an Omarchy system.

## Tests

```bash
node tests/model.test.mjs
omarchy plugin validate .
```

## Remove

```bash
omarchy plugin remove stoyan.orthodox-calendar
```

## License

MIT
