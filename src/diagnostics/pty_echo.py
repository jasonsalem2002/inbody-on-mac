#!/usr/bin/python3
"""pty_echo.py - TEST HELPER (no dongle needed): create a pseudo-terminal pair that behaves like a serial device.
Prints the slave path (e.g. /dev/ttys012) on the first line, then echoes back everything the Windows side writes,
prefixed with 'ECHO:'. Map it with:  map-serial.sh <bottle> --add /dev/ttysNNN   and test with:  portlist.exe --echo COMn
Stops after --seconds (default 120). Uses only the Python standard library (os, pty, select, termios, tty)."""
import os, pty, select, sys, time, tty

secs = 120
if len(sys.argv) > 2 and sys.argv[1] == "--seconds":
    secs = int(sys.argv[2])
master, slave = pty.openpty()
tty.setraw(slave)
print(os.ttyname(slave), flush=True)
end = time.time() + secs
while time.time() < end:
    r, _, _ = select.select([master], [], [], 0.5)
    if r:
        try:
            data = os.read(master, 4096)
        except OSError:
            continue
        sys.stderr.write("pty_echo got %d bytes: %r\n" % (len(data), data))
        sys.stderr.flush()
        os.write(master, b"ECHO:" + data)
