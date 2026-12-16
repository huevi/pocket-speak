# Pocket Speak

Use **Alba (Pocket TTS)** as an English system voice on your Mac. Select text, press **⌥ Esc** to read it aloud, and press it again to stop. Speech runs offline after setup.

## Install Alba

You need macOS 14 or newer, Apple Silicon or an Intel Mac with AVX2, and Apple’s Command Line Tools. If you haven’t used Git on this Mac, run `xcode-select --install` in Terminal and finish the installation first.

**1. Paste this into Terminal.** If you already have this branch checked out, run just `./install.sh` in the repository.

```sh
git clone --branch system-voice https://github.com/huevi/pocket-speak.git &&
cd pocket-speak &&
./install.sh
```

The installer downloads and verifies about 233 MB, builds **Pocket Voice.app**, installs it in Applications and checks that macOS can see Alba. Keep the app installed. You can close Terminal and leave the app closed.

**2. Choose Alba in System Settings.** Go to **Accessibility → Read & Speak** (called **Spoken Content** on some versions). Turn on **Speak selection**. Open **System voice** and select **English (United States) → Pocket TTS → Alba (Pocket TTS)**. Click **Done** if prompted.

**3. Try it.** In TextEdit, select a sentence and press **Option–Escape**. Click **1×** on the floating controller to change speed. If the controller is hidden, open the info button next to **Speak selection** and set **Show controller** to **Always**.

Already using the original Pocket Speak menu bar app? Quit it and turn off **Open at Login** in its menu first. Both modes use the same shortcut. The [optional menu bar app](docs/menu-bar.md) offers five voices and has separate setup instructions.

## Update or troubleshoot

- **Update** from this folder with `git pull --ff-only && ./install.sh`.
- **Check registration** with `./install.sh --check`. Preview the installed voice with `say -v 'Alba (Pocket TTS)' 'Hello from Alba.'`.
- **Still hearing Apple’s voice?** Confirm the English system voice is Alba. If the preview works, finish any reading and quit **AXVisualSupportAgent** in Activity Monitor. macOS will restart it.
- **Uninstall** by choosing another system voice, then moving **Pocket Voice.app** to the Trash.

See the [system voice guide](SystemVoice/README.md) for storage, privacy, compatibility and tests.

## Credits

[App source](LICENSE) and [Kyutai Pocket TTS](https://github.com/kyutai-labs/pocket-tts) are MIT licensed. The [English model and Alba embedding](https://huggingface.co/kyutai/pocket-tts-without-voice-cloning) are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [Kyutai’s voice credits](https://huggingface.co/kyutai/tts-voices).
