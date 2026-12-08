# Telegram Emergency Concept

An independent iOS prototype. In an emergency, choose whom to alert and share a location. The sender sees a focused chat list with only the alerted contacts. A recipient can reply and open directions from the location card.

## Run locally

Requires Xcode 26.3 with the iOS 26 simulator runtime and Metal Toolchain. Open `HelpConcept.xcodeproj`, select the **HelpConcept** scheme and an iPhone simulator, then press Run. No Telegram account, API key, or Apple Developer team is needed for the simulator.

1. In the **Emergency alert**, choose contacts with **Add People** and tap **Send Now**. The conversation list switches to Emergency Mode.
2. On the same simulator, switch to the recipient after sending:
   ```sh
   xcrun simctl openurl booted 'tghelpdemo://account/sasha'
   ```
   Tap **Open** if iOS asks to open Telegram Concept. Then open Michael's chat, type a reply, and tap **Get Directions** on the location card. If the simulator can't open Maps, the demo keeps the card available.
3. Switch back with `xcrun simctl openurl booted 'tghelpdemo://account/michael'`. Use the exit control to return to the ordinary chat list.

Add `--fresh-demo` under **Product → Scheme → Edit Scheme → Run → Arguments** for a clean run. Omit it when you want to keep simulated conversations between runs. On a clean launch you can also pass `--waiting-for-event` to start in ordinary chats, then open `tghelpdemo://emergency` to trigger the demo alert.

## What this demo does not do

The alert, accounts, delivery, and conversations are simulated on one device. The map uses a fixed public demo location. There is no live-location sharing, no Telegram backend or emergency-service dispatch, and no integration with device crash detection. The public demo uses generic avatars. This is a standalone SwiftUI prototype, not a patch for the official Telegram client.

## Source and credits

- `Sources/` contains the SwiftUI/UIKit prototype and asset catalog. The Xcode project builds the local Swift package in `Vendor/`.
- UI assets and interaction references are adapted from [Telegram iOS at revision 4334a025](https://github.com/TelegramMessenger/Telegram-iOS/tree/4334a025cfdfcbf10ed5d98d5f07914797e7c19f). The chat bubble geometry comes from `ChatMessageBubbleImages.swift`, the map preview projection from `MapResources.swift`, and the navigation and card/button behavior from the corresponding Telegram iOS components. See [NOTICE.md](NOTICE.md).
- The exit transition uses [DistortionWavesKit](https://libraries.dev/waves); its MIT notice is preserved in [Vendor/DistortionWavesKit/LICENSE](Vendor/DistortionWavesKit/LICENSE).
- The prototype is distributed under GPL-2.0-or-later; see [COPYING](COPYING). Telegram is not affiliated with this project.
