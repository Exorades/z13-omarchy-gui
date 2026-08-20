# z13-omarchy-gui

An Omarchy 4 (Quattro) top-bar plugin for controlling ASUS ROG Flow Z13 (2025) hardware through [`z13ctl`](https://github.com/dahui/z13ctl).

The plugin is designed for the Z13's touch display and exposes the full daily-control surface provided by z13ctl:

- Firmware and named custom performance profiles
- AC/battery profile autoswitching
- TDP limits, fan curves, and CPU Curve Optimizer undervolting
- Battery charge limit, panel overdrive, and boot sound
- Keyboard and rear-lightbar RGB controls
- APU temperature, fan RPM, power source, and daemon/device health

## Installation

```sh
omarchy plugin add https://github.com/Exorades/z13-omarchy-gui.git --enable
omarchy bar move io.github.exorades.z13ctl --before omarchy.power
```

The first command installs and enables the widget. The second places it beside Omarchy's stock power widget.

## Requirements

- ASUS ROG Flow Z13 GZ302 or compatible z13ctl-supported hardware
- Omarchy 4 / `omarchy-shell`
- `z13ctl` 1.3.1 or newer
- The z13ctl user daemon
- `ryzen_smu-dkms-git` for undervolting

Configure device access and start the daemon once:

```sh
sudo z13ctl setup --group input
systemctl --user enable --now z13ctl.socket
```

The plugin never runs privileged setup commands itself. Missing permissions, daemon state, devices, and optional kernel support are reported in its Health page.

## Usage

- **Power** — switch directly between 15 W Eco, 40 W Daily, and firmware Performance presets; select any named profile; set the charge limit; toggle panel overdrive and boot sound; and configure AC/battery autoswitching. Eco and Daily cap PL1, PL2, and PL3 at the displayed value.
- **Tuning** — create and manage custom profiles, set basic or independent PL1/PL2/PL3 limits, edit the eight-point fan curve, and configure Curve Optimizer.
- **Lighting** — control keyboard and rear-lightbar brightness, effect, speed, and colors together or independently.
- **Health** — inspect daemon connectivity, hardware permissions, device detection, and optional kernel capabilities.

Autoswitch changes apply immediately. Enabling it with both targets unset selects Performance for AC and creates/selects Eco · 15 W for battery.

Left-click the bar icon to open the panel. Middle-click refreshes state. When z13ctl owns the Armoury Crate button, pressing it also toggles the panel.

TDP above 75 W requires an explicit second confirmation. The editor mirrors z13ctl's high-TDP fan floor and never applies tuning values while a slider is being dragged.

## Development

Omarchy discovers user plugins below `~/.config/omarchy/plugins/`. During development this repository is linked there under its manifest id, then validated with:

```sh
omarchy plugin validate .
omarchy-shell shell rescanPlugins
```

Run the focused safety tests with:

```sh
node --test tests/model.test.js
```

The implementation uses native Quickshell/Omarchy components, structured state from z13ctl's local daemon socket, and argv-based z13ctl commands for mutations.
