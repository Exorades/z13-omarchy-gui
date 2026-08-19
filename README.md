# z13-omarchy-gui

An Omarchy 4 (Quattro) top-bar plugin for controlling ASUS ROG Flow Z13 (2025) hardware through [`z13ctl`](https://github.com/dahui/z13ctl).

The plugin is designed for the Z13's touch display and will expose the full daily-control surface provided by z13ctl:

- Firmware and named custom performance profiles
- AC/battery profile autoswitching
- TDP limits, fan curves, and CPU Curve Optimizer undervolting
- Battery charge limit, panel overdrive, and boot sound
- Keyboard and rear-lightbar RGB controls
- APU temperature, fan RPM, power source, and daemon/device health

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

## Development

Omarchy discovers user plugins below `~/.config/omarchy/plugins/`. During development this repository is linked there under its manifest id, then validated with:

```sh
omarchy plugin validate .
omarchy-shell shell rescanPlugins
```

The implementation uses native Quickshell/Omarchy components, structured state from z13ctl's local daemon socket, and argv-based z13ctl commands for mutations.
