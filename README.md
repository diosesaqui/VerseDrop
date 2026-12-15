# Verse Drop

A daily Bible verse puzzle for iOS. Everyone gets the same verse each day, cut into
shuffled word tiles; you rebuild it in as few drops as you can. Endless practice
levels come from the whole King James Bible, and Claude picks themed verse packs.

Spec: "Verse Drop MVP spec" (Claude Doc).

## Layout

| Path | What it is |
| --- | --- |
| `VerseDropCore/` | Swift package with all game rules (puzzle, daily schedule, practice levels, streaks, hints, ad caps, share text, theme pack checks) and the bundled Bible. No UI, fully unit tested. |
| `VerseDrop/` | The SwiftUI app: screens, AdMob, StoreKit 2, PostHog, theme pack client. |
| `worker/` | Cloudflare Worker that asks Claude for themed verse packs and caches them in KV. |
| `tools/` | `build_bible.py` rebuilds the bundled Bible and daily list; `daily_refs.txt` is the daily verse list. |
| `project.yml` | XcodeGen spec for the Xcode project. |

## Scripture text

Verse text only ever comes from `VerseDropCore/Sources/VerseDropCore/Resources/kjv.json`.
It is built from two independent public-domain KJV copies; a verse is playable only when
both copies have the same words (89 of 31,102 verses differ and are never played).
Claude never writes verse text: it returns references and clues, and the app drops any
reference that isn't in the bundled Bible or isn't playable.

To rebuild after editing `tools/daily_refs.txt`:

```
python3 -I tools/build_bible.py path/to/en_kjv.json path/to/KJV.json VerseDropCore/Sources/VerseDropCore/Resources
```

Sources: thiagobodruk/bible `json/en_kjv.json` and scrollmapper/bible_databases `formats/json/KJV.json`.

## Build

```
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # optional locally
xcodegen generate
open VerseDrop.xcodeproj
```

Core tests run headless: `cd VerseDropCore && swift test`.

Xcode Cloud: commit the generated `VerseDrop.xcodeproj`, and set `POSTHOG_API_KEY` and
`VERSE_DROP_API_URL` as workflow environment variables; `ci_scripts/ci_post_clone.sh`
writes `Config/Secrets.xcconfig` from them.

## Ads and purchases

- Daily Drop: never any ads.
- Practice: no interstitials in the first 5 levels ever, then at most one every 3 levels
  with 3 minutes between ads. Rewarded ads for extra hints and streak repair.
  All caps live in `VerseDropCore/Sources/VerseDropCore/AdPolicy.swift`.
- Remove Ads: non-consumable `com.franchiz.versedrop.removeads`.
- The app ships with Google's TEST ad IDs (`VerseDrop/Services/AdsManager.swift`,
  `GADApplicationIdentifier` in `project.yml`). Swap them for real AdMob IDs before release.

## Worker

```
cd worker
npm install
npx wrangler kv namespace create PACKS     # paste the id into wrangler.toml
npx wrangler secret put ANTHROPIC_API_KEY
npx wrangler deploy
```

`GET /v1/pack?theme=peace` returns `{theme, title, items: [{reference, clue}]}`. Only the
themes in `src/index.ts` are accepted, and each is cached per month, so Claude runs about
six times a month in total.
