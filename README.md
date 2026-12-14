# dice

[![CI](https://github.com/winebarrel/dice/actions/workflows/ci.yml/badge.svg)](https://github.com/winebarrel/dice/actions/workflows/ci.yml)
[![AI Generated](https://img.shields.io/badge/AI%20Generated-Claude-orange?logo=anthropic)](https://claude.com/product/claude-code)

A macOS command-line tool that rolls dice across your desktop and prints the sum.

The dice tumble over whatever is on screen, bounce off the screen edges and settle. When they stop, the window closes and the result goes to stdout. The window ignores clicks, so you can keep working while the dice roll.

## Requirements

macOS 13 or later.

## Installation

Download `dice.zip` from the [Releases](https://github.com/winebarrel/dice/releases) page, unzip it and put `dice` somewhere on your `PATH`. The binary is universal (Apple Silicon and Intel), signed and notarized.

To build from source:

```sh
make release-build
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/dice" /usr/local/bin/
```

## Usage

```
usage: dice [-v] [N]
  N     number of dice (1-10, default 1)
  -v    print each face as well as the sum
```

```sh
$ dice 3
11
$ dice -v 3
2 4 5 = 11
```

## Development

```sh
make build   # debug build
make lint    # swiftlint --strict
```

`make dist` builds a universal release binary, signs it with your Developer ID Application certificate, notarizes it and writes `dist/dice.zip` and `dist/checksum.txt`. Before the first run, store notarization credentials in the keychain:

```sh
xcrun notarytool store-credentials dice
```

Set `CODESIGN_IDENTITY` or `NOTARY_PROFILE` to use a different certificate or profile.

## License

[CC0 1.0](LICENSE)
