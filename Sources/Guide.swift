import AppKit

extension Surface {
    func hint() -> String {
        if let browser {return browser.phrases ? "Density changes the number of hits. Variation keeps the first onset. Both are reversible.":"Use the arrows to audition. O switches to the original sound. Return keeps the change."}
        if let source=routing { return routeHint(source) }
        if let picker {
            if picker.anchor.action == .derive {return "Replace the next section with a variation. Esc cancels. ⌘Z undoes the change."}
            return "Type to find an item. Use ↑ and ↓ to move, Return to choose or Esc to cancel."
        }
        if track {
            let how=["X  "+m.mapping(selected)[0].name+"    Y  "+m.mapping(selected)[1].name,
                     "Slide across a pad for notes, up for a harder strike",
                     "Anchor one pad, move a second finger up to borrow its rhythm",
                     "Slide toward "+sections[m.blendSection]+"   ·   Down thins, up adds repeats"][m.mode(selected)]
            return how+"     ·     V keeps a hold     ·     Esc exits"
        }
        switch hover {
        case .number,.delay,.bpm,.tune,.seed:return "Drag vertically to change the value. Click the top or bottom half for ±1."
        case .rule,.source:return "Choose a source to link rows. None disconnects it. + delays the reply."
        case .section:return "1–4 select a section. During play it starts on the next bar."
        case .chain:return "Play the order in Form. Short rhythms keep their phase."
        case .derive:return "Replace the next section with a variation. ⌘Z undoes it."
        case .step(let i,let n):
            if n>=m.lanes[i].length {return "Click beyond the end to extend this row through step "+String(n+1)+"."}
            return "Drag to paint or erase. Option-drag for accents. Notes and Shape edit each hit."
        case .pad(let i):
            return ["Hold to reshape the row. V keeps it. Record writes only the steps you cross.",
                    "Drag sideways to play different notes or slices. Move up for tone and velocity.",
                    "Hold another pad key and drag here. Height borrows hits, distance shifts them.",
                "Slide across to borrow the next section. Move down to thin it or up to fill."][m.mode(i)]
        case .playSlot:return "Listen and select this slot. The controls below change only this sound."
        case .slot:return "Replace a single sound. Keep its notes, level, tuning and pan."
        case .kitTrim:return "Drag vertically. Tune is in semitones. Set Level to 0 to mute this key."
        case .instrument:return "Browse sounds and kits. Press I to listen in the pattern, Esc to return."
        case .sustain:return "Drag right to hold this note. Use Shape → Gate for lengths beyond the page."
        case .style:return m.lanes[selected].design.play.help
        case .routeMode,.routeInput:return m.lanes[selected].route.mode.help
        case .interval:return "Voice each note in the current scale. A chord drawn in Notes takes priority."
        case .material:return "Blend in tiny fragments of an original sound. Scan moves through the recording."
        case .engine:return "Change the generator and keep the current play style, layer and routing."
        case .padSelect:return "Select this pad without playing a sound."
        case .focus:return "Tab switches between editing and full-size performance pads."
        case .mode:return "Set how this pad plays. Option-click sets every pad. L toggles Link for all four."
        case .mute:return "Mute a row. Its steps still cue the others. Option-click for solo."
        case .select:return "Click to edit. Drag onto a row to connect it. Repeat to disconnect."
        case .note,.keyTarget:return "N switches the keyboard between the resonator and the selected pad."
        case .axis:return "Map this pad. Option-click to apply the pair to every rhythm pad."
        case .cycle,.reroll:return "Repeat seeded variations over a phrase or let them evolve. Reroll changes the seed."
        case .pin:return "Keep this row unchanged by Derive and immune to Scatter."
        case .pitch:
            if m.lanes[selected].patch.kit != nil {return "Click to layer up to four sounds. Option-drag to erase whole steps."}
            return m.lanes[selected].isNative ? "⌘-click adds a pitch. Drag the right edge of a note to change its length.":"Drag a melody. Option-drag to erase notes."
        case .shape:
            return parameter == .condition ? "All, odd cycles, even cycles or every fourth. Option-drag clears the rule." :
                "Draw "+parameter.name.lowercased()+" across hits. Option-drag restores the default."
        case .degreeShift:return "Shift this section by scale degrees. Sample slices stay in place."
        case .order:return "Click an entry to replace or remove it. Chain follows this order."
        case .take,.takeLength:return "C saves recent sound and notes, including the current ending."
        case .trimTake:return "Drag to choose bars. Option-drag for free trim. Double-click to reset."
        case .takeAudio,.takeMIDI:return "Drag into a DAW or Finder. Only the selected range will be copied."
        case .putTake:return "Load the stereo take as a sample. Replaces the pad’s shared audio and this row."
        case .printTake:return "Write up to four bars of pad notes to a section. Audio and MIDI stay in Takes."
        case .export:return "Render a mix, stems, MIDI and a portable sketch. Use Catch for live playing."
        case .slices:return "Chop replaces the row with 16 timed slices. Faster playback raises the pitch."
        case .trim:return "Drag the blue handles to trim the sound without changing the audio file."
        case .design:return "Drag to adjust. Hold Option while dragging for finer changes."
        case .slider(let i):
            if i==9 { return "Snap at 100 writes taps on the swung grid. Lower it to keep your timing." }
            if i==10 || i==11 { return "Echo is a dotted eighth. Return controls how long it repeats." }
            if i==3 { return "Vary the hits and recycle collisions. Pin a row to keep its written rhythm." }
            return "Option-drag for finer changes. ⌘Z undoes the entire movement."
        case .follow:return "Follow the active page during playback. [ and ] choose a fixed page."
        case .phrases:return "Listen to a new pattern on this sound. Y opens Phrases, Esc returns to your original."
        case .rowMenu:return "Copy, double, reverse or clear the selected row."
        default:
            switch editor {
            case .steps:return rowKeys ? "Q W E R   pads     /     A – K   play pad     /     I   sounds     /     N   resonator":"Q W E R   strike     /     A – K   tune     /     I   sounds     /     C   catch"
            case .motion:return "Draw changes across rests and held notes. Option-drag to remove points."
            case .design:return "Choose a way to play, shape the source, blend grains or use another pad as input."
            case .notes:return m.lanes[selected].patch.kit != nil ? "Click to add up to four sounds per step. Option-drag to erase.":"⌘-click to build a chord. Drag a note’s right edge to hold it."
            case .shape:return "Draw across existing hits. Rests stay silent. Option-drag resets values."
            case .form:return "Set the order, then turn on Chain to play it."
            case .takes:return "Takes are saved locally in Music / Silmarillion / Takes."
            }
        }
    }
    func drawHelp() {
        targets.removeAll()
        box(bounds,black.alpha(0.32))
        let r=CGRect(x:bounds.midX-357,y:bounds.midY-257,width:714,height:514)
        outline(r,paper,grid,9)
        let x=r.minX+24,y=r.minY
        label("Playing Silmarillion",x,y+31,20,black,true)
        button(CGRect(x:r.maxX-52,y:y+17,width:29,height:28),.help,"×")
        segmented(CGRect(x:x,y:y+59,width:r.width-48,height:32),["Play","Sounds","Write","Phrases","Develop","Keep"],helpPage){.helpPage($0)}
        let pages=[
            [
                ("Space","Start or stop playback. Press 0 to release everything."),
                ("Q W E R","Tap for a hit. Click a pad’s sound name to change its instrument."),
                ("T / Esc","Each trackpad quarter plays one pad. Esc gives the pointer back."),
                ("Rhythm","Hold, then slide up for hits and across for tone. V keeps the row."),
                ("Notes","Slide across one pad to pick notes or slices. Move up for brighter hits."),
                ("L   Link","Hold a pad. Raise a second finger on another pad to borrow the first row."),
                ("B   Blend","Slide across to borrow from another section. Down thins, up fills."),
                ("A – K / N","Play the selected pad. N switches between that pad and the resonator."),
                ("Shift","Repeat a tiny slice. Release to return to the running beat."),
                ("Tab / U","Open Perform. U maps the entire trackpad to one pad. Z mutes. X solos.")
            ],[
                ("I   Sounds","Click a pad name or press I. Try voices with the arrows or keys A – K."),
                ("Compare","Press O to compare. Return applies. Esc cancels. Choose one section or all."),
                ("Kits","A – K plays eight slots on one pad. Design lets you swap individual sounds."),
                ("Design","Change the sound source or how each note begins and ends."),
                ("Hold / Glide","Hold sustains. Glide bends between overlapping notes. Try U and T together."),
                ("Bounce / Swarm","One tap sets off a falling object or a scatter of short strokes."),
                ("Grains","Blend in a source recording. Scan picks where to read. Grain sets the size."),
                ("Routing","Duck or open a pad with another pad. Ring mod multiplies their signals."),
                ("Rewind","Use the playing pad to reveal reversed fragments of its input."),
                ("Save sound","Store a voice or kit in Saved. Your notes and mix stay in this sketch.")
            ],[
                ("Return","Record taps, slides and holds. Press again to finish the take."),
                ("Steps","Drag to paint or erase hits. Option-drag controls accent."),
                ("Numbers","Drag up and down. Hits spreads the notes evenly. Shift rotates the row."),
                ("Pages","Use [ and ] for 16-step pages. A row can have up to 64 steps."),
                ("Notes","Click a pitch to set it. Drag to draw a phrase. Option-drag erases."),
                ("Shape","Draw tone, decay, accent, timing, chance or repeat count per step."),
                ("Cycle","Choose all, odd, even or every fourth pass through the row."),
                ("Groove","Swing delays alternate steps. Lower Snap to retain your timing."),
                ("Samples","Drop a short sound onto a pad. Drag the blue edges to trim it."),
                ("Slices","Split a sample into pieces and play them from Notes. The clip is shared.")
            ],[
                ("Y   Phrases","Try a different line on the selected pad. It plays in the current scale."),
                ("Density","Thin the line or fill the gaps. The opening note stays in place."),
                ("Variation","Change the inner pitches, timing and accents. Slide back to undo it."),
                ("Save original","Keep your own row as a phrase. It travels without the sound or routing."),
                ("Chords","⌘-click to add up to four pitches. Written chords replace the voicing."),
                ("Kit notes","Click several slots in one column to layer hits. Option erases a step."),
                ("Gate","Drag the end of a note. Shape → Gate reaches 64 sixteenths."),
                ("Motion","Draw on rests too. Tone, colour, level and pan move between points."),
                ("Erase","Option-drag removes points. Clear resets only the selected curve."),
                ("Blank sketch","The top menu can clear all notes while carrying over your four sounds.")
            ],[
                ("1 – 4","Launch a section at the next bar. Set its duration in Form."),
                ("Derive","Copy or transform the current section into the next slot. ⌘Z undoes it."),
                ("Form","Add sections to an order. Turn Chain on to hear the whole phrase."),
                ("Link rows","Drag one row name onto another. Repeat the drag to disconnect."),
                ("Answer","Add quiet notes where the source plays. A blue dot marks a reply."),
                ("Avoid / Accent","Skip or emphasize a source collision. Adjust the delay in sixteenths."),
                ("Pin","Keep a row steady through Scatter and Derive."),
                ("Scatter","Reuse fragments and vary hits. Set a repeat period and seed in Groove."),
                ("Reroll","Change the variation without touching your notes. Undo to return."),
                ("Key","Transpose the sketch beside the keyboard. Sound tunes one row.")
            ],[
                ("C   Catch","Keep recent bars and the live ending. Playback continues."),
                ("Recent audio","Keep the most recent ten seconds, including free playing."),
                ("Files","WAV and MIDI are saved in Music / Silmarillion / Takes."),
                ("Print","Write recent pad notes to a section. Close hits become repeats."),
                ("Sample on pad","Reuse the actual sound as a new instrument. The limit is 30 seconds."),
                ("⌘S / ⌘O","Save or load all four sections, settings and embedded samples."),
                ("⌘Z / ⇧⌘Z","Undo or redo edits. A copy of the last session reopens on launch."),
                ("Export","Render a section or the chain into a new folder at the project tempo."),
                ("Stems","Use the four pad files plus Return at unity, or just use Mix.wav."),
                ("Live sound","For gestures, held chords and Shift repeats, use Catch.")
            ]
        ]
        for (n,row) in pages[helpPage].enumerated() {
            let mid=y+119+Double(n)*39
            label(row.0,x,mid,13,accent,true)
            label(row.1,x+135,mid,13)
        }
    }
}
