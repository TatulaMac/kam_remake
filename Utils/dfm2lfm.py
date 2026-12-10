#!/usr/bin/env python3
"""Convert a Delphi text .dfm into a Lazarus .lfm for the FPC/LCL (macOS) build.

The .dfm stays the master (edited in Delphi). Re-run after changing the .dfm:
    python3 Utils/dfm2lfm.py src/forms/KM_FormMain.dfm src/forms/KM_FormMain.lfm

Text DFM and LFM share the same syntax; we only drop properties that LCL does not have.
TCategoryPanel / TCategoryPanelGroup are provided for FPC by src/forms/KM_LclCompat.pas.
"""
import re
import sys

# Properties (exact names, or prefixes ending with '.') that LCL components do not publish
DROP = {
    'ExplicitLeft', 'ExplicitTop', 'ExplicitWidth', 'ExplicitHeight',
    'ParentDoubleBuffered', 'TextHeight', 'ThumbLength', 'StyleElements', 'StyleName',
    'Ctl3D', 'ParentCtl3D',
}


def convert(src: str) -> str:
    out = []
    lines = src.replace('\r\n', '\n').split('\n')
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r'^\s*([A-Za-z_][\w.]*)\s*=\s*(.*)$', line)
        if m and m.group(1) in DROP:
            # skip the property including multi-line values: ( ... ), < ... >, { ... }
            value = m.group(2).strip()
            closer = {'(': ')', '<': '>', '{': '}'}.get(value[:1])
            i += 1
            if closer and not value.endswith(closer):
                while i < len(lines) and not lines[i].rstrip().endswith(closer):
                    i += 1
                i += 1
            continue
        out.append(line)
        i += 1
    return '\n'.join(out)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding='latin-1') as f:
        data = convert(f.read())
    with open(sys.argv[2], 'w', encoding='latin-1', newline='\n') as f:
        f.write(data)
