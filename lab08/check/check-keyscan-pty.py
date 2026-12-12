#!/usr/bin/env python3
import errno
import fcntl
import os
import pty
import select
import signal
import struct
import sys
import termios
import time

mode, margin, *command = sys.argv[1:]
if mode not in ('on', 'off') or not command:
    sys.exit('usage: check-keyscan-pty.py on|off margin command [args...]')

pid, fd = pty.fork()
if pid == 0:
    os.environ['TERM'] = 'xterm'
    os.execvp(command[0], command)

output = bytearray()
status = None

def read_until(marker, seconds):
    global status
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if marker is not None and marker in output:
            return True
        if select.select([fd], [], [], 0.1)[0]:
            try:
                data = os.read(fd, 65536)
                if data:
                    output.extend(data)
            except OSError as error:
                if error.errno != errno.EIO:
                    raise
        if status is None:
            child, result = os.waitpid(pid, os.WNOHANG)
            if child:
                status = result
        if status is not None:
            return marker is None or marker in output
    return False

try:
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 32, 100, 0, 0))
    if not read_until(('Margin: '+margin).encode(), 10):
        sys.exit('FAIL: window with requested margin was not displayed')
    os.write(fd, b'\x1bOP')  # xterm F1
    if mode == 'on':
        if not read_until(b'KEY_F(1)', 5):
            sys.exit('FAIL: F1 was not recognized')
        os.write(fd, b'\x1b')
        if not read_until(None, 5):
            sys.exit('FAIL: Esc did not terminate keyscan')
    else:
        if not read_until(None, 5) or b'KEY_F(1)' in output:
            sys.exit('FAIL: unrecognized F1 did not terminate keyscan')
    if not os.WIFEXITED(status) or os.WEXITSTATUS(status) != 0:
        sys.exit('FAIL: keyscan exit status is abnormal')
    print(f'PTY: F1 {mode}, margin={margin}, exit=0')
finally:
    if status is None:
        os.kill(pid, signal.SIGKILL)
        os.waitpid(pid, 0)
    os.close(fd)
