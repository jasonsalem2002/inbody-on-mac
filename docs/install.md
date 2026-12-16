# Installation from a clean Mac

## What is verified

The setup on the target Mac works. It was not produced by one clean run of these scripts, though:

- The working prefix was created on Wine 11, then used with a Wine 9.0 based engine, and finally upgraded to
  Wine 10.0. Building it directly on Wine 10.0, as `install.sh` does, is **unverified**.
- A fresh prefix with .NET 4.8 was also built on the Wine 9.0 based engine. The .NET installation succeeded.
- The target Mac received a ready-made prefix and engine. That install was tested several times and reached the
  activation window within 12 to 19 seconds. The archives are not in this repo, because they contain Microsoft
  and Wine files.
- The individual steps (unpacking, Jet/MDAC files, GDI+, ADO/ADOX, jetfix, fonts, launcher, COM ports, backup)
  were all done on working prefixes. The scripts here are cleaned-up versions. They were syntax-checked, and the
  archive extraction, the jetfix build and backup/restore were tried separately. `install-jet.sh`,
  `create-prefix.sh`, `fetch-engine.sh`, `fetch-native.sh` and `install.sh` have never been run as they are.
- LookinBody's first start with ADO/ADOX already in place is **unverified**. On the target Mac the first start happened
  without them, login failed, and the databases were repaired by hand. Check that you can log in and save a test client
  before you enter real data. If you cannot, see [troubleshooting](troubleshooting.md#login-impossible-after-the-first-start).
- The library archive used by default (Template 1.0.31) is **not** the tested one (1.0.10), which upstream removed.

If a step fails, run the scripts one at a time in the order below. Please expect to look at a log or two.

## 1. Requirements

- An Apple Silicon Mac with about 10 GB of free space for the build. The finished setup needs about 3 GB.
- macOS 14 or later, or macOS 10.15 to 13 **plus** a copy of `Template-1.0.10.tar.xz`
  ([why](how-it-works.md#engine)).
- Rosetta 2 and Apple's Command Line Tools:
  ```sh
  softwareupdate --install-rosetta
  xcode-select --install
  ```
- [Homebrew](https://brew.sh) and these packages:
  ```sh
  brew install sevenzip cabextract unshield winetricks mingw-w64
  ```
- InBody's installer for LookinBody 120, from the
  [Download Center](https://inbody.com/kr/en/support/download-center/software). Tested: version 5.4.0.4.
- Your USB dongle.

`scripts/install.sh --check` checks the tools and disk space and changes nothing apart from creating the work folder.

## 2. Build

```sh
scripts/install.sh /path/to/setup.exe
```

Everything goes into `~/lookinbody-wine` (set `INBODY_HOME` to change it; avoid spaces). On macOS 13 or older:

```sh
TEMPLATE_ARCHIVE=/path/to/Template-1.0.10.tar.xz scripts/install.sh /path/to/setup.exe
```

`install.sh` runs these steps. You can also run them yourself, with `B=~/lookinbody-wine/bottle`:

| # | Command | What it does |
|---|---|---|
| 1 | `fetch-engine.sh` | downloads Wine 10.0 and its libraries, checks them, puts them in the bottle |
| 2 | `create-prefix.sh [--skip-ngen]` | creates the Windows folder structure, installs .NET 4.8 with winetricks (10 to 20 minutes) |
| 3 | `unpack-installer.sh setup.exe` | unpacks InBody's installer into `C:\InBody\LookinBody120` |
| 4 | `install-jet.sh`, `install-jetfix.sh` | Jet 4.0 database engine, OLE DB, and the crash fix |
| 5 | `fetch-native.sh`, `apply-native.sh $B` | Microsoft GDI+ and ADO/ADOX |
| 6 | `apply-look.sh $B` | text smoothing and font substitutes |
| 7 | `apply-printing.sh $B` | the "InBody PDF" printer |
| 8 | (copied by `install.sh`) | `scripts/tools/*.sh` to `$B/Contents/inbody-tools` |
| 9 | `make-launcher.sh $B ~/Applications` | `LookinBody.app` |

Step 5 must come before LookinBody's first start. The first start creates the databases and links them through ADOX.

## 3. First start

1. Plug the dongle straight into the Mac or a good adapter. `ls /dev/cu.usbserial-*` should list one device.
2. Open `~/Applications/LookinBody.app`. The first start takes about a minute.
3. Follow InBody's activation steps. The dongle is the licence, so leave it plugged in.
4. Log in. InBody's installation guide gives `inbody` / `0000` for the first login. Set your own login right away.
5. Choose the InBody 120 and pair it inside LookinBody. macOS Bluetooth is not involved; the dongle has its own radio.
6. Take a test measurement and compare it with the scale.
7. Close LookinBody and run `apply-printing.sh $B` once more. The app's settings file exists now, so the script can
   preset "InBody PDF" as its printer, unless you already chose one.

## 4. Optional steps (LookinBody closed)

| Command | Purpose |
|---|---|
| `install-daily-backup.sh` | backup every day at 13:00 and at login |
| `apply-ngen.sh $B` | precompiles the app's .NET code. Perhaps 13-18 s down to 6-9 s at start; measured roughly, on a busy Mac |
| `apply-datadir.sh $B ~/LookinBody-Data` | keeps the data in a normal Mac folder that Time Machine covers. Tested with the older engine only. Never use a folder that iCloud syncs |
| `apply-noupdate.sh $B` | stops LookinBody from offering updates, through its own settings. Undo with `undo-noupdate.sh`. Never seen in action, because no update was on offer |
| `THEME_OFF=1 apply-look.sh $B` | plain grey Windows look |

An update offered by LookinBody has not been tested under Wine. Make a backup first, or leave updates off and
repeat the build with a newer installer in a new `INBODY_HOME`.

## 5. Backups

The launcher makes two zip files each time LookinBody closes: one in `~/lookinbody-wine/backups/on-close` and one in
`~/Documents/LookinBody-Backups`. The newest 40 of each are kept. The daily backup keeps 30 in `backups/daily`.

macOS can block the copy in Documents. If it does, allow access under System Settings > Privacy & Security > Files and
Folders. The backups hold health data in unencrypted zip files, readable by your user only. Think about FileVault,
and about iCloud if it syncs Documents.

All of these copies are on the same Mac. Copy one to another disk now and then.

```sh
T=~/lookinbody-wine/bottle/Contents/inbody-tools
$T/restore.sh                  # list the newest backups
$T/restore.sh /path/to/x.zip   # restore; the current data is kept next to it
```

`Settings.dat` in the data folder is encrypted for one machine. Restoring to another Mac is untested and will probably
need a new activation.

## 6. Moving the bottle

Moving it on the same Mac: run `make-launcher.sh` again, and `install-daily-backup.sh` if you use it.

To another Mac, a new build is simplest. Wine uses the macOS user name as the Windows user name. A copied prefix
therefore needs its `drive_c/users/<name>` folder renamed, the name and home folder replaced in `user.reg`, `system.reg`
and `userdef.reg`, and the links inside `drive_c/users` pointed at the new home folder. That method worked here.

## 7. Removal

Copy your backups somewhere else first: they are in the work folder.

```sh
scripts/install-daily-backup.sh --remove
rm -rf ~/lookinbody-wine ~/Applications/LookinBody.app
```

winetricks keeps its downloads in `~/.cache/winetricks`. Logs are in `~/Library/Logs`.
