# Hardware Monitor for Mac

A simple, good-looking app that shows how hard your Mac is working and how hot it is.

![The main window in the Midnight theme, with CPU and GPU dials for load and temperature](docs/theme-midnight.png)

- **CPU and GPU:** load, temperature and a two-minute graph
- **Memory, storage, battery and network** at a glance
- **Menu bar panel** with every reading in a small space
- **Desktop widgets** for the readings you care about
- **Five themes**, two of them with animated extras
- **Private:** no internet connections, no tracking, no admin password

*The screenshots use made-up readings.*

## Install

You need a Mac with Apple silicon (M1 or later) and macOS 14 or later. Intel Macs aren't supported.

1. Download **Hardware-Monitor.zip** from the [latest release](https://github.com/PURDUEJA/mac-hardware-monitor/releases/latest).
2. Open the zip and drag **Hardware Monitor** into your **Applications** folder.
3. Open the app. macOS will block it the first time, because it isn't registered with Apple.
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

You only need steps 3 and 4 once. If you'd rather not bypass that warning, [build it yourself](#build-it-yourself) instead.

To keep it in your Dock, right-click its Dock icon while it's open and choose **Options → Keep in Dock**. To start it when you log in, add it in **System Settings → General → Login Items**.

## Menu bar panel

<img src="docs/menu-bar-panel.png" width="290" alt="The menu bar panel listing CPU, GPU, memory, storage, battery and network">

Click the gauge icon at the top of your screen. The app keeps running there when you close its window; choose **Quit** in the panel to stop it. To hide the icon, untick **Show in Menu Bar** in the **Widgets** menu.

## Desktop widgets

<img src="docs/widgets.png" width="722" alt="Four widgets: CPU, GPU, memory and network">

Pick them from the **Widgets** button. Drag a widget to move it and right-click it to remove it. They sit behind your windows unless you choose **Keep Widgets on Top**, and they stay while the app is running.

## Themes

Choose one from the **Theme** button.

| Koi Pond | Starlight |
|---|---|
| ![Koi Pond theme, with fish on the dials and swimming in the background](docs/theme-koi-pond.png) | ![Starlight theme, with glowing stars on the dials and a night sky](docs/theme-starlight.png) |
| **Soft Light** | **Forest** |
| ![Soft Light theme](docs/theme-soft-light.png) | ![Forest theme](docs/theme-forest.png) |

Koi Pond and Starlight have extras you can turn off one by one in the same menu: riders on the dials, riders on the bars, the animated background and a matching menu bar icon. They hold still if **Reduce Motion** is on in System Settings.

## About the readings

- CPU and GPU temperatures show the **hottest** sensor, so they can be higher than in apps that show an average. The colour changes at 80 °C and again at 95 °C.
- Some chips report GPU temperature only now and then, so it can be up to a minute old, or show a dash just after launch.
- Apple doesn't document its temperature sensors, so a macOS update could remove some of those readings. The app shows a dash or leaves them out, and the rest keeps working.
- On chips newer than M6, the app looks for similar sensors by itself, so temperatures may be less exact until the chip is added.
- The display pauses while you can't see it, to save power. Graphs still have the full two minutes when you come back.
- **Tested on an M1 Mac.** Support for M2 to M6 is based on known sensor names but hasn't been tried on those Macs. If a temperature is missing or looks wrong on yours, please [open an issue](https://github.com/PURDUEJA/mac-hardware-monitor/issues) and say which chip and macOS version you have.
- Fan speed isn't shown.

## Build it yourself

You need Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/PURDUEJA/mac-hardware-monitor.git
cd mac-hardware-monitor
./build.sh
```

That installs the app in the **Applications** folder inside your home folder. An app you build yourself isn't blocked by macOS.

| Command | What it does |
|---|---|
| `./build.sh --no-install` | Builds the app in `build/` only |
| `./test.sh` | Checks the sensor and core handling for every chip |
| `./screenshots.sh` | Remakes the pictures in `docs/` |

To print one reading in the terminal, run `HardwareMonitor --print` from `Contents/MacOS` inside the app.

## Uninstall

Quit the app and move it to the Trash. To remove its settings too:

```bash
defaults delete io.github.purdueja.mac-hardware-monitor
```

## Security

See [SECURITY.md](SECURITY.md) for what the app can access and how to report a problem.

## Licence

[MIT](LICENSE). The sensor names come from [Stats](https://github.com/exelban/stats), also MIT; see [third-party licences](THIRD-PARTY-LICENSES.md).
