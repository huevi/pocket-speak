# Alba system voice details

Start with the [installation steps](../README.md). The installer builds a local, ad-hoc signed macOS speech extension. The system voice and floating speed picker were tested on Apple Silicon with macOS 27. Earlier macOS versions and Intel builds of the extension are unverified.

## Storage and privacy

The installer verifies the engine and model files with SHA-256. It caches the model, tokenizer and Alba embedding in `~/Library/Application Support/Pocket Speak/English Model v4`. The installed app contains its own copy and works offline. It lives in `/Applications` or, if that folder is not writable, `~/Applications`. No login item, background server or Accessibility permission for Pocket Voice is needed.

The speech extension passes each text chunk to the bundled engine as a local process argument. It can be visible to local process inspection tools. The extension deletes each temporary WAV after reading it and logs frame counts and speed without the selected text.

To reclaim space after uninstalling, remove the repository’s `build/` folder and the model cache if you no longer use the menu bar app.

## Build and verify

Run these commands from the repository root. The first builds without registering the extension. The last two check an installed voice.

```sh
./install.sh --build-only
./install.sh --check
python3 Tests/SystemVoiceSmoke.py
```

The test checks the macOS voice registry and renders a WAV file through the named voice. To check the actual shortcut, monitor `/usr/bin/log stream --level info --predicate 'subsystem == "io.github.huevi.pocket-voice"'` for generated frames while reading a selection.

## Lists and paragraphs

Alba phrases each marked item separately. At normal speed the target pause is 440 ms between items, 540 ms around Markdown headings and 640 ms between paragraphs separated by a blank line. Pauses scale with the speed picker and include the model’s own quiet audio.

Common bullet glyphs, Markdown lists, nested items, checkboxes and numbered steps are recognized. Item numbers are spoken. Checkbox marks are silent, so check state is not announced. An unmarked line continues the current item. If an app strips the markers and line breaks, Alba reads the selection as ordinary prose.

Run `swiftc SystemVoice/ReadingLayout.swift Tests/LayoutChecks.swift -o build/layout-checks && build/layout-checks` after building. The installed voice test also measures pauses in three list styles.

## Reading numbers

Alba spells out amounts, decimals, percentages and ordinary counts before synthesis. For example, `$4.20` becomes “four dollars and twenty cents” while `4.20` becomes “four point two zero.” The system voice recognizes $, £, €, and ₹ with a decimal point and optional Western or Indian comma grouping. Dates, versions and other structured identifiers are left to the engine. Within each paragraph or list item, Alba reads the first sentence separately and groups the remaining sentences into requests of up to 400 characters. Longer individual sentences stay intact.

To check the examples, run `swiftc SystemVoice/AlbaAudioUnit.swift SystemVoice/SpeechRate.swift SystemVoice/SpokenNumbers.swift SystemVoice/ReadingLayout.swift Tests/NumberChecks.swift -o build/number-checks && build/number-checks` after building.

## Playback speed

Use the speed button on the floating Speak Selection controller while Alba reads. The extension adjusts each chunk offline with AVAudioUnitTimePitch and passes the original samples through at 1×. On macOS 27, the controller sends SSML percentages that differ from its labels. For example, 175% means 1.25×. The extension maps those exact presets to the matching speeds, so another app sending the same percentages will also get the controller mapping. One rate applies to the whole request.

Run the speed and pitch checks from the checkout with `swiftc SystemVoice/SpeechRate.swift Tests/SpeedChecks.swift -o build/speed-checks && build/speed-checks`. The installed smoke test also checks three rates through `say`.

## Troubleshooting

If a download fails, check the connection to GitHub and Hugging Face and rerun `./install.sh`. The installer reuses verified files. If Alba is missing, quit and reopen System Settings, then run `./install.sh --check`. If that fails, rerun the installer after any active reading finishes.

On macOS 27 the accessibility speech agent can keep using an Apple fallback after the new voice appears in Settings. If the named test passes but Option–Escape produces no Alba frames, finish any current reading, then quit AXVisualSupportAgent in Activity Monitor. It relaunches automatically.

The voice list is static. Avoid forced refreshes during registration. On macOS 27 build 26A428 overlapping loads crashed axassetsd. To uninstall, choose another system voice, move Pocket Voice.app out of Applications to the Trash and allow the voice list to refresh.
