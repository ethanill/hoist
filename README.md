# Hoist

An iOS app about the flags of the world, for adults and flag fans. SwiftUI, iOS 17 and later, iPhone and iPad. It works offline and has no third-party code.

- **Flags**: 197 flags from A to Z, with a continent filter. Search by country, capital or what is on the flag: bird, green star, red white blue. Each has its date of adoption, official proportions, history and the meaning of its parts. Tap a part to pick it out on the flag. Tap the flag to zoom in. At the foot of the page is the way to see where the country is on the globe.
- **Globe**: a figure for each country hauls its flag up a pole, all round a painted world. It opens the app, then settles into the corner of the index, where a tap brings it back to spin, zoom and pick a flag from. From a flag's own page, that country raises its flag just as in the opening, and the globe stays with it.
- **Games**: the way in to the six games below and the passport. Flaggle and Orienteering lead as equals, with panels, titles and patches of one size, and the other four are smaller. Each game has a panel with its embroidered patch, and your best times, today's flag or the last flag you made. The passport lies under them as what it is, a navy cover with a page past its edge that shows the top prize once you have won it, and the latest stamps.
- **Flaggle**: flags in a scrolling column, and beside it every name at once, from A to Z. On the web, a wide window has room for every flag at once, with the names below. Drag each name to its flag, or tap one and then the other. The levels go by population: easy has 10 flags from the more populous half of all countries, medium has 25 spread across the most populous three quarters, and hard has 25 from the 50 least populous. The score is your time plus ten seconds for each mistake. Each level shows your best time, and once you have finished it without a mistake, even if that was not your best time, a ribbon that says so is sewn across its patch. The results page puts the flags you mixed up first and together, each with what you said, that country's flag and, for a pair that is easy to confuse, how to tell them apart. Those you never reached come next, then those you got right. Any of them opens its own page. A counter shows how many more mistakes you can make. The last one ends the round without a score: 5 on easy, 10 on the others.
- **Orienteering**: a map of neighbouring countries and ten of their flags. Drag each flag to its country, or tap one and then the other. Right, and it stands there on its pole with the country's name. Wrong, and it goes back, without saying which country that was. There are 23 maps, which between them have all 197 countries, and those with more than ten deal a different ten each time. The smallest countries have a dashed ring to aim for, and one too large for the map ends in a dashed line. The score is as in Flaggle, and the fifth mistake ends the round. The results page is the same as Flaggle's, with the finished map below the mistakes and a cross by each of them. Each map keeps its best time, and a ribbon for a round without a mistake. Finishing a map stamps the passport with its best time.
- **True Colours**: colour flags from memory. There is a flag for every day, and a surprise one whenever you like.
- **Name That Flag**: a pack of cards. Say whose flag it is, turn the card, and the ones you miss come back.
- **False Flag**: pairs that are easy to mix up. Pick the right one of the two, and see how to tell them apart.
- **New Nation**: shuffles the layouts, colours and emblems of real flags into new ones. Lock the parts you like, save designs, share them as pictures.
- **Passport**: opens like a book of six pages, with 38 stamps to collect. Its pages turn about the fold: swipe, or tap an arrow. A phone shows one page at a time, and it opens at the first page with a new stamp. Flaggle faces Orienteering when it opens. The Flaggle page has your best time and its date for each level, stamped again whenever you beat it and shown with the results of that round, plus stamps for no mistakes, an easy round under a minute, and finishing with one chance left. The largest is the top prize, a gold rosette for finishing Flaggle on Hard at all. Orienteering has four pages: a stamp for each of the 23 maps with your best time and its date, one for finishing any map without a mistake, and one for finishing them all. The last page is for the other games. A stamp not earned yet is a dashed outline, and tapping any stamp says how it is earned. Anything done before there was a stamp for it is stamped without a date.
- **About**: who built it, how the text was checked, and the sources read for each flag.

"Hoist" is the edge of a flag nearest the pole.

## The painted flags

Moving forward in the app is painted: a brush crosses the page leaving a flag in ink and wash, and the wind carries it off to show the next page. Painted flags also flap at the head of some pages, though not the index, which is only the search box and the flags. They are drawn live in Metal from the same artwork as everything else, so every flag and every generated design has one.

- They are only ever transitions, page headers and the globe. Wherever a flag is there to be learned, matched or looked at closely, it is the plain, accurate one.
- They never give away an answer. Going to colour a flag from memory shows blank cloth, and the flag of the day is never picked at random.
- Going back is not painted, except from the passport, and neither is a move made straight after another. Nothing blocks a tap while paint is moving, and a Flaggle clock starts once the board can be seen.
- Touching the flag at the head of Games or About lets it go and paints another. That is a small secret: nothing on the page points to it.
- With Reduce Motion on, pages change the ordinary way and header flags are still.

`Passage.turn` paints a move to another page. `PaintedFlag` is the view for a header.

## The opening and the globe

One figure raises the flag of Kiribati, one of the first countries to see each new day, on a long brushed line. The line bends into the edge of the world and everyone else is there, hauling. "Hoist" is set below the globe, clear of every flag, and then the globe flies to the corner of the index.

- The website plays it in full whenever it is opened, once for each tab. The app plays it in full once, and after that for about two seconds: the finished globe and the name, then the index. A tap skips it. With Reduce Motion on it is one still picture, the first time only, and with VoiceOver on it does not play.
- "See it on the globe", on a flag's page, plays it again with that country's figure and flag. Its neighbours wait until there is room for them, there is no name below, and in place of flying to the corner the globe moves in to the country. A touch goes on to the whole world, and another to the country. Going back returns to the flag's page. With Reduce Motion or VoiceOver on it goes straight there.
- From far off, a quarter of the figures step aside so that the flags can be made out. All 197 are there once you zoom in.
- With VoiceOver, swipe up or down to go from flag to flag. In a browser, the arrow keys turn the globe, plus and minus zoom, and Enter picks the flag in the middle.
- A browser without WebGL 2 goes straight to the index and does without the globe.

- The land is an even wash with an inked coast and the sea is mostly bare paper. Faint borders come up as you zoom in. Each figure moves to the middle of its country, and in crowded places it is only as large as there is room for. The smallest countries are drawn larger than life so that they can be seen.

The coasts, the borders and the middle of each country come from Natural Earth's public-domain 1:50m map. It draws who holds the land. `Tools/natural_earth.swift` changes Crimea, Northern Cyprus, Somaliland and Western Sahara to follow the United Nations, as the list of countries does. Western Sahara has a border and no flag, as it is not one of the 197. To make the map again, unpack `ne_50m_admin_0_countries.zip` from naturalearthdata.com and run `Tools/build_map.sh` with the path to it, then `Tools/build_globe.sh`.

The maps in Orienteering come from the same file. `Tools/regions.txt` has a line for each: its name, the part of the world it shows, the countries in it, and where a flag stands if the middle of the country will not do. After changing it, run `Tools/build_regions.sh` with the same path to draw `FlagData/maps` again. It stops if a country is on no map. `Hoist/Model/Chart.swift` and `web/js/chart.js` work out which country is being pointed at and where the names go. They are twins, and the web tests compare them.

`Tools/globe/places.txt` says where each figure stands and the inks it is painted in. After changing it, a flag or the figure, run `Tools/build_globe.sh` to paint `FlagData/globe` again. `Hoist/Painting/World*.swift` and `web/js/world.js` are twins, so change them together.

## Run it

Open `Hoist.xcodeproj` in Xcode 16 or later and run the `Hoist` scheme. To run on your own iPhone, add your Apple account in Xcode's settings, choose your team under Signing & Capabilities, and pick the phone as the destination. If Apple says the bundle identifier `com.hoistflags.Hoist` is taken, change it to one of your own.

Tests: `xcodebuild test -project Hoist.xcodeproj -scheme Hoist -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`

Launch arguments open a screen directly, which helps when checking layouts: `-tab flags -open ke`, `-open globe`, `-opening full` (or `brief`, `none`), `-tab flags -search bird`, `-tab about`, `-tab games`, `-tab passport`, `-tab learn -colour ke`, `-tab cards`, `-tab pairs`, `-tab flaggle -play 3` (1 is easy, 3 is hard), `-tab orienteering -route west-africa` (the ids are in `Tools/regions.txt`), `-tab generator`. Code and web addresses keep the names the games started with: `learn` is True Colours, `cards` is Name That Flag, `pairs` is False Flag and `generator` is New Nation. That way old links still work.

## The web version

`web` is the whole app again for a browser, at `hoist.ethanillingworth.com`. It is plain HTML, CSS and JavaScript with no framework, and it uses the same `FlagData` as the iPhone app. The painted flags are drawn in WebGL 2 with the same brush.

    Tools/build_web.sh        # builds the site into build/web
    node --test web/test      # checks that it gives the same answers as the iPhone app
    Tools/publish_web.sh      # builds it, then puts it live through GitHub Pages

To look at it on this Mac, run `python3 -m http.server 4173 -d build/web` and open http://localhost:4173.

- The build compiles the app's own Swift rules and has them answer a set of questions (searches, designs, tap areas, the flag of the day, which stamps are due). The web tests compare the JavaScript with those answers, so the two cannot drift apart unnoticed.
- Progress is kept in the browser, separate from the iPhone app. Safari can clear it after seven days without a visit, unless the site has been added to the Home Screen.
- Added to a Home Screen it opens full screen and downloads every flag, so it works offline. In a browser tab it keeps the flags already looked at.
- Titles use Bodoni 72, which only Apple devices have. Elsewhere they fall back to Bodoni MT, Didot or Georgia.
- `web/CNAME` holds the address for GitHub Pages.
- The menu is a capsule of glass over the page, after the app's Liquid Glass tab bar. `web/js/glass.js` slides its highlight and, in Chrome and Edge, bends what is behind it round the edge. Safari and Firefox cannot do that, so there it is only frosted. It is solid for anyone who has asked for less transparency.
- The site was first at `flags.ethanillingworth.com`. The page in `moved` stays there and sends every link on to the same page at the new address, along with the visitor's saved progress, which a browser would otherwise keep at the old one. `web/js/moved.js` takes it in. GitHub Pages allows one address for each repository, so the site is served from `ethanill/hoist-web`, which holds only the built files, and `Tools/publish_moved.sh` puts the forwarding page on this repository's own `gh-pages` branch.

## Where things are

| Folder | What is in it |
| --- | --- |
| `Hoist/Model` | Countries, the rules of Flaggle and Orienteering, generator, saved progress. No drawing. |
| `Hoist/Rendering` | Draws flags as vectors, picks out parts, handles colouring. |
| `Hoist/Painting` | The painted flags: the brush, the live view, the painted page turn, the opening and the globe. |
| `Hoist/Views` | The screens. |
| `FlagData` | Generated. Artwork, thumbnails, maps and text that ship in the app, and the embroidered patches for the games and Flaggle's levels (`Tools/make_patches.swift`). |
| `web` | The web version: pages, styles, scripts and tests. |
| `moved` | The page at the site's old address. |
| `Tools` | Scripts and source text that generate `FlagData`, and build the web version. |

## Search

`Hoist/Model/FlagSearch.swift` finds flags by what is on them. Plurals, everyday words (gun for rifle, moon for crescent) and small typing mistakes all work, and each result says what matched. A colour belongs to the thing after it, so "green star" finds green stars, not any flag with green and a star. If no flag has that, it shows flags that have both.

- `Tools/search/elements.txt` lists what is on each flag, one line per flag.
- `Tools/search/words.txt` holds the words it uses, their synonyms, and what each is a kind of: an eagle is a bird, and a bird is an animal.

The colours of a whole flag are read from its artwork. The build stops if an entry uses an unknown word or a colour the flag does not have.

## Change the text or the flags

The histories and meanings are plain text in `Tools/content`. The artwork starts from the SVG files in [hampusborgos/country-flags](https://github.com/hampusborgos/country-flags). Download that repository, then:

    Tools/build_art.sh path/to/country-flags/svg

This rebuilds `FlagData` and stops if a meaning points at a colour or shape its flag does not have. `Tools/overrides.json` holds corrections to how a flag is split into parts. `Tools/patches` holds three flags redrawn because the source was out of date: Kyrgyzstan (2023), South Sudan (2023) and North Korea (2026).

`Tools/sources.txt` holds the words of the About page and the sources read for each flag. `Tools/build_art.sh` turns it into `FlagData/sources.json`. When you change a flag's text, add what you read there. To rebuild only that file:

    python3 -I Tools/build_sources.py Tools/sources.txt FlagData/flags.json FlagData/sources.json

`Tools/populations.txt` holds the number of people in each country, from the United Nations' World Population Prospects 2024. Flaggle's levels are made from their order.

## Choices worth knowing

- The list is the 193 members of the United Nations plus Vatican City, Palestine, Kosovo and Taiwan.
- Afghanistan is shown with the black, red and green flag of the republic, not the white flag the Taliban have flown since 2021.
- The rule for each Flaggle level is in `Difficulty.groups`, in `Hoist/Model/FlaggleRound.swift`, with a copy in `web/js/round.js`.
- The passport's stamps, their places on the page and the rule for each are in `Hoist/Model/Stamps.swift`. The web build takes the drawings from there. The rules have a copy in `web/js/stamps.js`.
- Chad and Romania never appear in the same Flaggle round, and nor do Indonesia and Monaco, because their flags cannot be told apart fairly.
- The generator rejects any design that turns out to be a real flag.
- The histories and meanings were checked in December 2026 against Wikipedia and the World Factbook, and against laws, government pages and Flags of the World where those disagreed. No flag expert has reviewed them. Official meanings are given as such, and popular or legendary ones are worded that way.
