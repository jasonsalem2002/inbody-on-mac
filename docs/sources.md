# Downloads and checksums

The scripts download these files and check them. None of them is in this repo, because most may not be
redistributed. The SHA-256 values are from the files used for the working setup, unless noted.

| File | Source | SHA-256 |
|---|---|---|
| `WS11Wine10.0_3.tar.xz` | [Sikarugir Engines v1.0](https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS11Wine10.0_3.tar.xz) | `088815f9e551cd236d4c5fc5178be5f65ae8927ec005f47c378ab617a84d9f0c` |
| `Template-1.0.10.tar.xz` (tested) | removed from [Sikarugir Template v1.0](https://github.com/Sikarugir-App/Template/releases/tag/v1.0) | `7eaa983dbe3d670705e594f7910ab5f260ec4c90512b61a80763778395ad6466` |
| `Template-1.0.31.tar.xz` (default, untested) | [Sikarugir Template v1.0](https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.31.tar.xz) | `39f8d3ee1bfbb6f106cddef7a6106159b49d4ac5427e7f138f1284e7091a81f5` |
| `Jet40SP8_9xNT.exe` | Microsoft, through the [Internet Archive](https://web.archive.org/web/20210225171713/http://download.microsoft.com/download/4/3/9/4393c9ac-e69e-458d-9f6d-2fe191c51469/Jet40SP8_9xNT.exe) | `b060246cd499085a31f15873689d5fa7df817e407c8261a5c71fa6b9f7042560` |
| `MDAC_TYP.EXE` (MDAC 2.7) | [Internet Archive copy of a university mirror](https://web.archive.org/web/20060718123742/http://ftp.gunadarma.ac.id/pub/driver/itegno/USB%20Software/MDAC/MDAC_TYP.EXE), the one winetricks uses | `36d2a3099e6286ae3fab181a502a95fbd825fa5ddb30bf09b345abc7f1f620b4` |
| `WindowsXP-KB975337-x86-ENU.exe` | Microsoft, through the [Internet Archive](https://web.archive.org/web/20140615000000/http://download.microsoft.com/download/a/b/c/abc45517-97a0-4cee-a362-1957be2f24e1/WindowsXP-KB975337-x86-ENU.exe) | `699e76e9f100db3d50da8762c484a369df4698d4b84f7821d4df0e37ce68bcbe` |
| `dotNetFx40_Full_x86_x64.exe` | Microsoft, downloaded by winetricks | `65e064258f2e418816b304f646ff9e87af101e4c9552ab064bb74d281c38659f` |
| `ndp48-x86-x64-allos-enu.exe` | Microsoft, downloaded by winetricks | `95889d6de3f2070c07790ad6cf2000d33d9a1bdfc6a381725ab82ab1c314fd53` |
| LookinBody 120 V5.4.0.4 setup `.exe` | [InBody Download Center](https://inbody.com/kr/en/support/download-center/software), your own copy | `4095e80e911cc721c5641d29892813ba64fdb9971d189aaee4b739e75b14c131` |
| ISx, commit `3c4177d` | <https://github.com/lifenjoiner/ISx> | in `unpack-installer.sh` |
| miniz 2.2.0 | <https://github.com/richgel999/miniz> | in `unpack-installer.sh` |

All addresses except Template 1.0.10 answered on 16 December 2026. The Internet Archive is sometimes offline, so keep your
`~/lookinbody-wine/downloads` folder.

DLLs taken from these packages:

| DLL | From | SHA-256 |
|---|---|---|
| `gdiplus.dll` | KB975337 | `4137c542351577584e2eb5a3f1b089751d549b88d59670c6e5f5141cc2d2b4f5` |
| `msjetoledb40.dll` (packed as `msjetol1.dll`) | Jet 4.0 SP8 | `29a6af48e86c46b1936443e8bba383b4dac366d3139fa136c4a7a7f75fa59b3d` |
| `msado15.dll` | MDAC 2.7, `mdacxpak.cab` | `54b5bd4d0d83eb4b0864aa71d82e2388f036c84fd6f2bcaae4fe3d33660d8db1` |
| `msadox.dll` | MDAC 2.7, `mdacxpak.cab` | `ff7000fa61b13b2387db0e3af85fad0e2fe658984975e5941d179fcf5fdbde0f` |
| `msadrh15.dll` | MDAC 2.7, `mdacxpak.cab` | `1a161806d78343d9864ee4f85f71d83e014eced2f67243e574198dd9834bd30c` |
