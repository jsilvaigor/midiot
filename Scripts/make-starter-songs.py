#!/usr/bin/env python3
"""Writes the starter pieces bundled with the app into Resources/Songs as MusicXML.

All melodies are traditional or long out of copyright; the simple left-hand parts and
fingerings were written for Midiot. The pieces in `small` stay between C3 and C5, so they fit
a 25-key keyboard such as the Launchkey Mini without its octave buttons. Re-run after editing: python3 Scripts/make-starter-songs.py
"""
import os

TYPES = {1: ("eighth", False), 2: ("quarter", False), 3: ("quarter", True), 4: ("half", False),
         6: ("half", True), 8: ("whole", False)}


def note(name, eighths, staff, chord=False, finger=None):
    """name like 'E4', 'F#3' or 'Bb3', or 'R' for a rest; eighths is the length in eighth notes.
    Flats are taken to be in the key signature, so no sign is drawn."""
    kind, dotted = TYPES[eighths]
    if name == "R":
        return (f"<note><rest/><duration>{eighths}</duration><voice>{staff}</voice><type>{kind}</type>"
                + ("<dot/>" if dotted else "") + f"<staff>{staff}</staff></note>")
    sharp = "#" in name
    alter = "<alter>1</alter>" if sharp else "<alter>-1</alter>" if "b" in name else ""
    xml = "<note>" + ("<chord/>" if chord else "")
    xml += f"<pitch><step>{name[0]}</step>" + alter + f"<octave>{name[-1]}</octave></pitch>"
    xml += f"<duration>{eighths}</duration><voice>{staff}</voice><type>{kind}</type>" + ("<dot/>" if dotted else "")
    xml += ("<accidental>sharp</accidental>" if sharp else "") + f"<staff>{staff}</staff>"
    if finger:
        xml += f"<notations><technical><fingering>{finger}</fingering></technical></notations>"
    return xml + "</note>"


def song(title, composer, tempo, right, left, beats=4, fifths=0):
    """right: bars of (name, eighths, finger?) tuples; left: bars of chords (tuples of names) held a bar,
    or lists of (chord, eighths) for bars with more than one chord."""
    assert len(right) == len(left), title
    length = beats * 2
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           f'<score-partwise version="4.0"><work><work-title>{title}</work-title></work>',
           f'<identification><creator type="composer">{composer}</creator></identification>',
           '<part-list><score-part id="P1"><part-name></part-name></score-part></part-list><part id="P1">']
    for index, (rh, lh) in enumerate(zip(right, left)):
        bar = f'<measure number="{index + 1}">'
        if index == 0:
            bar += ('<attributes><divisions>2</divisions><key>'
                    f'<fifths>{fifths}</fifths></key>'
                    f'<time><beats>{beats}</beats><beat-type>4</beat-type></time><staves>2</staves>'
                    '<clef number="1"><sign>G</sign><line>2</line></clef>'
                    '<clef number="2"><sign>F</sign><line>4</line></clef></attributes>'
                    '<direction placement="above"><direction-type><metronome><beat-unit>quarter</beat-unit>'
                    f'<per-minute>{tempo}</per-minute></metronome></direction-type><staff>1</staff>'
                    f'<sound tempo="{tempo}"/></direction>')
        assert sum(n[1] for n in rh) == length, (title, index + 1)
        for n in rh:
            bar += note(n[0], n[1], 1, finger=n[2] if len(n) > 2 else None)
        bar += f"<backup><duration>{length}</duration></backup>"
        chords = lh if isinstance(lh, list) else [(lh, length)]
        assert sum(c[1] for c in chords) == length, (title, index + 1)
        for chord, eighths in chords:
            for i, name in enumerate(chord):
                bar += note(name, eighths, 2, chord=i > 0)
        out.append(bar + "</measure>")
    out.append("</part></score-partwise>")
    return "\n".join(out) + "\n"


def q(names, fingers=None):
    """A bar of quarter notes."""
    fingers = fingers or [None] * len(names)
    return [(n, 2, f) for n, f in zip(names, fingers)]


C, G, F = ("C3", "G3"), ("B2", "G3"), ("C3", "A3")

ode_a = [q(["E4", "E4", "F4", "G4"], [3, None, 4, 5]), q(["G4", "F4", "E4", "D4"], [5, 4, 3, 2]),
         q(["C4", "C4", "D4", "E4"], [1, None, 2, 3])]
ode = song("Ode to Joy", "Ludwig van Beethoven", 100,
           ode_a + [[("E4", 3, 3), ("D4", 1, 2), ("D4", 4)]]
           + ode_a + [[("D4", 3, 2), ("C4", 1, 1), ("C4", 4)]]
           + [q(["D4", "D4", "E4", "C4"], [2, None, 3, 1]),
              [("D4", 2, 2), ("E4", 1, 3), ("F4", 1, 4), ("E4", 2, 3), ("C4", 2, 1)],
              [("D4", 2, 2), ("E4", 1, 3), ("F4", 1, 4), ("E4", 2, 3), ("D4", 2, 2)],
              [("C4", 2, 1), ("D4", 2, 2), ("G3", 4, 1)]]
           + ode_a + [[("D4", 3, 2), ("C4", 1, 1), ("C4", 4)]],
           [C, G, C, G, C, G, C, [(G, 4), (C, 4)], G, [(G, 4), (C, 4)], [(G, 4), (C, 4)], G,
            C, G, C, [(G, 4), (C, 4)]])

jacques = song("Frère Jacques", "Traditional", 96,
               [q(["C4", "D4", "E4", "C4"], [1, 2, 3, 1])] * 2
               + [[("E4", 2, 3), ("F4", 2, 4), ("G4", 4, 5)]] * 2
               + [[("G4", 1, 4), ("A4", 1, 5), ("G4", 1, 4), ("F4", 1, 3), ("E4", 2, 2), ("C4", 2, 1)]] * 2
               + [[("C4", 2, 2), ("G3", 2, 1), ("C4", 4, 2)]] * 2,
               [C, C, C, C, C, C, [(C, 2), (G, 2), (C, 4)], [(C, 2), (G, 2), (C, 4)]])

lune_a = [q(["C4", "C4", "C4", "D4"], [1, None, None, 2]), [("E4", 4, 3), ("D4", 4, 2)],
          q(["C4", "E4", "D4", "D4"], [1, 3, 2, None]), [("C4", 8, 1)]]
lune = song("Au clair de la lune", "Traditional", 92,
            lune_a + lune_a
            + [q(["D4", "D4", "D4", "D4"], [2, None, None, None]), [("A3", 4, 1), ("A3", 4)],
               q(["D4", "C4", "B3", "A3"], [4, 3, 2, 1]), [("G3", 8, 1)]]
            + lune_a,
            [C, [(C, 4), (G, 4)], [(C, 4), (G, 4)], C] * 2
            + [("D3", "A3"), ("D3", "A3"), [(("D3", "A3"), 4), (("D3", "F#3"), 4)], G]
            + [C, [(C, 4), (G, 4)], [(C, 4), (G, 4)], C])

# Pieces for 25 keys, easiest first: the right hand stays in C4 to C5, the left in C3 to B3.

def bar(text):
    """A bar from text such as 'E4:3 D4 R:4'; a note without a length is a quarter."""
    return [(n, int(l or 2)) for n, _, l in (part.partition(":") for part in text.split())]


def bars(text):
    return [bar(b) for b in text.split("|")]


def step(*chords):
    """Half a bar for each chord: its lowest note on the beat, the others after it."""
    return [part for chord in chords for part in ((chord[:1], 2), (chord[1:], 2))]


REST = ("R",)
C5, G5 = ("C3", "G3"), ("D3", "G3")
C3, F3, G3 = ("C3", "E3", "G3"), ("C3", "F3", "A3"), ("D3", "G3", "B3")

mary = song("Mary Had a Little Lamb", "Traditional", 92,
            bars("E4 D4 C4 D4 | E4 E4 E4:4 | D4 D4 D4:4 | E4 G4 G4:4 |"
                 "E4 D4 C4 D4 | E4 E4 E4 E4 | D4 D4 E4 D4 | C4:8"),
            [("C3",), ("C3",), ("G3",), ("C3",), ("C3",), ("C3",), ("G3",), ("C3",)])

row_end = "C4 E4 G4 G4 |"
row = song("Lightly Row", "Traditional", 96,
           bars("G4 E4 E4:4 | F4 D4 D4:4 | C4 D4 E4 F4 | G4 G4 G4:4 |"
                "G4 E4 E4 E4 | F4 D4 D4 D4 |" + row_end + "E4 E4 E4:4 |"
                "D4 D4 D4 D4 | D4 E4 F4:4 | E4 E4 E4 E4 | E4 F4 G4:4 |"
                "G4 E4 E4 E4 | F4 D4 D4 D4 |" + row_end + "C4:8"),
           [C5, G5, C5, C5] * 2 + [G5, G5, C5, C5] + [C5, G5, C5, C5])

london_a = "G4:3 A4:1 G4 F4 | E4 F4 G4:4 |"
london = song("London Bridge", "Traditional", 104,
              bars(london_a + "D4 E4 F4:4 | E4 F4 G4:4 |" + london_a + "D4:4 G4:4 | E4 C4:6"),
              [C5, C5, G5, C5] * 2)

star_a = "C4 C4 G4 G4 | A4 A4 G4:4 | F4 F4 E4 E4 | D4 D4 C4:4"
star_b = "G4 G4 F4 F4 | E4 E4 D4:4"
star_la = [step(C3, C3), step(F3, C3), step(F3, C3), step(G3, C3)]
star = song("Twinkle, Twinkle, Little Star", "Traditional", 88,
            bars("|".join([star_a, star_b, star_b, star_a])),
            star_la + [step(C3, F3), step(C3, G3)] * 2 + star_la)

bells_a = ("E4 E4 E4:4 | E4 E4 E4:4 | E4 G4 C4:3 D4:1 | E4:8 |"
           "F4 F4 F4:3 F4:1 | F4 E4 E4 E4:1 E4:1 |")
bells = song("Jingle Bells", "James Lord Pierpont", 112,
             bars(bells_a + "E4 D4 D4 E4 | D4:4 G4:4 |" + bells_a + "G4 G4 F4 D4 | C4:8"),
             [C3, C3, C3, C3, F3, C3, G3, G3, C3, C3, C3, C3, F3, C3, G3, C3])

saints = song("When the Saints Go Marching In", "Traditional", 120,
              bars("R C4 E4 F4 | G4:8 | R C4 E4 F4 | G4:8 | R C4 E4 F4 | G4:4 E4:4 | C4:4 E4:4 | D4:8 |"
                   "R E4 E4 D4 | C4:6 C4 | E4:4 G4 G4 | F4:8 | R:4 E4 F4 | G4:4 E4:4 | C4:4 D4:4 | C4:8"),
              [REST, C3, C3, C3, C3, C3, C3, G3, G3, C3, C3, F3, F3, C3, G3, C3])

susanna_a = "E4 G4 G4:3 A4:1 | G4 E4 C4:3 D4:1 |"
susanna_up = "D4:6 C4:1 D4:1 |"
susanna = song("Oh! Susanna", "Stephen Foster", 108,
               bars("R:6 C4:1 D4:1 |" + susanna_a + "E4 E4 D4 C4 |" + susanna_up
                    + susanna_a + "E4 E4 D4 D4 | C4:8 |"
                    "F4:4 F4:4 | A4 A4:4 A4 | G4 G4 E4 C4 |" + susanna_up
                    + susanna_a + "E4 E4 D4 D4 | C4:8"),
               [REST, step(C3, C3), step(C3, C3), step(C3, C3), step(G3, G3),
                step(C3, C3), step(C3, C3), step(C3, G3), step(C3, C3),
                step(F3, F3), step(F3, F3), step(C3, C3), step(G3, G3),
                step(C3, C3), step(C3, C3), step(C3, G3), step(C3, C3)])

birthday = song("Happy Birthday to You", "Mildred and Patty Hill", 100,
                bars("R:4 C4:1 C4:1 | D4 C4 F4 | E4:4 C4:1 C4:1 | D4 C4 G4 | F4:4 C4:1 C4:1 |"
                     "C5 A4 F4 | E4 D4 Bb4:1 Bb4:1 | A4 F4 G4 | F4:6"),
                [REST, ("F3", "A3"), ("E3", "G3"), ("E3", "G3"), ("F3", "A3"),
                 ("F3", "A3"), ("D3", "F3", "Bb3"), [(("F3", "A3"), 4), (("E3", "G3"), 2)], ("F3", "A3")],
                beats=3, fifths=-1)

small = [("Mary Had a Little Lamb", mary), ("Lightly Row", row), ("London Bridge", london),
         ("Twinkle, Twinkle, Little Star", star), ("Jingle Bells", bells),
         ("When the Saints Go Marching In", saints), ("Oh! Susanna", susanna),
         ("Happy Birthday to You", birthday)]

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources", "Songs")
os.makedirs(root, exist_ok=True)
for name, xml in [("Ode to Joy", ode), ("Frère Jacques", jacques), ("Au clair de la lune", lune)] + small:
    with open(os.path.join(root, name + ".musicxml"), "w", encoding="utf-8") as f:
        f.write(xml)
    print("wrote", name)
