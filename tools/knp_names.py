"""Names for Klik & Play condition / action / expression codes, keyed by (object type, num).

KNP's numbering is its own (it predates Click & Create's). Entries were worked out from how
Mortuum uses them: parameter types, the objects they apply to, and behaviour in the original.
A trailing '?' marks a guess that has not been confirmed.

Object types: -7 player, -6 keyboard/mouse, -5 create, -4 timer, -3 storyboard, -2 sound,
-1 special, 2 active, 3 text, 5 score, 7 counter.
"""

CONDITIONS = {
    (-1, -3): 'Compare',              # expression vs expression
    (-1, -4): 'RestrictFor',          # TIME
    (-1, -6): 'Once?',
    (-1, -7): 'OnlyOneActionWhenLooping',
    (-4, -1): 'TimerGreater',
    (-4, -2): 'TimerLess',
    (-4, -3): 'TimerEquals',
    (-4, -4): 'Every',
    (-6, -1): 'KeyPressed',
    (-6, -2): 'KeyDown',
    (-6, -5): 'MouseClicked',
    (-6, -6): 'MouseClickedInZone',
    (-7, -3): 'CompareLives',
    (2, -11): 'EnteringPlayfield',
    (2, -12): 'LeavingPlayfield',
    (2, -18): 'Collision',            # OBJECT
    (7, -1): 'CompareCounter',
}

ACTIONS = {
    (-1, 0): 'Skip?',
    (-1, 1): 'Skip2?',
    (-2, 0): 'PlaySample',
    (-2, 4): 'PlayLoopingSample',
    (-3, 0): 'NextFrame',
    (-3, 2): 'JumpToFrame',
    (-3, 4): 'EndApplication',
    (-5, 0): 'CreateObject',
    (-7, 0): 'SetScore',
    (-7, 1): 'SetLives',
    (-7, 2): 'IgnoreControls',
    (-7, 3): 'RestoreControls',
    (-7, 4): 'AddScore',
    (-7, 5): 'AddLives',
    (2, 2): 'SetDirection',
    (2, 3): 'SetPosition',
    (2, 4): 'SetX',
    (2, 5): 'SetY',
    (2, 6): 'Stop',
    (2, 8): 'SetSpeed',
    (2, 11): 'Bounce',
    (2, 18): 'ForceAnimation',
    (2, 24): 'Destroy',
    (2, 25): 'LookAt?',
    (2, 26): 'Shoot',
    (2, 44): 'ShootToward?',
    (3, 1): 'SetPosition',
    (3, 3): 'SetColour',
    (3, 4): 'SetParagraph',
    (7, 0): 'SetCounter',
    (7, 1): 'AddCounter',
    (7, 2): 'SubtractCounter',
}

EXPRESSIONS = {
    (-1, 0): 'const',
    (-1, 1): 'random',
    (7, 0): 'value',
}

OPERATORS = {2: '+', 4: '-', 6: '*', 8: '/', 10: 'mod'}
COMPARISONS = {0: '=', 1: '<>', 2: '<=', 3: '<', 4: '>=', 5: '>'}
