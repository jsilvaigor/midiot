# Check later

Things that are built but have not been confirmed by hand. Remove a line once it is checked.

## MIDI out

No other music app is needed: run `swift Scripts/midi-monitor.swift` and choose "Midiot Monitor" in Settings › MIDI out. It plays what arrives, shows the channel, and marks in orange any key held for five seconds. Its "Send 5,000 notes" button plays into Midiot, for the long run.

- **No crash over time.** With MIDI out on, play a full Practice song and a long Stage layer; the app used to crash after a few thousand notes.
- **Per-cue routing.** Run `python3 Scripts/make-test-play.py`, open the cue "Plays on MIDI out": the keys sound only at the other end on channel 14, and fall back to Midiot's sound when MIDI out is off.
- **"Plays on" tile.** Unlocked, the menu lists Midiot and channels 1 to 16; the tile reads "MIDI out · ch N" when routed and "MIDI out is off" when routed with MIDI out off.
- **To a hardware device.** Choose a synth or interface in Settings › MIDI out and play.
- **Mute toggle.** With "Silence Midiot's own instruments" on, only the other end is heard and the metronome still clicks.
- **No stuck notes.** Switch the destination, or turn MIDI out off, while holding a note.
- **IAC bus.** If one is ever used as the destination, notes do not double or run away.

## iPad and iCloud

The app runs on a real iPad, with the Launchkey, touch and sound checked. Plays sync with the Mac through iCloud; the edge cases below are not confirmed yet.

- **iCloud, conflict.** With the iPad offline, change the same play on both devices, then reconnect: both versions exist, one named after the other device.
- **Stage during sync.** With the stage locked on one device, a change made on the other appears only after unlocking and going back to the list of plays.
