# History and dead ends

Short notes, so that nobody has to try these again. All in December 2026.

1. **Running the installer in Wine 11.** The InstallShield engine crashed ("nested exception on signal stack"). Unpacking it
   with ISx and `unshield` worked.
2. **wine-mono.** The program crashed in Mono's native code. Microsoft .NET 4.8 was needed.
3. **Gcenx Wine 11.0 and staging 11.23** on the newest macOS: the same crash with 32-bit exceptions, also after .NET was in.
4. **CrossOver (trial).** It got as far as the missing Jet engine, so it would probably have worked. Dropped because the goal was
   free software.
5. **winetricks `jet40` and `mdac27`.** They refuse 64-bit prefixes. The files were extracted and registered by hand, which
   became `install-jet.sh`.
6. **Sikarugir WineCX 24.0.7 (Wine 9.0 based).** The first engine to show LookinBody's window. Opening a serial port crashed it,
   so the dongle could not work. It also failed more often with "Error creating window handle".
7. **Porting the serial fix to that engine.** Three of seven patch parts did not apply, and both `ntdll.so` and `wineserver` had
   to be rebuilt. Abandoned when Wine 10.0 turned out to contain the fix.
8. **Other engines** (WineCX 23.7.1, Sikarugir 10.0 and 11.0, winecx 26.1): downloaded, tests not finished.
9. **Plain Wine 10.0** (`WS11Wine10.0_3`): the serial test passed and the program started. This is the final engine. The existing
   prefix was upgraded with `wineboot -u`; stopping the hidden rundll32 message twice was necessary.
10. **Newer helper libraries on macOS 12.** Template 1.0.29 needs macOS 14, so 1.0.10 was used.
11. **First activation on the target Mac** worked with the real dongle. Then the program closed: the GDI+ assertion.
12. **Login.** It failed because the first start had run without ADOX. The database links were repaired by hand, and ADO/ADOX
    became a fixed step before the first start. A completely new first start with them in place has not been observed.
13. **Crashes when opening clients.** These did not help: a larger Jet buffer (`MaxBufferSize`), a different Windows version for the
    program, and Wine's own versions of some DLLs. The cause was memory above 2 GB, and the fix is
    [jetfix](how-it-works.md#jetfix).
14. **Slow start.** Reading the whole device tree took the COM port script almost a minute on the target Mac. Filtering it first
    brought that to under a second.
15. **Printing** disappeared without an error because the converter script was missing on the target Mac. It was added and made a
    PDF in a direct test. A stress test of printing from the app was prepared but not run.
16. **Retina mode**: window at half size. Rejected.
17. **Testing without a dongle.** A pseudo-terminal is enough for a simple echo test (`pty_echo.py`), but does not behave like
    real serial hardware, so it cannot replace the dongle.
