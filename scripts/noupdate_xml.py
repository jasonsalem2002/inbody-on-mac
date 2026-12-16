#!/usr/bin/env python3
"""Helper for apply-noupdate.sh / undo-noupdate.sh.

Edits entries in the <section name="LookinBody"> of LookinBody's Settings.xml
as plain text, preserving the UTF-8 BOM, CRLF line endings and indentation.

usage: noupdate_xml.py get  <Settings.xml> NAME          -> prints value, exit 3 if absent
       noupdate_xml.py set  <Settings.xml> NAME VALUE    -> set (insert if absent)
       noupdate_xml.py del  <Settings.xml> NAME          -> remove entry if present
"""
import re, sys, os, tempfile

def load(p):
    raw = open(p, 'rb').read()
    bom = raw.startswith(b'\xef\xbb\xbf')
    txt = raw[3:].decode('utf-8') if bom else raw.decode('utf-8')
    nl = '\r\n' if '\r\n' in txt else '\n'
    return bom, nl, txt

def save(p, bom, txt):
    d = os.path.dirname(os.path.abspath(p))
    fd, tmp = tempfile.mkstemp(dir=d, prefix='.Settings.xml.')
    with os.fdopen(fd, 'wb') as f:
        if bom:
            f.write(b'\xef\xbb\xbf')
        f.write(txt.encode('utf-8'))
    os.chmod(tmp, os.stat(p).st_mode & 0o7777)
    os.replace(tmp, p)

def section_span(txt):
    m = re.search(r'<section\s+name="LookinBody"\s*>', txt)
    if not m:
        sys.exit('LookinBody section not found')
    e = txt.find('</section>', m.end())
    if e < 0:
        sys.exit('LookinBody section not closed')
    return m.end(), e

def entry_re(name):
    return re.compile(r'(<entry\s+name="%s"\s*>)(.*?)(</entry>)' % re.escape(name), re.S)

def entry_line_re(name):
    return re.compile(r'[ \t]*<entry\s+name="%s"\s*(?:/>|>.*?</entry>)[ \t]*\r?\n?' % re.escape(name), re.S)

def main():
    op, path, name = sys.argv[1], sys.argv[2], sys.argv[3].upper()
    bom, nl, txt = load(path)
    s, e = section_span(txt)
    sec = txt[s:e]
    m = entry_re(name).search(sec)
    if op == 'get':
        if not m:
            sys.exit(3)
        print(m.group(2).strip())
        return
    if op == 'set':
        val = sys.argv[4]
        esc = val.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
        if m:
            if m.group(2) == esc:
                return
            sec = sec[:m.start(2)] + esc + sec[m.end(2):]
        else:
            empty = re.search(r'<entry\s+name="%s"\s*/>' % re.escape(name), sec)
            new = '<entry name="%s">%s</entry>' % (name, esc)
            if empty:
                sec = sec[:empty.start()] + new + sec[empty.end():]
            else:
                # insert before the closing </section>, keeping indentation
                ind = re.search(r'\n([ \t]*)<entry', sec)
                indent = ind.group(1) if ind else '    '
                stripped = sec.rstrip(' \t')
                sec = stripped + indent + new + nl + sec[len(stripped):]
    elif op == 'del':
        sec = entry_line_re(name).sub('', sec, count=1)
    else:
        sys.exit('bad op')
    save(path, bom, txt[:s] + sec + txt[e:])

main()
