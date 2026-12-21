# mutants

![the opening](screenshots/opening.png)

Eight small creatures live in the norns and sing softly together. You listen, you
keep the two you like, they have children, and you breed a music by ear,
generation after generation.

Each creature is one line of arithmetic on time, such as `t*(42&t>>10)`. Nobody has
to read it. Such lines are known as *bytebeats*, and played as they are they
are harsh. Here a line is only the score: the script finds the tune that is in it,
and a pad, a choir, a harp or a glass sings it, slowly, in a large room. All
of them take their notes from the same slow chords, so whatever is born goes with
the others.

## Install

- **distaff**: open the scripts store (the bag button, top right), press
  **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/mutants`, then
  SYSTEM > RESTART. It needs nothing else.

## Play

Turn E2 until you like what you hear, press K2, choose another, K2 again, then
K3.

### The brood

![the brood: one in front, two kept as parents, two that sing on](screenshots/brood.png)

The large one is the one you have chosen: you always hear it, in front. Those with
a **note** beside them sing on behind it, those with a **heart** will be the
parents, the others sleep. A creature hops when it begins a note. Its name and its
voice are at the bottom.

| | |
|---|---|
| E1 | the page: brood, tree, body, sky |
| E2 | choose a creature |
| E3 | radiation: how much the children differ from their parents |
| K2 | keep this one as a parent; two at most, the oldest choice leaves |
| K3 | breed: the parents stay, their children take the other places |
| K1 + K2 | this one sings on when you leave it; again: it is silent |
| K1 + K3 | back a generation |
| K1 + E1 | tempo |
| K1 + E2 | the rate of this one, 1/4 to 3: how fast it goes through its song, and how high it sings |
| K1 + E3 | its level |

With one parent kept you get its mutants, with none the mutants of the one
chosen. The children come as eggs, which open one after another:

![the eggs open one after another](screenshots/eggs.png)

A child takes over from whoever sang in its place. It has part of its parents'
tune and, most of the time, the voice of one of them. Among eight there is always
a low one, one that holds its notes and one that is struck. Press K3 again for
other children of the same parents.

### The tree

Every generation is a row, the last at the bottom. The one in the frame is the one
you hear, and the lines lit go up to its parents and to theirs.

![the family tree, the parents of one creature lit](screenshots/tree.png)

| | |
|---|---|
| E2, E3 | walk along a generation, up and down the generations |
| K2 | bring this ancestor back among the eight, and keep it |
| K3 | breed from it, if nobody is kept |

The family is kept when the script is closed, up to 99 generations.

### The body

One creature walks along its song. Each bar is a note: as long as it is held, as
high as it is sung; the bright one is the one you hear. Behind it is the sound of
the formula, where the notes come from. The formula itself is at the top.

![a creature walking along its song, its voice chosen: harp](screenshots/body.png)

E2 goes through its genes and E3 changes them. The first four are its voice:

| gene | |
|---|---|
| voice | deep, pad, choir, wind, flute, glass, bell, harp |
| light | 0 dark to 9 bright |
| swell | 0 short to 9 slow to come and slow to go |
| octave | one lower, as it is, one higher |

Then come those of the formula, a number, a note of a melody or an operator at a
time. What you change is in white:

![a note of the formula chosen](screenshots/formula.png)

Hold K2 and turn E2 to move to another moment of its life, E3 to have it go
round in a few eighths of it. K2 alone keeps it as a parent.

### The sky

What is for all of them. Every note is a star over the creature that sings it, the
higher the note the higher the star, and it fades with it. The moon is full on the
first chord of the round and wanes with the next ones. The ten lines
at the bottom are the ten settings, as full as they are; E2 chooses one, E3
changes it.

![the sky: a star for each note, the moon for the chord](screenshots/sky.png)

| | |
|---|---|
| climate | the round of chords: dawn, dusk, moss, snow, tide; still and night stay on one |
| a chord lasts | 8 to 128 beats |
| root | the key |
| calm | how few notes they keep of their songs |
| space, long | how much of the room one hears, how long it rings |
| shimmer | an octave above, in the room only |
| echo | on the beat |
| tone, warmth | how bright; an old tape, never quite straight |

For something very still: calm at 90, long at 20 seconds, the tempo at 45.

## Grid

**128**: a row a creature.

| column | |
|---|---|
| 1 | it sings on, or not |
| 2 | kept as a parent. **Hold two of these together: these two breed** |
| 3 to 8 | its rate: 1/2, 2/3, 3/4, 1, 3/2, 2 |
| 9 to 16 | the eight moments of its life: press to go there on the beat, hold two to loop between them, press one to go on. Brighter where it sings, dark where it is silent |

A rate or a kept key also chooses its creature.

**64**: the first eight columns of the 128. While K1 is held on the norns, the
eight columns are the moments.

**256**: the 128 on top. Below on the left, the tree: a row a generation, the
last at the bottom; press to hear an ancestor, press it again to bring it back.
Below on the right, the creature you hear, alive: press it to breed.

## Arc

Four rings: its level; its rate p/q, as p bright marks against q dim ones, with a
light that goes round and meets them in time; its life, which you turn **as a
hand along the strings**: it sings each note you pass; the radiation. On an arc with
two rings: its life, its rate.

## Knobs and faders

A Midi Fighter Twister as it leaves the factory, or the **knobs** of distaff. The
rings follow what you change elsewhere.

| bank | turn | press |
|---|---|---|
| 1 | the eight levels; the eight rates | sings on or not; kept or not |
| 2 | radiation, calm, tone, warmth / space, shimmer, echo, volume / climate, tempo, the creature chosen, its moment / how many go round, -, -, - | the last three: keep, breed, back |

A 16n, or the **faders** of distaff (CC 32 to 47, channel 1): the eight levels,
then the eight rates. A fader acts once it reaches the value it moves; the
parameter *faders* makes them jump instead.

## MIDI keyboard

Any other MIDI device plays with the voice of the creature chosen, up to six notes.
It takes velocity, pitch bend, the mod wheel (vibrato) and the sustain pedal.

## Parameters

- **radiation**, **jumps on** (a sixteenth to a bar), breed, keep, back, the one
  chosen, its moment and its loop: all can be mapped.
- **levels**, **rates**, **who sings on**: eight of each.
- **chords**: climate, how long a chord lasts, root, and *tuning*: pure, so that
  what is held does not beat, or equal, as a piano.
- **sound**: those of the sky, width, volume.
- **keyboard**, **controllers**.
- **the family's papers**: *write the formulas* writes everybody in the family as
  text in `dust/data/mutants`, with a second form for the bytebeat players of
  the web where it is needed; *begin again* calls the eight founders back.

A PSET keeps its own family beside it.

## How it works

A life is 131072 of `t`, thirty-two steps, sixteen beats at rate 1. At each step
the script computes a short piece of the formula, the bytes a bytebeat player
would play, and looks for the note in it: the peak of its spectrum whose multiples
hold the most. So it finds the melody of the forty-two, and it finds one in
formulas nobody has written. How loud each step is tells which ones are sung, and
*calm* how many of them.

A voice keeps what suits it. A pad takes one chord from eight steps, a choir one
note from four, a harp the steps that stand out. The shape of the tune is kept,
its notes are the nearest ones in the chord of the moment, never a semitone from
one that is already sounding. In the low there are only roots and fifths.

A formula is a tree. A mutation moves a shift by one, a number to its
double or to a neighbour, a note of a melody, an operator to its cousin, wraps
a part in something of time, copies or removes one. Two parents exchange
parts, and each gene of the voice comes from one or the other. A child that is
silent, never moves or is the twin of another is drawn again.

A body is eight rows, a row a bit of the formula's byte, from the highest to the
lowest, and five columns, a column a moment of its life, then their mirror. That is
why relatives look alike.

Sources:

- Ville-Matias Heikkilä, *Discovering novel computer music techniques by
  exploring the space of short computer programs*, 2011:
  [arXiv:1112.1368](https://arxiv.org/abs/1112.1368); and his notes of the same
  year, [Algorithmic symphonies from one line of code](http://countercomplex.blogspot.com/2011/10/algorithmic-symphonies-from-one-line-of.html)
  and [Some deep analysis of one-line music programs](http://countercomplex.blogspot.com/2011/10/some-deep-analysis-of-one-line-music.html).
- Three founders are known formulas from there: *nonu*, the forty-two melody,
  found by several people; *sefi*, by stephth; *rola*, by Rrrola. The other five
  were written for this script.
- Richard Dawkins' biomorphs, in *The Blind Watchmaker*, for the idea of breeding
  by choosing.

## Not tried

Only the virtual grid, arc, knobs, faders and keyboard of distaff were. Nor has
it been run on a real norns.

## Licence

MIT (`LICENSE`).
