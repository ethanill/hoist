# Hoist

🇰🇮 🇧🇹 🇯🇲 🇰🇪 🇵🇹 🇳🇵 🇧🇷 🇸🇨 🇵🇬

The flags of the world and what they mean, for adults and flag fans. Hoist is a SwiftUI app for iPhone and iPad (iOS 17 and later) that works offline, and a website at [hoist.ethanillingworth.com](https://hoist.ethanillingworth.com). Neither uses any third-party code.

- **Flag Index**: 197 flags, each with its history, proportions and the meaning of its parts. Search by country, capital or what is on the flag, such as "bird" or "green star".
- **Globe**: a painted world to spin and zoom, where every country hauls up its own flag.
- **Flaggle**: match names to flags against the clock, on three levels.
- **Orienteering**: put ten flags on a map of neighbouring countries. There are 23 maps.
- **False Flag**: tell 40 pairs of lookalikes apart, against the clock.
- **True Colours**, **Name That Flag** and **New Nation**: colour a flag from memory, work through a pack of cards, and make a new flag from parts of real ones.
- **The Gauntlet**: a hard round of Flaggle, a mystery map and ten False Flags, back to back on ten chances. It opens once you have finished Flaggle on Hard and 12 Orienteering maps.
- **Passport**: 39 stamps to earn from the games.

## Run the app

Open `Hoist.xcodeproj` in Xcode 16 or later and run the `Hoist` scheme. To put it on your own iPhone, choose your team under Signing & Capabilities, and change the bundle identifier if Apple says it is taken.

    xcodebuild test -project Hoist.xcodeproj -scheme Hoist -destination 'platform=iOS Simulator,name=iPhone 17 Pro'

Launch arguments open a screen directly: `-tab orienteering`, `-open ke` for a flag, `-open globe`. To keep the code laid out alike, run `xcrun swift-format format -ipr Hoist HoistTests Tools`.

## Run the website

`web` is plain HTML, CSS and JavaScript. Building it needs a Mac with Xcode, because the app's own Swift code supplies the answers that the tests check it against.

    Tools/build_web.sh                          # builds it into build/web
    node --test web/test                        # checks that it agrees with the app
    python3 -m http.server 4173 -d build/web    # shows it at http://localhost:4173
    Tools/publish_web.sh                        # builds, tests and puts it live, once all is committed

The rules and the painting are written twice, in Swift under `Hoist` and in JavaScript under `web/js`, so change both. A new script needs only to be imported: the build adds it to what is loaded first and kept for use offline.

The live site is served from `ethanill/hoist-web`, which holds only the built files. `moved` is the page at the old address, `flags.ethanillingworth.com`, which sends visitors on.

## Change the content

`FlagData` is generated. Edit the files in `Tools`, then run the script for them.

| To change | Edit | Then run |
| --- | --- | --- |
| Histories, meanings, search words, populations | `content`, `search`, `populations.txt` | `Tools/build_art.sh path/to/country-flags/svg` |
| The About page and each flag's sources | `sources.txt` | the same, or `Tools/build_sources.py` on its own |
| Orienteering's maps | `regions.txt` | `Tools/build_regions.sh path/to/ne_50m_admin_0_countries` |
| Coasts and borders | `natural_earth.swift` | `Tools/build_map.sh` and `Tools/build_regions.sh`, each with that path, then `Tools/build_globe.sh` |
| A flag or figure on the globe | `globe/places.txt` | `Tools/build_globe.sh` |
| The patches, and the beast at The Gauntlet | `make_patches.swift` | `Tools/make_patches.sh` |
| The website's Bodoni, for devices without Apple's | `make_font.py` | `python3 Tools/make_font.py path/to/BodoniModa.ttf` |

The flags are the SVG files in [hampusborgos/country-flags](https://github.com/hampusborgos/country-flags), with three newer designs in `Tools/patches`. The maps are `ne_50m_admin_0_countries` from [Natural Earth](https://www.naturalearthdata.com). The font is cut from [Bodoni Moda](https://github.com/google/fonts/tree/main/ofl/bodonimoda), under the [Open Font License](web/fonts/OFL.txt). Download any of them before running its script. Each script says more at the top.

## Good to know

- No flag expert has reviewed the text. The About page says how it was checked and lists the sources.
- Four games keep older names in code and links: `learn` is True Colours, `cards` is Name That Flag, `pairs` is False Flag and `generator` is New Nation.
