# Hardware Monitor

Mac app showing live CPU, GPU, memory, storage, network and battery readings, with temperatures.

`./build.sh` builds it and installs it in `~/Applications`. It needs Apple's Command Line Tools and macOS 14 or later.

- CPU and GPU temperatures show the hottest sensor on each. Teal is normal, amber starts at 80 °C, red at 95 °C.
- Apple has no public temperature API, so a macOS update could break those readings.
- Tested on an M1 Mac. Other chips name their sensors differently and may show fewer temperatures.
- To print one reading in the terminal: `~/Applications/"Hardware Monitor.app"/Contents/MacOS/HardwareMonitor --print`
