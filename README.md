# dice

[![CI](https://github.com/winebarrel/dice/actions/workflows/ci.yml/badge.svg)](https://github.com/winebarrel/dice/actions/workflows/ci.yml)
[![AI Generated](https://img.shields.io/badge/AI%20Generated-Claude-orange?logo=anthropic)](https://claude.com/product/claude-code)

A macOS command-line tool that rolls dice across your desktop and prints the sum.

![demo](https://github.com/user-attachments/assets/826d6ce7-1014-4147-932e-f913e095a0e7)

The dice tumble over whatever is on screen, bounce off the screen edges and settle. When they stop, the window closes and the result goes to stdout. The window ignores clicks, so you can keep working while the dice roll.

## Requirements

macOS 13 or later.

## Installation

Download `dice.zip` from the [Releases](https://github.com/winebarrel/dice/releases) page, unzip it and put `dice` somewhere on your `PATH`. The binary runs on Apple Silicon and is signed and notarized.

To build from source:

```sh
make release-build
cp "$(swift build -c release --arch arm64 --show-bin-path)/dice" /usr/local/bin/
```

## Usage

```
usage: dice [-v] [--faces A,B,C,D,E,F] [N]
  N        number of dice (1-10, default 1)
  -v       print each face as well as the result
  --faces  up to six comma-separated labels for the faces; prints the labels
           of the dice joined from left to right instead of the sum
```

```sh
$ dice 3
11
$ dice -v 3
2 4 5 = 11
```

With `--faces`, the dice show your labels instead of pips, and the labels of the dice are joined from left to right as they lie on screen:

```sh
$ dice --faces あ,い,う,え,お,ん 3
うあん
$ dice -v --faces A,B,C,D,E,F 3
A A D = AAD
```

With fewer than six labels, the remaining faces repeat them. If the labels don't divide evenly into six faces, the ones that get an extra face are picked at random on each run:

```sh
$ dice --faces Yes,No
No
```

A label cannot contain a comma.

## Development

```sh
make build   # debug build
make lint    # swiftlint --strict
```

`make dist` builds a release binary, signs it with your Developer ID Application certificate, notarizes it and writes `dist/dice.zip` and `dist/checksum.txt`. Before the first run, store notarization credentials in the keychain:

```sh
xcrun notarytool store-credentials dice
```

Set `CODESIGN_IDENTITY` or `NOTARY_PROFILE` to use a different certificate or profile.
