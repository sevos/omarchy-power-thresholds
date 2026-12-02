# Power thresholds

An Omarchy shell plugin that switches power profiles by battery level.

Omarchy remembers one power profile for running plugged in and one for running on battery. This plugin adds thresholds below which other profiles apply. For example:

| Battery | Plugged in | On battery |
|---|---|---|
| 50–100% | performance | balanced |
| 20–49% | balanced | power-saver |
| 0–19% | power-saver | power-saver |

A bar widget shows the band in effect (`<50` with an arrow below a threshold). Click it to see the whole table.

## Install

```bash
omarchy plugin add https://github.com/sevos/omarchy-power-thresholds.git --enable
ln -s ~/.config/omarchy/plugins/sevos.power-thresholds/bin/power-thresholds ~/.local/bin/
```

`omarchy plugin add --enable` asks where to put the widget. The second line installs the `power-thresholds` command, which `omarchy plugin add` does not do. The command needs `jq`, which Omarchy installs.

## Set thresholds

```bash
power-thresholds set ac balanced --below 50
power-thresholds set battery power-saver --below 50
power-thresholds set ac power-saver --below 20
power-thresholds set ac performance          # base: no threshold
power-thresholds remove 20
power-thresholds                             # show the table; * marks the current band
```

- A threshold of N (a whole number from 1 to 99) applies while the battery is below N%. The lowest matching threshold wins.
- A threshold without a profile for one source takes it from the next higher threshold that has one, then from the base.
- The battery level is rounded the way Omarchy rounds it.

Until you add a threshold, the plugin changes nothing. On its first start it copies your current Omarchy profiles into the base.

## How it works

The rules live in `~/.config/power-thresholds/rules.json`, and the band last applied in `~/.local/state/power-thresholds/band`.

When the battery crosses a threshold, the plugin's service writes the profiles for the new band into the files where Omarchy keeps the profile it remembers for each source (`~/.local/state/omarchy/powerprofiles/ac` and `battery`), then runs `omarchy-powerprofiles-set autodetect`. From there Omarchy works as usual:

- It applies the right profile when you plug in or unplug.
- It sets the profile at login.
- Picking a profile in the menu, the power panel, or with `omarchy powerprofiles set` still works. The plugin saves that pick into the rule that supplied the profile for the current band, so picking performance at 40% on battery changes the profile for below 50%, not the base.

Nothing polls: the service follows UPower's battery percentage signal and watches the rules and profile files. It starts a process only to apply a profile after the band changes.

Omarchy's own files are not modified. Removing the plugin leaves the profiles of the last band in Omarchy's profile files. Set them back with `omarchy powerprofiles set ac <profile>` and `omarchy powerprofiles set battery <profile>`.

## Logs

```bash
journalctl --user -b | grep '\[power-thresholds\]'
```

## Developing

Omarchy reloads a plugin's widget when its files change, but keeps its service running. After changing `Service.qml`, restart the shell with `omarchy-restart-shell`.

```bash
node --test tests/
omarchy plugin validate ~/.config/omarchy/plugins/sevos.power-thresholds
```

## License

MIT
