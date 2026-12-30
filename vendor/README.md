# Shared updater

The code in these two Blood packages is copied unchanged from the Mac client in WLKR.SI Release v0.0.1, commit `d02918f785f5494c0ecb58ffad747171c15ed709`.

- `release` downloads, checks, stages and exchanges a signed app. It is [Hex's Release v1 library](release/ORIGIN.md) under the MIT license, with the [Spaceman notice](release/LICENSE.spaceman).
- `updates` holds the studio app identities, the feed rules and the words on the update controls. It is MIT licensed.

Copy both folders again to update them. Keep Shatter's own rules in `engine/update.blood` and `cli/update.blood`.
