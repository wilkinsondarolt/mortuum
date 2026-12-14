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
    (2, -2): 'CompareObjectCount',
    (2, -3): 'BackdropCollisionDefault?',  # editor-generated, always paired with no action
    (2, -6): 'Bouncing?',
    (2, -7): 'MovementStopped?',
    (2, -11): 'EnteringPlayfield',
    (2, -12): 'LeavingPlayfield',     # SHORT: 1 left?, 2 right?, 4 top?, 8 bottom?
    (2, -13): 'AnimationFinished',
    (2, -14): 'AnimationPlaying',
    (2, -15): 'c-15?',
    (2, -17): 'BackdropCollision',
    (2, -18): 'Collision',            # OBJECT
    (2, -19): 'CompareValueA',
    (2, -20): 'CompareSpeed?',
    (2, -21): 'CompareY',
    (2, -22): 'CompareX',
    (2, -25): 'CompareValueB',
    (2, -26): 'CompareValueC',
    (2, -27): 'CompareObjectsInZone',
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
    (2, 25): 'LookAt',
    (2, 27): 'SetValueA',
    (2, 28): 'AddValueA',
    (2, 29): 'SubValueA',
    (2, 37): 'SetValueB',
    (2, 38): 'AddValueB',
    (2, 39): 'SubValueB',
    (2, 40): 'SetValueC',
    (2, 41): 'AddValueC',
    (2, 42): 'SubValueC',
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
    (-4, 0): 'timer',
    (-6, 0): 'mouseX',
    (-6, 1): 'mouseY',
    (-7, 0): 'score',
    (-7, 1): 'lives',
    (2, 0): 'x',
    (2, 1): 'y',
    (2, 3): 'speed',
    (2, 6): 'count',
    (2, 7): 'valueA',
    (2, 10): 'direction',
    (2, 11): 'valueB',
    (2, 12): 'valueC',
    (7, 0): 'value',
}

OPERATORS = {2: '+', 4: '-', 6: '*', 8: '/', 10: 'mod'}
COMPARISONS = {0: '=', 1: '<>', 2: '<=', 3: '<', 4: '>=', 5: '>'}
