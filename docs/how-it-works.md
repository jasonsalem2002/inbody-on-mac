# How it works

LookinBody 120 is a 32-bit .NET Framework 4.8 program (`LB120.exe`, Windows Forms). It keeps its data in Jet 4.0
(`.mdb`) databases and reaches the scale through a USB dongle that shows up as a serial port. Each of these parts needed
something different.

```
LookinBody.app (launcher)
  -> maps the dongle to a COM port, starts the dongle watcher
  -> Wine 10.0 (Intel code, run by Rosetta 2)
       -> LB120.exe
            .NET Framework 4.8     Microsoft's, installed with winetricks
            databases              Jet 4.0 SP8 + MDAC 2.7 (OLE DB, ADO, ADOX) + jetfix
            drawing                Microsoft GDI+ for this program only
            dongle                 COM3 -> /dev/cu.usbserial-...
            printing               "InBody PDF" -> PDF file -> Preview
  -> backup when the program closes
```

Everything is in one folder, the *bottle*. `<bottle>/Contents` is the Wine prefix, and the engine is inside it in
`Contents/Frameworks/wswine.bundle`. No system-wide Wine is used and no `DYLD_*` variables are needed.

## Engine

Two things decide which Wine works:

- **32-bit programs.** On the newest macOS tested, the Gcenx builds of Wine 11.0 and 11.23 crashed with
  "nested exception on signal stack" as soon as 32-bit code raised an exception.
- **Serial ports.** Before Wine 9.11, `WaitCommEvent` crashed the 32-bit .NET `SerialPort` class
  ([bug 55947](https://bugs.winehq.org/show_bug.cgi?id=55947), fixed by commit
  [35de7245](https://gitlab.winehq.org/wine/wine/-/commit/35de72453c4e60876c8ff79280982efd50aeb681)).
  Without this the dongle cannot be used.

Wine 10.0 in the Sikarugir engine `WS11Wine10.0_3` passes both, and its files run on macOS 10.15 and later.

The engine needs helper libraries (freetype, gnutls, libinotify and others) that it does not contain. They come from a
Sikarugir *Template* archive and must be in `wswine.bundle/lib`, where the engine looks for them. Template 1.0.10 was
used because it also runs on old macOS versions. Upstream has since removed it. The remaining 1.0.31 contains the same
libraries except one that only old macOS versions need, but it requires macOS 14. This repo uses 1.0.31 by default;
that combination is unverified.

## Unpacking instead of installing

InBody's setup program is an InstallShield installer that crashes under Wine. ISx splits the `.exe`, `unshield` extracts
the cabinets, and the component folders are copied on top of each other into `C:\InBody\LookinBody120`. The program
reads no registry keys written by the installer. Its data folder `C:\LookinBody120` is created at the first start.

Two details matter. The files must be writable, because the app rewrites its own XML files. A file called
`forceguest.bat` must also exist: the app starts it while loading and stops with "File not found" without it. It only
concerns Windows folder sharing, so the scripts create an empty one.

## .NET

wine-mono is not enough. Microsoft's .NET Framework 4.8 is installed with `winetricks -q --force dotnet48`. Its native
image compiler (`ngen`, `mscorsvw`) takes a long time under Wine and can be stopped without breaking the installation.

When Wine upgrades an existing prefix (`wineboot -u`), a hidden 32-bit `rundll32 ... Wow64Install` message box can block
it for ever. Stopping that one process lets the upgrade finish. `create-prefix.sh` does this if it happens.

## Databases

Wine has no Jet engine, and its `oledb32.dll` has no provider enumerator. LookinBody asks for the list of providers, gets
an error, and ends up with "An OLE DB Provider was not specified". `install-jet.sh` installs:

- Jet 4.0 SP8, where `msjetol1.dll` from the package is really `msjetoledb40.dll`
- `oledb32`, `msdaenum`, `msdasc` and related files from MDAC 2.7, with the override `oledb32=native,builtin`

All of them are 32-bit and must be registered with the `regsvr32.exe` in `syswow64`.

At the first start, LookinBody links its front-end database to the main database through ADOX, part of Microsoft ADO. With
Wine's own ADO this fails without a clear message: the app's log says `MDB Relink : False`, tables are missing, and nobody
can log in. `apply-native.sh` installs `msado15`, `msadox` and `msadrh15` from the same MDAC package. With these, the same
linking operation worked in our own test program.

### jetfix

With that in place, the program opened clients a few times and then died with an access violation in `msjet40.dll`.
Queries on a table with about 100 columns failed after some 35 runs.

A 32-bit program that is not marked "large address aware" never gets memory above 2 GB on Windows. 64-bit Wine does hand it
out. Jet 4.0 grows its buffers inside an exception handler, and that handler does not work above 2 GB. So Jet runs well
until the lower half of memory fills up. The Wine 9.0 based engine crashed in the same way.

`src/jetfix` is a tiny DLL that takes the place of `msjetoledb40.dll`. When loaded, it reserves all free address space
above 2 GB, so later allocations land below, as on Windows. It forwards every call to Microsoft's DLL, which stays next to
it as `msjetoledb40_orig.dll`. Reserving address space uses no memory.

Afterwards each failing query ran 60 to 200 times without a crash. A longer test with about 300 made-up clients and 1,500
made-up measurements also passed, with roughly 3,000 client openings.

## Drawing and fonts

Wine's GDI+ stops the program right after activation with `Assertion failed: graphics->hdc_refs == 0`. Microsoft's
`gdiplus.dll` from Windows XP update KB975337 solves this. It sits next to `LB120.exe`, and the override applies to that
program only.

The app asks for fonts that macOS does not have. `apply-look.sh` maps Korean fonts to Apple SD Gothic Neo, Meiryo to
Hiragino Sans, YaHei to PingFang SC, Calibri and Noto Sans to Arial, and Segoe UI to Tahoma. It also turns on grayscale text
smoothing.

Wine's Retina mode was tried and rejected: the app does not know about high-DPI screens, so its window shrinks to half size.

## Dongle

The dongle is a USB serial bridge with a Bluetooth radio on board. LookinBody uses it at 115200 baud, 8N1, both for its
licence check and for the measurements. The scale is paired with the dongle, so macOS Bluetooth plays no part, and the
Sentinel/HASP driver in InBody's package is not needed.

macOS has a driver for the tested FTDI chip. `map-serial.sh` then makes the port visible to Windows programs:

- Wine takes COM ports from `HKLM\Software\Wine\Ports`. A link in `dosdevices` alone is not enough.
- .NET lists ports from `HKLM\HARDWARE\DEVICEMAP\SERIALCOMM`. Wine fills that key when its session starts, so the script
  restarts the session of this bottle and checks the result.
- Only USB serial devices are mapped. The app tries every port in turn, and macOS's Bluetooth ports would slow it down.
- Numbers start at COM3, and a device keeps its number.

The launcher does this before every start, because the device name can change with the USB port.

If the dongle loses contact while the app runs, the app keeps a dead connection until it is restarted.
`dongle-watch.sh` shows a Mac alert when that happens.

## Printing

Wine would normally send pages to the first printer it finds on the Mac. `apply-printing.sh` adds a printer called
"InBody PDF" that exists only inside the bottle. Its port is a pipe to `pdfprint.sh`, which turns the PostScript into a PDF in
`~/Documents/InBody PDFs` and opens it in Preview. From there you can print to any Mac printer.

The script tries Apple's `pstopdf` (macOS 12 has it, current macOS does not), then `cupsfilter`, then `cxps2pdf`, which only
CrossOver-based engines contain. Only `pstopdf` has been tested on the target Mac. If all three fail, the job is kept as a
`.ps` file in the same folder.

Wine picks a new default printer at each start, so the default cannot be pinned. The script enters "InBody PDF" in
LookinBody's own settings if no printer is chosen there.

## Launcher

`LookinBody.app` is a shell script in an app bundle. It refuses to start twice, clears a stale Wine session, maps the COM
port, and starts the program. On a busy Mac the Windows desktop can come up too late ("Error creating window handle"), so
it starts Wine first and tries up to three times. After the program closes, it makes the backups. It also trims its own
logs, and deletes LookinBody's log files after 14 days.
