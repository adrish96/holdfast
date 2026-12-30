#!/usr/bin/python3
# Throwaway read-only helper: watches one file, writes its contents to the browser. Never writes a file.
import json, os, select, struct, sys, threading
path = os.path.join(os.path.dirname(os.path.realpath(__file__)), 'current.json')
def send():
    try: m = json.load(open(path))
    except (OSError, ValueError): m = {'sites': []}
    d = json.dumps(m).encode(); sys.stdout.buffer.write(struct.pack('=I', len(d)) + d); sys.stdout.buffer.flush()
threading.Thread(target=lambda: (sys.stdin.buffer.read(), os._exit(0)), daemon=True).start()
kq = select.kqueue(); fd = os.open(os.path.dirname(path), os.O_RDONLY)
ev = select.kevent(fd, select.KQ_FILTER_VNODE, select.KQ_EV_ADD | select.KQ_EV_CLEAR, select.KQ_NOTE_WRITE)
kq.control([ev], 0); send(); last = None
while True:
    kq.control(None, 1)
    try: s = os.stat(path).st_ino
    except OSError: s = 0
    if s != last: last = s; send()
