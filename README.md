# mac-trackpad-gestures

Draw a letter on your MacBook trackpad to run a command.
Hold **Option**, draw **T** → Terminal, draw **B** → Safari.

- Reads raw finger positions from Apple's private `MultitouchSupport.framework` (no sudo).
- Recognises shapes with the [$P point-cloud recognizer](https://depts.washington.edu/acelab/proj/dollar/pdollar.html)
  (multi-stroke, any stroke order).
- Trained on **your** handwriting: you draw each letter a few times once.

> Status: early prototype. Written for a MacBook Air M4; not yet verified on a real Mac.
> The private framework's data layout (finger x @ byte 32, y @ 36) comes from community
> reverse engineering and may change between macOS versions.

## Build

```bash
xcode-select --install      # if swiftc is missing
swiftc -O gestured.swift -o gestured
```

## Train

```bash
./gestured train t    # hold Option, draw T, release. Repeat 3–5 times, Ctrl-C
./gestured train b
```

Samples are saved to `~/.config/gestured/templates.json`.

## Run

```bash
./gestured --debug    # shows the match score for each drawing
./gestured
```

## Add a letter

Add it to `actions` in `gestured.swift`, rebuild, then train it:

```swift
"c": ["/usr/bin/open", "-a", "Visual Studio Code"],
```

## Tips

- Slide, don't tap: with tap-to-click on, a tap while holding Option is an Option-click.
- The cursor moves while you draw (harmless).
- Tune `maxScore` (default 3.0) using the scores from `--debug`.
