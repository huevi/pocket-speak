# Optional menu bar app

Use this mode for Alba, Anna, Marius, George or Vera with a separate menu bar control. For Alba in the macOS voice picker, follow the [system voice setup](../README.md) instead.

## Setup

1. From the repository root, run `./scripts/build.sh`. Move **build/Pocket Speak.app** to **Applications** and open it.
2. Choose **Download** to verify the English model and five voices (about 252 MB total). Files already downloaded for the system voice are reused.
3. Play the sample and click **Continue**. Allow Pocket Speak under **Privacy & Security → Accessibility** so it can read selected text.
4. In **Accessibility → Read & Speak**, turn off or reassign the macOS **Speak selection** shortcut for this mode. Select some text and press **Option–Escape** to start or stop reading.

Use the speech bubble in the menu bar to change voice or speed, stop playback, reopen setup or enable **Open at Login**. To switch back to the system voice, turn off **Open at Login**, quit Pocket Speak and re-enable **Speak selection**.

## Update and test

Quit the app, rebuild it and replace the copy in Applications. If macOS asks for access again, remove the old Accessibility entry and add the updated app.

The following checks exercise interrupted downloads, retry, all five voices and offline playback using a temporary cache.

```sh
assets="$(mktemp -d)"
./scripts/build.sh --check download "$assets"
./scripts/build.sh --check offline "$assets"
```
