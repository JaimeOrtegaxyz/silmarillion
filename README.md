<h1 align="center">
  <img src="docs/logo.svg#gh-light-mode-only" alt="Silmarillion" width="460">
  <img src="docs/logo-dark.svg#gh-dark-mode-only" alt="Silmarillion" width="460">
</h1>

A four-pad instrument for writing electronic music on a Mac trackpad. A pad can be a whole drum kit, a sliding bass, a chord that takes several bars to open, or a way of playing fragments of another pad. Each one has its own pattern. Everything runs locally. The only audio Silmarillion records is its own output.

## Learn Silmarillion in 11 short videos

**[Open Studio](https://jaimeortegaxyz.github.io/silmarillion/studio/)** · [Write your first beat](https://jaimeortegaxyz.github.io/silmarillion/studio/#03) · [Download the practice files](https://github.com/JaimeOrtegaxyz/silmarillion/releases/download/studio-v1/Practice.zip)

Build a track from a blank grid to a finished arrangement. Follow all 50 minutes or pick a chapter, open its sketch on your Mac and play along. Switch off the narration to hear just the instrument.

[![Studio showing how to layer a hi-hat over the kick, with the chapter list and editable sketches](docs/studio.png)](https://jaimeortegaxyz.github.io/silmarillion/studio/#03/5)

## Build and open

Silmarillion requires macOS 14 or later and Xcode Command Line Tools.

```sh
git clone https://github.com/JaimeOrtegaxyz/silmarillion.git
cd silmarillion
./build.sh
open build/Silmarillion.app
```

The app bundles its sound bank and both example sketches. You can also [render the demos locally](#render-the-demos).

## Start playing

![Silmarillion with the built-in piece Inlet open: four pads, a step grid and the sound inspector](docs/silmarillion.png)

1. Press **Space** to play **Inlet**. If a previous session opened, choose **Inlet** from the top menu first. Leave **Chain** on to hear all four sections. The Q pad plays an entire kit. Press **A S D F G H J K** to hear its eight sounds.
2. Click the small **W** keycap, then **Y**. Try a different bass phrase with the arrow keys. Move **Density** and **Variation**. **O** switches between the new idea and the original. Press **Return** to keep it or **Esc** to go back.
3. Select **R** and press **I**. Try **Fields → Vespers**. Keep the notes and change the voice on just one section or across the entire piece.
4. Stop with **Space**. Press **U** and **T**. The full trackpad now plays R. Hold a finger down, move up to change the sound and slide sideways to choose another pitch. Lift to let the sound decay. **Esc** gives the pointer back. **U** restores the four zones.
5. Press **⌘N** for a blank sketch with those four sounds. **Return** starts recording. **C** catches recent playing even if you never armed Record. **⌘Z** gets you back to the previous edit.

**?** opens the guide. **0** stops playback and releases held voices. The app never changes system trackpad preferences. Some multi-finger gestures are reserved by macOS.

## Five ways in

These are original pieces made with the built-in sounds. Select a name in the top menu to play the editable version. Turn off **Chain** to stay on one section.

| Built-in piece | What to try |
| --- | --- |
| **Inlet** · 127 bpm | Select Q and open **Design**. Change just the snare on S, tune it against the bass and try a different kit on the same break. |
| **Blue hour** · 82 bpm | No beat. Watch the long overlapping notes in W. Draw a slow rise through the rests in **Motion**. |
| **Afterimage** · 111 bpm | A falling melody persists as the rhythm changes. Compare A and D, then try a different set of chords on E. |
| **Balance** · 104 bpm | W and E are bouncing objects. Change Elasticity. R follows the level of W, so even one throw can move the whole space. |
| **Teeth** · 164 bpm | Two kits, a bent bass and reversed fragments. Solo R with **X** and experiment with Routing in **Design**. |

Two more sketches are available in the same menu. [Jetty](Examples/Jetty.json) is the two-bar pattern built in the 38-second walkthrough. [Copper](Examples/Copper.json) contains a break captured at 148 bpm, sliced and replayed at 132 bpm.

## Sound and phrase libraries

**I** opens Sounds. Click a pad name to do the same. Use **Tab** for the next family and the arrows to try a sound. With playback running, the new sound takes over that pad in context. With playback stopped, selecting it plays a note. **Listen** strikes it again. **A–K** plays the candidate. **O** compares, **Return** applies, **Esc** cancels. The section named in the header is the destination even if Chain advances while you listen. Choose **All sections** to change all four.

**Y** opens Phrases. Try 36 rhythms, bass lines, melodies, chord progressions and slow movements. The notes use the current scale. The destination keeps its sound, mix, motion and routing. Density thins the line or adds quieter responses. Variation changes inner pitches, nudges and accents. Both are deterministic for the current seed. Move them back to zero to hear the written phrase.

**Save sound** in Design stores a personal patch or kit. **Save original row** in Phrases stores the selected row before the preview. These two libraries live in `~/Library/Application Support/Silmarillion/`. A saved sketch contains its own sound settings and notes, so changing the library later cannot change it.

## Design a voice

There are 64 new patches, six eight-sound kits, eight Classic voices and the sample player. Start with a patch, then open **Design** to change the following parts independently.

| Control | What it does |
| --- | --- |
| Play | **Hit** lets each stroke decay. **Hold** sustains to release. **Glide** connects overlapping notes on continuous pitched sources. **Bounce** creates accelerating impacts with diminishing energy. **Swarm** scatters short strokes. |
| Voicing | Play a single note, fifth, triad, ninth, open chord, cluster or octave. An explicitly drawn chord takes priority. |
| Source | Change the generator and its material control. Adjust drift, stereo width and drive. Tone, tail, gain and tuning are in the inspector. |
| Grains | Blend fragments from Strings, Vapour, Scrap, Cinders, Motor or Debris. **Scan** moves the read position. **Grain** sets the window length. The note controls pitch independently of the scan. |
| Routing | **Duck** dips with the input. **Follow** opens with it. **Ring mod** multiplies two waveforms. **Rewind** lets this pad play reversed fragments of its input. Choose the source and amount. |
| Room | Set the pad’s send here and the shared room in Output. Try keeping the sub nearly dry and sending a lot of the distant field. |

The 16 new generators cover percussion (Piston, Wire, Foil, Relay), bass (Mass, Rubber), pitched instruments (Arc, Felt), fields (Veil, Choir, Bowed, Tides), resonant objects (Alloy, Vessel) and fractures (Fault, Shards). Play style and voice are independent. Try a vessel on Hold, a noisy field on Swarm or a resonating plate on Bounce.

For a kit, **Design** shows the eight keys. Click a sound to audition and select it. Drag the numbers below to trim that slot’s level, tuning and pan. Use its arrow to replace it. Up to four slots can sound on each step. The whole kit still takes just one pad.

### Play

- **Q W E R** strike the four pads. Clicking the small keycap selects without sounding it. The trackpad has the same four zones from left to right. On-screen pads also respond to mouse drags.
- **Rhythm** uses two axes per pad. Hold a quarter second to preview your change. Assign tone, hit count, decay, shift, level, notes, colour or pan. Option-click an axis menu to give all rhythm pads the same pair.
- **Notes** plays a pitch or slice on contact and retriggers as you cross boundaries. Height sets tone and strength. **P** switches the selected pad between rhythm and notes. Option-click a mode to set all pads.
- **L** puts all pads in Link. Anchor one finger, then touch another pad. The second finger’s height borrows more of the first rhythm. Move the fingers closer to align the two or cross them to shift the other way. Keyboard plus mouse works too.
- **B** blends toward the next section. Pick a destination with **To** in Perform. The pad keeps its instrument and length. At mid-height, travel left to right and back to compare variations without committing. Hold **V** briefly to keep the current live rows.
- **A S D F G H J K** play the selected pad in the new pieces. **N** switches between that pad and the resonator. The resonator tunes unlocked voices and leaves the last root active. A free resonator performance is recoverable with Catch.
- Hold **Shift** to repeat a 32nd-note slice. Release to rejoin the running pattern. **Z** mutes the selected voice, **X** solos it. Option-click M to solo.

### Write

- **Return** toggles recording. Taps overdub the nearest swung step. Lower **Groove → Snap** to keep more of your timing. Repeated taps can become rolls. On a held sound the time between touch and release becomes its gate. Vertical motion during a held note writes tone changes. A rhythm gesture writes the steps it crosses.
- **Steps** accepts paint and erase drags. Option-drag vertically for accents. Click a dash to extend a row, or drag Steps up to 64. **[** and **]** change page. Follow turns pages during playback. Drag number boxes vertically or click their top and bottom halves for single increments.
- **Hits** spaces pulses evenly while carrying their notes forward. **Shift** rotates the row with its accents. **Row edits** can double, reverse, copy, paste, pin or clear a row.
- **Notes** lets you draw a melody. Use **1–8 / 9–16** for the lower or upper register. On a new voice, **⌘-click** adds or removes chord tones, up to four pitches per step. In a kit, click directly to layer sounds. Option-drag erases a whole step.
- Drag the right edge of the first note in a chord to set its length. **Shape → Gate** reaches 64 sixteenths, including across page boundaries. Option-drag resets the override.
- **Motion** changes tone, colour, level and pan continuously between breakpoints. Draw through rests or across a held chord. Option-drag removes points. Clear resets one curve. Tone, colour and pan are offsets. Level ranges from silence to the pad’s set level.
- **Shape** draws values across existing notes. Rests stay silent. Set accent, tone, decay, timing, chance, repeat count or cycle. Timing is a percentage of one sixteenth before or after the swung step. Cycle can play all, odd, even or every fourth pass. Option-drag resets values.
- Drag one row name onto another to connect them. The destination starts with **Answer** and a one-step delay. Repeat the drag to disconnect. Answer adds quiet replies, Avoid removes collisions and Accent stresses collisions. A source is its written pulse before mute, rules and Scatter. A muted source still works.
- **Scatter** adds omissions, bursts, timbre variation and fragments at collisions. Set its seed, repeat period or continuing variation in Groove. **Reroll** changes the seed. **Pin** protects a row from Scatter's hit changes and from Derive. The shared output effects can still affect its sound.

### Arrange

**1–4** queue A through D at the next bar. **Derive** writes a variation into the next slot and cues it. Try thinning, interlocking, displacing, reversing or combining the current and destination rhythms. **⌘Z** undoes, **⇧⌘Z** redoes.

**Form** is a repeating order of up to 16 section entries. Click an entry to change or remove it. **+ Order** appends. Each section can last 1–16 bars or follow its longest row automatically. The Δ number moves it by scale degrees. Enable **Chain** to follow the order. Rows of 16 steps or less keep their phase across changes. Longer phrases restart at launch. The key and nine tunings, including Chromatic, are beside the keyboard.

### Sample

Drop a mono or stereo audio file of up to 30 seconds on a pad, or use **⌘I**. Each pad shares one clip across A–D. Replacing it changes all sections that use that pad’s sample. The waveform handles trim the playback region. Reverse plays backward.

**One shot** transposes the sample by pitch. Choose 2, 4, 8 or 16 slices to play pieces instead. **Chop to 1, 2 or 4 bars** replaces the row with a sequence of 16 slices fitted to the tempo. This uses varispeed, so pitch changes with speed. Tune offsets it further. Use **Shuffle slices**, Notes, Shift or repeats to rewrite it. Undo restores the earlier row.

## Keep and export

**⌘S** saves your sketch. **⇧⌘S** saves a new copy. **⌘O** opens a sketch. All four sections, locks, tuning, seed, arrangement and imported samples travel inside the JSON file. Sketch formats 1 through 3 still open. Version 4 adds voice designs, kits, motion, gates and written chords. Save an older project to a new file to retain its previous format. The app periodically stores a separate recovery copy in `~/Library/Application Support/Silmarillion/Last session.json`. Reopening a recovered draft asks for a destination on the next save. On the first upgrade from an older draft, Silmarillion keeps its original bytes in `Before Silmarillion 2.json` alongside the draft, accessible from **File → Open Pre-Upgrade Session**. The introductory piece does not overwrite the last session simply by opening.

**Catch** uses a rolling in-memory history. Choose 1, 2, 4, 8 or 16 recent bars in Takes. The saved audio includes the ending since the last downbeat. **Recent audio** keeps up to ten seconds for free playing. Explicit catches stay in `~/Music/Silmarillion/Takes` as stereo WAV, multitrack MIDI and event metadata. Press Show files to find them. Files dragged out of the app have durable copies in `~/Music/Silmarillion/Clips`.

Drag on a take to select bars. Option-drag to trim freely. Double-click to reset. Listen loops your selection. **Keep cut** saves it separately. **Sample on pad** turns the sound into an instrument. **Print to section** rebuilds up to four bars of pad hits using the current kit and timing grid. Close hits can become rolls. Use the WAV to keep the exact performance, including chords, held repeats and the effects.

**Export** renders a section, a loop of a specified length or the entire chain to a new folder. **⌘E** exports the current section. **⇧⌘E** exports the chain starting at its first entry.

- `Mix.wav` is a 48 kHz stereo float loop. The tail wraps into the beginning.
- `01 Q.wav` through `04 R.wav` plus `05 Return.wav` reconstruct the mix at unity. Return includes shared effects and the difference from master processing. Start them together and leave Mix muted.
- `Notes.mid` contains the performed triggers and chord tones with their actual timing. Percussion uses General MIDI drum notes on channel 10. Held notes use performed gate times. One-shot lengths approximate the envelopes.
- `Sketch.json` is an editable source copy. Use Catch for live gestures, soloing and keyboard performances.

## Verify the build

The six original grain sources are in `Materials/Reels.pcm`. Only the optional generator `Materials/make.py` needs NumPy and SciPy to recreate them.

```sh
app=build/Silmarillion.app/Contents/MacOS/Silmarillion
"$app" --test
"$app" --preview
"$app" --layout-test
"$app" --live-test
./Tests/stress.sh
```

Run the preview and layout checks from a graphical Mac login. They exercise AppKit controls and input handlers at 15 window sizes. The live test runs the real output device with just this app’s mixer muted. The C stress suite uses address and undefined-behaviour sanitizers.

```sh
./Tests/bank.sh
./Tests/render.sh
python3 Tests/check_exports.py
```

The bank script renders each sound into `build/Sounds`. The render script creates example exports under `build/Studies`. The independent Python reader checks the WAVs, stem sum, MIDI note pairing and lengths.

## Render the demos

To rebuild the course, see [Recording and narration](Video/Course/README.md). To rebuild just the player from the published videos, see [Studio](studio/README.md).

The walkthroughs render the instrument’s interface and audio offscreen in a graphical Mac login. They never capture your desktop. Video rendering requires FFmpeg with libx264.

| Command | Output | Performance |
| --- | --- | --- |
| `./Tests/walkthrough.sh --inlet` | `build/Inlet.mp4` | Warm up on Blue hour, then play Inlet with Chain, Blend and Link. |
| `./Tests/walkthrough.sh --sounds` | `build/Soundcheck.mp4` | Build Jetty from a blank sketch. |
| `./Tests/walkthrough.sh` | `build/Walkthrough.mp4` | Capture a break, slice it and play it back. |

For just the stereo performance, run `./Tests/walkthrough.sh --inlet --audio-only`. It writes `build/Inlet/Performance.wav` without FFmpeg. Generated files stay under `build/` and are ignored by Git.

Inspired by the physical interaction in [@measure_plan’s MacBook clip](https://x.com/measure_plan/status/2134019220333535588).

## License

[MIT](LICENSE)
