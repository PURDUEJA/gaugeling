# Hardware Monitor

Mac app showing live CPU, GPU, memory, storage, network and battery readings, with temperatures.

`./build.sh` builds it and installs it in `~/Applications`. It needs Apple's Command Line Tools and macOS 14 or later.

- The Theme button (or menu) switches between Midnight, Soft Light, Forest, Koi Pond and Starlight. Koi Pond and Starlight have extras you can turn off one by one: riders on the dials and bars, an animated background and a matching menu bar icon. They hold still if Reduce Motion is on in System Settings.
- The menu bar icon opens a small panel with every reading. The app stays there when you close the main window; choose Quit in the panel to stop it, or turn the icon off in the Widgets menu.
- The Widgets button (or menu) adds small live widgets to the desktop. Drag to move one, right-click to remove it.
- CPU and GPU temperatures show the hottest sensor on each. The colour changes at 80 °C and again at 95 °C.
- The chip reports GPU temperature only now and then, so that number can be up to a minute old.
- Apple has no public temperature API, so a macOS update could break those readings.
- Runs on Apple silicon Macs, M1 to M6. It has only been run on an M1 Mac; support for the others uses the sensor names from the open-source [Stats](https://github.com/exelban/stats) app (MIT licence). Newer chips fall back to general chip sensors.
- `./test.sh` checks the sensor and core handling for each chip.
- To print one reading in the terminal: `~/Applications/"Hardware Monitor.app"/Contents/MacOS/HardwareMonitor --print`
