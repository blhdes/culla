# App Store screenshots: Culla

Seven screens, eight languages, iPhone and iPad: 112 pictures in `store/screenshots/final/`
(out of git, the photos are his). Made on 2026-12-24, checked against 4.0.0 on 2026-12-25.
Uploaded to the 4.0.0 draft that day.

| | Size | |
|---|---|---|
| iPhone | 1206 × 2622 | the size Apple requires. VILLE is live with only this one |
| iPad 13" | 2064 × 2752 | required, because Culla runs on iPad |

No transparency, 1 to 10 per size. From April 2027 Apple also asks for iPhone Duo screenshots,
for apps built with the iOS 27.1 SDK or later. Sizes change: read Apple's
[screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
before each version.

## Making them again

Never the simulator. The robot takes them on the iPhone, with «Culla pruebas» and invented data:

1. `scripts/device-test/device-test.sh shots --go` (or `shots --go es-ES` for one language) → `store/screenshots/raw/`
2. `store/screenshots/compose/compose.sh` (or with languages after it) → `store/screenshots/final/`

The captions, the order and the look are in `store/screenshots/compose/shots.js`.
