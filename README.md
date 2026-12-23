<p align="center">
  <img src="docs/icon.png" width="200" alt="CRT Screen icon: a tube TV showing a snowy night">
</p>

# CRT Screen

[![CI](https://github.com/exingous/crt-tv-screen/actions/workflows/ci.yml/badge.svg)](https://github.com/exingous/crt-tv-screen/actions/workflows/ci.yml)

Use an old tube TV as a second screen for your Mac.

A cheap HDMI to composite converter gets a picture onto a CRT, but not a usable
desktop. The menu bar disappears behind the bezel, everything is squeezed
because the Mac thinks the TV is widescreen, and thin lines flicker. CRT Screen
is a small menu bar app that fixes this:

- **Real 4:3 desktop** at 640 × 480, 800 × 600 or 1024 × 768.
- **Overscan correction** with a separate adjustment for each edge.
- **Flicker reduction** for interlaced video.
- **Sensible signal**: the video format closest to the TV's own, out of those
  that the converter and macOS both accept.
- **Burn-in protection**: the picture drifts by a few pixels, still areas dim
  slowly, and a snowy winter scene takes over when nothing moves for a while.
- **Sound on the TV**, switched back when you stop.
- **Automatic start** when the TV is plugged in again.

## What you need

- A Mac with macOS 14 or later.
- An **HDMI to AV** converter. AV to HDMI converters look the same but work in
  the opposite direction.
- A TV with a composite (yellow, white, red) input.

## Connecting the TV

1. Connect the Mac to the converter with an HDMI cable. Macs without an HDMI
   port need a USB-C to HDMI adapter in between.
2. Power the converter over USB. Most do not work from HDMI power alone.
3. Plug the yellow, white and red connectors into the TV's video input.
4. If the converter has an NTSC/PAL switch, set it to your region's standard.
5. Turn the TV on and select the video input, usually with the TV/VIDEO button.

## Installing

Build the app from source. The Xcode Command Line Tools are enough
(`xcode-select --install`).

```sh
git clone https://github.com/exingous/crt-tv-screen.git
cd crt-tv-screen
scripts/build-app.sh
cp -R "build/CRT Screen.app" /Applications/
open "/Applications/CRT Screen.app"
```

## Using it

1. Click the TV icon in the menu bar and turn on **Use TV as Second Screen**.
2. Allow screen recording when macOS asks, then reopen the app. The permission
   is needed to copy the TV's desktop to the TV. The app never captures your
   other screens, and nothing is saved or sent anywhere.
3. Choose **Calibrate…** and move each edge until the white frame just fits on
   the screen.

The desktop can be positioned in System Settings › Displays, where it appears as
"CRT Screen". The converter's own display is parked at a corner of the
arrangement and should be left there.

Text is easiest to read at 640 × 480. Composite video cannot carry much more
detail than that, so the larger sizes suit video and games better than reading.

## Protecting the tube

![The winter scene: snow falling over pine trees under northern lights](docs/winter-scene.png)

A bright image that stays in one place wears a tube unevenly and leaves a
permanent ghost. CRT Screen works against this in four ways:

- The whole picture moves by up to 0.4 % every 30 seconds.
- Bright areas that stay the same for two minutes while the rest moves, such as a
  logo over a video, slowly dim to about half their light. They come back when
  they change or when you move the pointer on the TV. Turn this off with **Dim
  Still Areas** in the menu.
- After five minutes without a noticeable change on the TV, a dark, constantly
  moving winter scene replaces the desktop. Playing videos keeps it away. Change
  the delay in the menu, or choose **Show Winter Scene Now**. Move the pointer
  onto the TV to get the desktop back.
- After 20 minutes the scene fades to black.

These measures lower the risk but cannot remove it. Keep the TV's contrast and
brightness moderate, prefer a dark wallpaper, hide the menu bar and Dock on the
TV, and turn the TV off when you are not using it.

## Troubleshooting

**The TV does not appear in the menu.** Check that the converter has USB power
and is an HDMI to AV model. This command lists what the Mac can see:

```sh
"/Applications/CRT Screen.app/Contents/MacOS/CRTScreen" --list-displays
```

**The picture rolls or has no color.** The converter is set to the wrong
standard. Change its NTSC/PAL switch and the **TV Standard** menu.

**The picture is distorted or missing.** Try another mode in the **Signal** menu.

**Permission is requested again after a rebuild.** Builds are signed ad hoc by
default, so macOS sees each one as a new app. Set `CODESIGN_IDENTITY` to a
signing certificate when running `scripts/build-app.sh` to avoid this.

## How it works

The app creates a virtual display with the shape of the tube and captures it with
ScreenCaptureKit. A Metal shader fits each frame into the visible part of the
picture, filters it for interlacing, and draws it on the converter's display.

macOS has no public API for virtual displays, so this relies on the private
`CGVirtualDisplay` classes in CoreGraphics. A future macOS release could change
them. They also rule out distribution on the Mac App Store.

| Path | Contents |
| --- | --- |
| `Sources/VirtualDisplay` | Objective-C wrapper around the private classes |
| `Sources/CRTKit` | Display setup, capture, rendering and sound |
| `Sources/CRTScreen` | Menu bar app |
| `scripts` | App bundle and icon builders |

Run the tests with `swift test`, which requires Xcode.

## License

[MIT](LICENSE)
