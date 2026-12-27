# G502 Battery

A Rainmeter skin that shows the battery level of a Logitech G502 LIGHTSPEED wireless mouse. It reads the mouse directly through its USB receiver, so G HUB is not needed, but the two can run side by side.

A small, plain battery on the desktop. Hover over it and light spreads from its center in its status color, with the percentage inside. The color is green from 80% up, then shifts through amber to red as it drains.

| At rest | Meaning |
|---|---|
| Plain battery | On battery |
| Lightning bolt | Charging. The level is approximate because charging raises the voltage |
| Moon, dimmed | Mouse is not answering: asleep, switched off or out of range. Shows the last known level |
| Red | Battery is low (20% or less by default) |
| Empty (`?` on hover) | No receiver found, or no reading yet |

## Install

1. Install [Rainmeter](https://www.rainmeter.net/) 4.5 or later.
2. Download the `.rmskin` file from [Releases](https://github.com/rm968211/g502-battery/releases).
3. Double-click it and press **Install**.

The battery reader is not code-signed, so Windows may show a warning.

## Settings

Right-click the skin and choose **Settings...** to change the font, colors, sizes, opacity, glow (strength, width, height, spread), low-battery level and how often it checks. The percentage and the glow can each be shown on hover or always. Click any value to type a new one. **Reset to default** restores everything except the skin's position.

If Rainmeter groups custom menu items, look under **Custom skin actions**.

Left-click the battery to open G HUB, if you have it. To open something else, change `ClickOpens` in `G502Battery.ini`.

## Uninstall

Unload the skin in Rainmeter, then delete `Documents\Rainmeter\Skins\G502Battery`.

## How it works

`G502Battery.exe` runs once per check, asks the receiver for the battery voltage (HID++ 2.0 feature `0x1001`), prints one line and exits. The percentage is an estimate from the voltage curve used by the Linux `hid-logitech-hidpp` driver, so it can differ a little from G HUB.

Useful options: `--raw` shows the raw reply, and `--simulate charging:85` prints a made-up reading.

## Build

Run `powershell -ExecutionPolicy Bypass -File build.ps1`. It uses the C# compiler included with .NET Framework 4 and writes the installer to `dist`.

Not affiliated with Logitech.
