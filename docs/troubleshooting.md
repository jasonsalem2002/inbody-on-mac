# Troubleshooting

Start with the log, `~/Library/Logs/LookinBody-wine.log`, and the diagnosis script:

```sh
B=~/lookinbody-wine/bottle
scripts/build-diagnostics.sh                  # once; adds the COM port test
$B/Contents/inbody-tools/diagnose.sh          # with LookinBody closed
```

Its report contains file paths with your user name and USB device names. Read it before you send it to anyone. For more detail
in the Wine log, start the program like this:

```sh
WINEDEBUG=err+all ~/Applications/LookinBody.app/Contents/MacOS/LookinBody
```

To stop a stuck session of this bottle, and only this one:

```sh
WINEPREFIX=$B/Contents $B/Contents/Frameworks/wswine.bundle/bin/wineserver -k
```

| Symptom | Cause | What to do |
|---|---|---|
| `libinotify.0.dylib` (or another library) not loaded | helper libraries missing from `wswine.bundle/lib` | delete `$B/Contents/Frameworks`, run `fetch-engine.sh` |
| Engine does not start at all | Rosetta 2 missing, or macOS older than the libraries | `softwareupdate --install-rosetta`; on macOS 13 or older use Template 1.0.10 |
| "nested exception on signal stack" | Wine 11 on a new macOS | use the Wine 10.0 engine |
| `wineboot` never finishes | hidden `rundll32 ... Wow64Install` message box | stop that rundll32 process; `create-prefix.sh` does it after a minute |
| .NET installation seems stuck | `ngen` / `mscorsvw` compiling | wait, or use `--skip-ngen` |
| "File not found" while loading | `forceguest.bat` missing, or program files read-only | see `unpack-installer.sh` |
| "An OLE DB Provider was not specified" | Microsoft OLE DB not registered | `install-jet.sh`, then `install-jetfix.sh` |
| Program closes right after activation, log shows `graphics->hdc_refs == 0` | Wine's GDI+ in use | `apply-native.sh $B` |
| Login impossible, "Not a valid password", `ACCOUNT_TBL` missing, or `MDB Relink : False` in the app's log | first start happened without Microsoft ADOX | see below |
| Crash when opening clients or after some minutes, access violation in `msjet40` | jetfix not installed | `install-jetfix.sh` |
| "Error creating window handle" | Mac very busy while starting | the launcher retries three times; then run `wineserver -k` and start again |
| No dongle found | see below | |
| Scale stops responding after the dongle moved (error 433 in the log) | app holds a dead connection | close and reopen LookinBody |
| Printing does nothing | `inbody-print` missing in the bottle, or the conversion failed | `apply-printing.sh $B`; read `$B/Contents/inbody-print/pdfprint.log` |
| Pages come out of a real printer | LookinBody has that printer selected | choose "InBody PDF" in LookinBody's printer setup |
| Window half its normal size | Wine's Retina mode is on | switch it off; the app cannot use it |

## Login impossible after the first start

The databases were created while ADOX was missing. Installing ADOX later does not repair them. In one case the main database
itself also lacked tables.

If there is **no real data yet**: close LookinBody, run `apply-native.sh`, rename `$B/Contents/drive_c/LookinBody120` and start
again, so that the app builds new databases. This exact route is unverified, and you may have to activate again with the dongle.

If there **is** data: copy the whole `LookinBody120` data folder somewhere safe first and ask InBody's support. We repaired such a
database by hand, but the tool is not published because it works with the app's protected settings.

## Dongle not found

1. `ls /dev/cu.*` must show a USB device such as `/dev/cu.usbserial-XXXX`. If it does not, macOS has no driver or the plug is
   loose. Try another port and no hub. CP210x chips need the driver from Silicon Labs.
2. With LookinBody closed, run `$B/Contents/inbody-tools/map-serial.sh $B`. It should end with `RESULT: OK`.
3. Start LookinBody again. The licence check needs some seconds.

Do not pair the scale in macOS's Bluetooth settings.

## Backup in Documents fails

macOS privacy settings. The other copy, in `backups/on-close`, is not affected. Allow access under System Settings > Privacy &
Security > Files and Folders.
