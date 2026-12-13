# Liquid buttons on the profile for Telegram iOS

The glass buttons on a profile behave like drops of liquid. Pull one and it stretches after your finger. Bring it close to the
next one, and the two **melt together**. Let go, and they spring apart.

![The message button pulled down over its label, and the music melted into the balance](screenshots/01-liquid-buttons.png)

[Watch the demo](demo.mp4) (23 seconds, no sound).

This is an unofficial change to the open-source [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS)
client. It is not affiliated with Telegram.

## What it does

### 1. Stretching a button

Press a round button and pull. The glass grows a little, stretches after the finger and springs back when you let go.

![The message button stretched down, its label bent behind the glass](screenshots/02-stretch.png)

- A button pulled over its own label bends the letters behind the glass.
- A pull only plays with the glass: letting go doesn't open the chat or start a call. A tap still does.
- Hold a button still to open its menu, as before.

### 2. Melting into a neighbour

Pull a button towards the one next to it. The gap closes, a neck forms between them, and they become one piece of glass.

![The more button melted into mute](screenshots/03-melt.png)

### 3. Music and balance

The music pill and the balance belong to the same family, so they melt into each other too.

![The music pill melted into the balance](screenshots/04-music-and-balance.png)

### 4. The drag stays with the button

Pulling a button no longer scrolls the page, and pulling the balance no longer spins the gifts around the avatar.

![The balance pulled to the left while the gifts keep their own pace](screenshots/05-drops-stay.png)

There is one smaller change: while you edit a profile, the page has the standard background instead of the profile's colours.

## Where to find it

The buttons are part of Telegram's new profile design, which is off by default. Tap the Settings tab ten times quickly to open
the debug menu, then turn on **Profile v2**.

## How it works

### What was already there

The new profile, the gifts in orbit and the glass itself are Telegram's. The stretch is Apple's interactive Liquid Glass, which
the music and the balance already used. This change brings it to the round buttons and makes all of them melt together.

### The melting

- iOS joins glass shapes only inside one `UIGlassContainerEffect`. The profile's buttons fade and scale one by one, so each needs a
  container of its own.
- When you touch a button, the glass of its neighbours moves into that button's container. It goes back 0.9 seconds after you let
  go, when the spring has settled. The pressed glass never moves, so the touch is not interrupted.
- All the buttons have the same tint. With different tints, a dark patch appears where two of them meet.

### The touches

- While a button holds the finger, the page's scroll, the gifts' spin and the swipe back don't start from it.
- A button's menu opens after a slightly longer hold, which leaves time to start a pull.

## Limitations

- Tested only in the iPhone 18 Pro simulator with iOS 27.2 so far, not on a real iPhone.
- Melting needs the system's Liquid Glass, so iOS 26 or later. On older versions the buttons don't melt together.
- iOS decides how far the glass stretches, so a long pull moves a button only a little.

## Applying the change

`changes.patch` is the difference from the official Telegram for iOS 13.5 at commit `4334a025cf`. From a checkout of that commit:

```
git apply --check changes.patch
git apply changes.patch
```

Then build as described in the Telegram for iOS README. The melting is in `GlassMerge.swift` under
`submodules/TelegramUI/Components/GlassBackgroundComponent/Sources/`, and the buttons are in
`submodules/TelegramUI/Components/PeerInfo/ProfileScreen/Sources/`.

The [`src`](src) folder is only for reading the code on GitHub: `GlassMerge.swift`, which the patch adds, and the three files with
the buttons, the balance and the music. Changes to the other files are only in `changes.patch`, so build from the patch.

## Credits

- The original design and the iOS code belong to Telegram. The code here is under [GNU GPL v2 or later](LICENSE), like Telegram
  for iOS. It was written with the help of Claude by Anthropic.
- The phone and the backdrop in the demo come from [Showtime](https://github.com/mishanaer/showtime) by mishanaer. They are not
  covered by this repository's license.
- "Alexander" in the pictures and the demo is not a real account. The profile was made only for the video and is not in
  `changes.patch`.
- The duck sticker, the emoji pattern and the gift artwork belong to Telegram and are not covered by this repository's license.

See also [Telegram Gift Drops](https://github.com/DriedApricots/Telegram-Gift-Drops): the gifts from this profile, on Android.
