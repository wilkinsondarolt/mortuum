"""Print a frame's objects and events as readable text.

usage: python3 tools/listing.py <MORT10.GAM> <frame index> [out file]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import knp
from knp_names import ACTIONS, COMPARISONS, CONDITIONS, EXPRESSIONS, OPERATORS

SYSOBJ = {-7: 'Player', -6: 'Keyboard', -5: 'Create', -4: 'Timer', -3: 'Storyboard',
          -2: 'Sound', -1: 'Special'}
VK = {0x20: 'Space', 0x25: 'Left', 0x26: 'Up', 0x27: 'Right', 0x28: 'Down', 0x70: 'F1',
      0x12: 'Alt', 0x10: 'Shift', 0x11: 'Ctrl', 0x1b: 'Esc', 0x0d: 'Enter'}


def main():
    gam = open(sys.argv[1], 'rb').read()
    fr = knp.frames(gam)[int(sys.argv[2])]
    out = open(sys.argv[3], 'w') if len(sys.argv) > 3 else sys.stdout
    defs = fr['defs']

    def oname(oi):
        return defs[oi]['name'].replace('\r\n', ' ')[:28] if oi < len(defs) else '#%d' % oi

    def expr(toks):
        s = []
        for t in toks:
            if 'op' in t:
                s.append(OPERATORS.get(t['op'], 'op%d' % t['op']))
            elif 'sys' in t:
                s.append(str(t['value']) if t['sys'] == 0 else
                         '%s(%d)' % (EXPRESSIONS.get((-1, t['sys']), 'sys%d' % t['sys']), t['value']))
            else:
                nm = EXPRESSIONS.get((t['obj_type'], t['num']), 'e%d' % t['num'])
                s.append('%s.%s' % (oname(t['oi']), nm))
        return ' '.join(s)

    def param(p):
        c = p['code']
        if c == 1:
            return '[%s]' % oname(p['oi'])
        if c in (2, 13):
            return '%.2fs' % (p['value'] / 1000)
        if c == 14:
            return VK.get(p['value'], chr(p['value']) if 32 < p['value'] < 127 else 'vk%d' % p['value'])
        if c in (3, 26, 31):
            return str(p['value'])
        if c == 6:
            return '"%s"' % p['name']
        if c in (9, 18):
            pos = p['position']
            rel = 'at (%d,%d)' % (pos['x'], pos['y']) if pos['parent'] < 0 else \
                'at %s+(%d,%d)' % (oname(pos['parent']), pos['x'], pos['y'])
            sp = ' speed %d' % p['speed'] if c == 18 else ''
            return '%s %s%s' % (oname(p['oi']), rel, sp)
        if c in (16, 30):
            pos = p['position']
            return '(%d,%d)' % (pos['x'], pos['y']) if pos['parent'] < 0 else \
                '%s+(%d,%d)' % (oname(pos['parent']), pos['x'], pos['y'])
        if c == 10:
            return 'anim %d "%s"' % (p['value'], p['name'])
        if c == 19:
            return 'zone (%d,%d)-(%d,%d)' % (p['x1'], p['y1'], p['x2'], p['y2'])
        if c == 22:
            return expr(p['expr'])
        if c == 23:
            return '%s %s' % (COMPARISONS.get(p['comparison'], '?'), expr(p['expr']))
        if c == 24:
            return '#%06x' % p['value']
        if c == 29:
            return 'dirs %08x' % p['value']
        return 'p%d:%s' % (c, p.get('raw', p.get('value')))

    def item(it, table):
        t, n = it['type'], it['num']
        nm = table.get((t, n), '%s%d' % ('c' if table is CONDITIONS else 'a', n))
        subj = SYSOBJ.get(t, None) or oname(it['oi'])
        neg = 'NOT ' if it['flags2'] & 1 and table is CONDITIONS else ''
        ps = ', '.join(param(p) for p in it['params'])
        return '%s%s.%s(%s)  [%d/%d]' % (neg, subj, nm, ps, t, n)

    print('Frame %d "%s"  %dx%d' % (fr['number'], fr['name'], fr['width'], fr['height']), file=out)
    print('\nObjects:', file=out)
    for d in defs:
        print('  %3d %-28s %s' % (d['index'], d['name'].replace('\r\n', ' ')[:28], d['type']), file=out)
    groups, _ = knp.parse_events(fr['events_raw'])
    print('\nEvents:', file=out)
    for gi, g in enumerate(groups):
        if all((a['type'], a['num']) in ((-1, 0), (-1, 1)) for a in g['actions']):
            continue   # editor-generated placeholder lines with no real action
        print('\n%4d  IF   %s' % (gi, item(g['conditions'][0], CONDITIONS)), file=out)
        for c in g['conditions'][1:]:
            print('      AND  %s' % item(c, CONDITIONS), file=out)
        for a in g['actions']:
            print('      DO   %s' % item(a, ACTIONS), file=out)


main()
