# LookinBody 120 on an Apple Silicon Mac

InBody's LookinBody 120 is a Windows-only program that stores and prints the results of an InBody 120 scale.
This repo explains how to run it on an Apple Silicon Mac with free Wine: no Windows, no virtual machine and no
paid software. It contains our scripts, the source of one small compatibility DLL, and the steps to repeat it.

**Unofficial.** This project is not affiliated with, endorsed by or supported by InBody. You need your own
licensed copy of LookinBody 120 and your own USB licence dongle. Nothing here bypasses activation, licensing or
the dongle, and the repo contains no InBody, Microsoft or Wine files. Product names belong to their owners.

This is software for health data. Keep backups, check the first results against the scale's own display or
printout, and have a Windows PC in reach if you depend on it.

## What works

Tested with a real dongle and a real InBody 120 on an Apple Silicon (M1) Mac running macOS 12:

| | |
|---|---|
| Activation with the dongle | works |
| Pairing the scale, taking measurements | works |
| Client list, results sheet, print preview | works |
| Login, after the database links were repaired by hand | works |
| Automatic backups, restore | work (restore was tested on a copy) |

Tested only in part, or not at all:

| | |
|---|---|
| Building everything from zero with `install.sh` | **not tested end to end**, see [What is verified](docs/install.md#what-is-verified) |
| First start on a new install with Microsoft ADOX already in place | should set up the databases correctly; **unverified**, because on the test Mac ADOX was added later |
| Printing to PDF from inside the app | the converter was tested on macOS 12; a real print job from the app after the last fix was not |
| PDF conversion on current macOS | unverified: Apple removed `pstopdf`, and the fallbacks were not tested with this engine |
| LookinBody's own PDF/JPG/CSV export | not tested |
| Dongles with a chip other than FTDI | not tested |
| Data sharing between PCs, SQL Server mode, cloud features | not tested |

Does not work: InBody's installer (it crashes, so the scripts unpack it), and sharp Retina text (the app does not
support high-DPI screens and shrinks to half size).

## Tested versions

| | |
|---|---|
| LookinBody 120 | 5.4.0.4 ("InBody120 Only" installer) |
| Macs | an M1 Mac on macOS 12 with dongle and scale; a second Apple Silicon Mac on current macOS without a dongle, up to the activation window |
| Wine | Sikarugir engine `WS11Wine10.0_3` (Wine 10.0), under Rosetta 2 |
| Windows parts | .NET Framework 4.8, Jet 4.0 SP8, MDAC 2.7, GDI+ from KB975337 |
| Dongle | USB serial bridge with an FTDI chip (USB ID 0403:6001), driver built into macOS |

## Quick start

1. Download "LookinBody 120" for the InBody 120 from
   [InBody's Download Center](https://inbody.com/kr/en/support/download-center/software) and unzip it.
2. Install the tools:
   ```sh
   softwareupdate --install-rosetta
   xcode-select --install
   brew install sevenzip cabextract unshield winetricks mingw-w64
   ```
3. Build:
   ```sh
   scripts/install.sh /path/to/LookinBody120_setup.exe
   ```
4. Plug in the dongle, open `~/Applications/LookinBody.app`, and activate the program as InBody describes.
5. Pair the scale **inside LookinBody**, not in macOS Bluetooth settings.
6. Turn on the daily backup: `scripts/install-daily-backup.sh`

Read [docs/install.md](docs/install.md) before you start. On macOS 13 or older you need an extra file that is no
longer online.

## Documentation

- [docs/install.md](docs/install.md): every step from a clean Mac, updates, backups, removal
- [docs/how-it-works.md](docs/how-it-works.md): what breaks under Wine and how each part is solved
- [docs/troubleshooting.md](docs/troubleshooting.md): symptoms and fixes
- [docs/history.md](docs/history.md): how the working setup came about, and the dead ends
- [docs/sources.md](docs/sources.md): download addresses and checksums

## Layout

```
scripts/            build and setup scripts (install.sh runs them in order)
scripts/tools/      installed into the bottle: COM port mapping, dongle watcher, backup, restore, diagnosis
scripts/print/      PDF converter behind the "InBody PDF" printer
src/jetfix/         proxy DLL that stops Jet 4.0 from crashing under 64-bit Wine
src/diagnostics/    small test programs for COM ports, Jet and printing
```
