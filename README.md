# Orthodox Calendar for Omarchy

An Orthodox cross in the Omarchy bar. Click it for the church calendar of the day:
the feasts and saints commemorated, the fasting rule for laypeople and monastics,
the tone and the readings.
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
- Under the tone the card names the phase of the moon, or the next one and its date.
- From a key binding: `omarchy-shell shell toggle stoyan.orthodox-calendar`.

## Settings

```bash
omarchy bar set stoyan.orthodox-calendar calendar Old            # Julian: Russia, Serbia, Georgia, Athos
omarchy bar set stoyan.orthodox-calendar calendar New            # Revised Julian: Bulgaria, Greece, Romania, OCA
omarchy bar set stoyan.orthodox-calendar calendar Auto           # by language (default): Old for Russian, New otherwise
omarchy bar set stoyan.orthodox-calendar language Български       # or English, Русский; System follows Omarchy (default)
omarchy bar set stoyan.orthodox-calendar backgroundRefresh false --json
```

`language` lets the calendar speak another language than the rest of the desktop.
Both choices also sit at the foot of the card: each button names the current
calendar or language and opens its list, and picking one saves the setting
with `omarchy bar set`.

## Data and network

Two open sources, no keys:

- Feasts, saints, tone and readings come from the [orthocal.info](https://orthocal.info)
  API ([source](https://github.com/brianglass/orthocal-python), MIT). It follows
  the rubrics of the Orthodox Church in America and answers in English.
- The fasting rule comes from [OCMA-API](https://ocma-api-e9870f.gitlab.io) (MIT):
  the season, what laypeople keep that day, the monastic rule where it differs,
  and the phases of the moon. It is one static file per church year, 1924-2099.
  If that file cannot be had, the card shows orthocal's fasting fields instead.

The interface and the fasting rule are translated (English, Bulgarian and Russian so far,
one JSON file per language in `i18n/`). A catalog can also name what orthocal
sends in English, and the Bulgarian and Russian ones do: the day's title ("Tuesday of the
28th week after Pentecost"), the great feasts by date and by distance from
Pascha, the books of the Bible in reading references, and the services the
readings belong to. The saints of the day stay in English until a catalog
carries them. Local practice differs between churches, so ask your parish about
the fast.

The plugin talks to `https://orthocal.info` and `https://ocma-api-e9870f.gitlab.io`
only, through `curl` with a timeout and a size cap, and sends nothing but the
date or year in the address. It makes one orthocal request per day viewed and
one OCMA request per year viewed, plus today's in the background for the
tooltip unless `backgroundRefresh` is off. Responses are validated, bounded and
shown as plain text; nothing is stored on disk.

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
