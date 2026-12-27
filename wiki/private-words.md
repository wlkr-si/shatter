# Private words

**Across three sets it had not seen, Shatter covered 57 to 87 in 100 private values by itself: 68 of 120, 133 of 200 and 262 of 300.** On the two sets measured with outlines, 108 of 119 misses and partial covers were outlined for you to check and 11 were not. Check every outline and the whole picture before sharing.

On the builder’s unseen pictures, Shatter covered **67 to 87 in 100 private values** by itself. On the builder’s final set, 3 of 200 values had exposed ink outside every warning box and 24 of 150 clean pictures warned. On an independent set, 8 of 120 values had exposed ink with no warning at that spot and 10 of 80 clean pictures warned. Check every outline and the whole picture before sharing.

The earlier set had 15 groups centered on the automatic patterns and 398 of 420 pictures at 2×. The final set had 20 groups and 70 of 350 pictures at 1×. It gave one-time codes, record IDs, unlabeled random strings and multiword passwords ten pictures each. Only four of those 40 were covered in full. The other 160 had 129 full covers. The two rates describe different mixes of values and layouts. The finder stayed the same for this work.

## Independent check, 2026-12-26

A separate review froze 120 distinct invented values in 12 groups and 80 clean pictures before running Shatter. It used ten layouts with same-line and separate fields, 18–29 pixel type, light and dark panels, wrapping and a quarter turn. On `c23e299`, 68 values were fully covered, 9 partly covered and 43 missed. Four partials and four misses had exposed ink with no overlap from a local warning. The other 44 had warnings over all their exposed ink. Ten clean pictures warned and five received a cover. Neither warning target held on this set.

The silent failures were three partially covered phone extensions, one partially covered reply address, two missed record identifiers, one missed member identifier and one missed verification code. The review kept the warning rules frozen. Compared with `e90f2cf` before #91, the 200 one-picture batch calls returned identical cover counts, refusals and decoded export pixels.

## Pattern classification follow-up, 2026-12-26

In `examples/chat.png`, the street matcher treated a number followed by “close” in the next sentence as an address. Shatter now returns one phone match at `x=446 y=605 w=169 h=30` and leaves the following sentence intact. Text, edit, single Prepare and batch Prepare all find the number when only `phone` is selected.

Against `38d9c4b`, the replay reused one Vision reading per picture across 2,647 inputs from the four earlier sets, the two builder blind sets, the independent review and the chat example. All 15 individual patterns and `private` were run on each reading. There were 22 cases where `private` covered some of a value and the intended pattern found none of it. All 22 now match, and the intended patterns now cover every target pixel that `private` covers on the masked samples. Two earlier third-set pictures grouped under ID were labeled Social Security numbers and were correctly found by `ssn` on both builds.

The comparison painted the exact solid mark rectangles over the source pixels and checked each image pixel by pixel. No previously covered target ink was exposed. There were 37 changes, including 15 with changed pixels. Only two pictures uncovered pixels. These were the text after the phone number in the chat and the public status line after the member identifier in independent sample 025. A few values remain partly visible where Vision missed a fragment or the matcher could not tie a distant fragment to its label. Inspect the export before sharing.

| Set | Picture | Previous → current match kinds | Pixels changed | Target ink added |
| --- | --- | --- | ---: | ---: |
| Second set | `card-09.png` | phone, phone → card | 0 | 0 |
| Second set | `iban-09.png` | phone → iban | 3266 | 500 |
| Third set | `key-04.png` | password → key | 0 | 0 |
| Third set | `key-10.png` | password → key | 0 | 0 |
| Third set | `key-16.png` | password → key | 0 | 0 |
| Third set | `key-22.png` | password → key | 0 | 0 |
| Fourth set | `card-17.png` | phone → card | 0 | 0 |
| Fourth set | `card-18.png` | phone → card | 3210 | 689 |
| Fourth set | `id-01.png` | phone → id | 0 | 0 |
| Fourth set | `id-05.png` | phone → id | 0 | 0 |
| Fourth set | `id-09.png` | phone → id | 0 | 0 |
| Fourth set | `id-13.png` | phone → id | 0 | 0 |
| Fourth set | `id-17.png` | phone → id | 0 | 0 |
| First #91 blind set | `record-2.png` | none → id | 14410 | 2052 |
| First #91 blind set | `record-8.png` | none → id | 12210 | 2189 |
| First #91 blind set | `tax-9.png` | phone → ssn | 0 | 0 |
| Independent #91 set | `021.png` | none → id | 8400 | 1617 |
| Independent #91 set | `022.png` | none → id | 6591 | 1010 |
| Independent #91 set | `023.png` | none → id | 4563 | 685 |
| Independent #91 set | `024.png` | none → id | 8029 | 1485 |
| Independent #91 set | `025.png` | iban → id | 3584 | 0 |
| Independent #91 set | `026.png` | none → id | 7761 | 1464 |
| Independent #91 set | `027.png` | none → id | 2375 | 557 |
| Independent #91 set | `028.png` | none → id | 3456 | 385 |
| Independent #91 set | `029.png` | none → id | 4983 | 872 |
| Independent #91 set | `030.png` | none → id | 7676 | 1454 |
| Independent #91 set | `051.png` | password → key | 0 | 0 |
| Independent #91 set | `052.png` | password → key | 0 | 0 |
| Independent #91 set | `053.png` | password → key | 0 | 0 |
| Independent #91 set | `054.png` | password → key | 0 | 0 |
| Independent #91 set | `055.png` | password → key | 0 | 0 |
| Independent #91 set | `056.png` | password → key | 0 | 0 |
| Independent #91 set | `057.png` | password → key | 0 | 0 |
| Independent #91 set | `058.png` | password → key | 0 | 0 |
| Independent #91 set | `059.png` | password → key | 0 | 0 |
| Independent #91 set | `060.png` | password → key | 0 | 0 |
| Example | `chat.png` | url, email, email, address → url, email, email, phone | 4520 | — |

## Warnings at the exposed words, 2026-12-26

**Build `c23e299` left 3 of 200 values with some exposed ink outside every warning box. 24 of 150 clean pictures raised a warning.** That meets the 2% limit for silent misses (1.5%). The 16% clean warning rate misses both the 10% goal and the 15% fallback. The automatic finder fully covered 133 values, partly covered 12 and missed 55. A warning adds no cover. Check the whole export, even when Shatter gives no warning.

[Issue #91](https://github.com/wlkr-si/shatter/issues/91) changed how Shatter asks for review. The finder still decides which values get automatic covers. [Step through the outlines](../docs/edit.md#private-words) in the editor and press **Redact this place** for a solid mark with its own Undo. For agents, `review` gives rectangles and reasons without quoting the suspect words. A limited reading or an edit that moved the picture calls for a whole-picture check.

| Final blind sample | Full | Partial | Miss | Any exposed ink outside the outlines |
| --- | ---: | ---: | ---: | ---: |
| Ordinary, 120 | 79 | 7 | 34 | 1 |
| Hard, 80 | 54 | 5 | 21 | 2 |
| All, 200 | 133 | 12 | 55 | 3 |

The three failures gave no place warning anywhere. They were a wrapped MAC address, a passport number with a mistyped label and 46 pixels of a partly covered private key block. Tracking numbers accounted for seven of the 24 clean warnings. Separately, the finder covered nine public links and one passcode help message on ten clean pictures.

### What another warning costs

We compared the final rules with narrower and broader choices on the same exported pixels. The narrower choice keeps only the listed reasons. The broader choices add a padded box around each recognized line meeting the digit count, regardless of what the number means.

| Review rule | Values with ink still outside, out of 200 | Clean pictures warned, out of 150 |
| --- | ---: | ---: |
| No outlines | 67 | 0 |
| Fields, unusual values, incomplete keys, unverified numbers and continuations only | 8 | 7 |
| **Frozen rules** | **3** | **24** |
| Frozen plus lines with at least nine digits | 3 | 62 |
| Frozen plus lines with at least six digits | 2 | 89 |
| Frozen plus lines with any digits | 1 | 135 |
| Frozen plus every line | 1 | 150 |

We kept the frozen rules. The narrower choice would have left five more values exposed without a warning. Broadening the rule to lines with six digits would have brought one more exposed value inside the outlines and warned on 65 more clean pictures. Neither alternative met both goals.

### How we measured

We first used the four earlier sets to tune warnings. At the first freeze, `74de6f8`, every exposed pixel on the seven second-set and 38 fourth-set partials and misses fit inside review rectangles. The clean warning counts in order were 2/100, 3/88, 4/130 and 6/120. This was a replay against saved masks and exports, with new readings on the missed or partial pictures and controls.

The **first blind set** at `74de6f8` had 139 full covers, 16 partials and 45 misses. In 24/200 cases some exposed ink fell outside all review boxes. In 22 of those no warning even touched the exposed ink and 19 pictures had no warning anywhere. Of 150 clean pictures, 29 received warnings and 12 received covers. Nine one-time codes and ten record IDs accounted for 19 of the 24 failures. Ordinary file paths accounted for ten clean warnings. Adding every row with at least six digits would have reduced 24 to five at the cost of 97 clean warnings.

For the **second and final freeze** we used field labels and nearby text, preferred a same-row value over the label below, checked continuations and distinguished ordinary paths from paths containing a user name or key. We then drew new pictures with different values, fonts, spacing, colors and surrounding text. No picture or private value was repeated across the two sets. No warning rules changed after that second draw.

Each blind set has ten examples each of 20 value kinds and 15 clean look-alikes. Six in ten are ordinary. The rest have small type, wrapping, faint ink, a slight tilt, cropping, tight spacing or a mistyped label. A single invented value appears in a message, chat, invoice, form, terminal or properties view. We drew the page with and without that value to locate its ink, saved the shuffled order and file hashes, then ran one picture at a time on the signed development app with automatic language selection and 100% text scale.

```sh
tools/dev prepare batch "$picture" --redact private --folder "$new_folder" --json
tools/dev text "$picture" --on-pattern private --json
```

The first command supplied the flattened PNG and review coordinates. A no-match refusal left all the value exposed. The second supplied line boxes for the alternative rules. Starting from the RGB difference mask, ignore pixels already black in the input, subtract pixels black in the output, then subtract the union of place warnings on that picture. A single pixel left counts as a failure. A general reminder, a refusal and a whole-picture warning get no credit. Any warning on a clean picture counts, including a whole-picture warning. We corrected the mask for pre-existing black pixels when bicubic tilt first produced one during the first run. The pictures and order stayed fixed.

The generators for the first and final sets are in `work/91` and `work/91/second`. Copy the scripts and both `freeze` files to a fresh directory, keeping the `second` subdirectory. Run the parent `draw.py` with Pillow first, then `second/draw.py` so it can check the first manifest. From the repository root, run `score.py`, `report.py`, `collect.py` and `curve.py` in order with a new run name. The final manifest SHA-256 starts with `9881fda067a5ecdb`. Real screens can differ from these invented pictures.

## First sight on the fourth set, 2026-12-26

**On these invented pictures at `9cddfbc`, Shatter found 270/300 private values (90.0%) and fully covered 262/300 (87.3%).** It fully covered 165/180 ordinary values (91.7%) and 97/120 hard values (80.8%). **Look at the whole export before sharing.** Check both ends of each cover and read the visible text, even when Shatter gives no warning.

A replay at `d5da31d` returned the same replies and identical decoded export pixels for the entire set.

There were 30 misses, 24 without a specific warning, and eight partial covers, five without a specific warning. The one-picture batch refused all 30 misses and exported all eight partials. Of 120 pictures with nothing private to cover, 23 received a cover and 13 received a warning. Ten of those 23 were public links with ordinary query parameters. The current URL pattern covers web addresses including their queries. Inventory SKUs and empty-field dashes accounted for the other 13.

One invented value per picture was drawn in chat, mail, web dashboards, terminals, code editors, forms, spreadsheets and phone views. 398 of the 420 pictures were 2×. Ordinary pages used 11–18 point type, including multiline PEM blocks and two tokens wrapped by the available width. Hard pages introduced smaller text, low contrast, forced wrapping, label typos, tight spacing, extra columns, small angles or cropping. The files and their shuffled order were frozen before any Shatter read. No earlier generator or pictures were used.

Each table cell gives **ordinary / hard** counts. Each value kind has 12 ordinary and eight hard examples. Each look-alike kind has six ordinary and four hard examples.

| Value | Full | Partial | Miss | Miss with no warning | Partial with no warning | Nearby ink covered |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Address | 9/6 | 0/0 | 3/2 | 3/2 | 0/0 | 0/0 |
| Card | 12/6 | 0/1 | 0/1 | 0/0 | 0/1 | 0/0 |
| Cookie | 12/7 | 0/0 | 0/1 | 0/1 | 0/0 | 0/1 |
| Email | 12/6 | 0/0 | 0/2 | 0/1 | 0/0 | 2/2 |
| IBAN | 12/7 | 0/0 | 0/1 | 0/0 | 0/0 | 0/1 |
| ID and SSN | 8/6 | 0/0 | 4/2 | 3/1 | 0/0 | 0/0 |
| IPv4 | 12/6 | 0/0 | 0/2 | 0/2 | 0/0 | 0/0 |
| IPv6 | 12/7 | 0/0 | 0/1 | 0/1 | 0/0 | 0/0 |
| Key | 12/8 | 0/0 | 0/0 | 0/0 | 0/0 | 0/1 |
| MAC | 9/4 | 0/0 | 3/4 | 3/3 | 0/0 | 0/0 |
| Password | 9/7 | 3/1 | 0/0 | 0/0 | 3/1 | 0/1 |
| PEM | 12/6 | 0/1 | 0/1 | 0/1 | 0/0 | 1/1 |
| Phone | 12/8 | 0/0 | 0/0 | 0/0 | 0/0 | 0/0 |
| Token | 10/7 | 2/0 | 0/1 | 0/1 | 0/0 | 3/2 |
| URL | 12/6 | 0/0 | 0/2 | 0/2 | 0/0 | 0/0 |
| All | 165/97 | 5/3 | 10/20 | 9/15 | 3/2 | 6/9 |

| Look-alike | Wrong covers | Warnings |
| --- | ---: | ---: |
| Build | 0/0 | 1/1 |
| Inventory SKU | 5/3 | 2/1 |
| Date | 0/0 | 0/0 |
| Empty field | 2/3 | 2/1 |
| Hash | 0/0 | 0/1 |
| Dotted release train | 0/0 | 0/0 |
| Order | 0/0 | 1/0 |
| Policy | 0/0 | 0/0 |
| Price | 0/0 | 1/0 |
| Public link | 6/4 | 0/1 |
| Tracking | 0/0 | 0/0 |
| Version | 0/0 | 1/0 |
| All | 13/10 | 8/5 |

The scorer compared each original against the same drawing with the value omitted to locate its exact RGB pixels. A value was found when a cover blacked out any of those pixels and fully covered when all its ink pixels were black. Nearby ink counts pictures where a cover blacked out other glyph pixels drawn at 75% opacity or greater, including labels and prefixes. “No warning” means no specific `warning` in the reply. A general reminder or a no-match refusal is separate.

The eight partials included four passwords with spaces, two wrapped bearer tokens, one wrapped card recognized as a phone number and one PEM whose bottom marker Vision omitted. The partial exports exposed text outside the recognized spans. In the PEM case the two lines of key material were fully covered and part of the footer remained. No crash or exposed glyph within a complete matched span was found in these pictures. A one-picture refusal prevents that export. On a picture with several values, a missed value can remain beside a successful cover.

The offscreen editor reported a match and told me to check the whole picture on the partial password. It reported a match and flagged one place on the PEM. Undo and Redo took the password from one mark to zero and back, and the PEM from three to zero and back. The command skill also calls for inspecting the whole export.

### Repeat the fourth-set measurement

Use `work/72/review/first-sight-9cddfbc` under the wave scratch folder. `manifest.json` has SHA-256 `0d862a1abfb9741e5ac81642c671a2e9a9278f091758b67343c8e2346ad41d12`. It records each original PNG's SHA-256. Keep `pages.noindex` and `oracle.noindex` together. To regenerate, copy `draw.py` into an empty directory and run it there with Pillow 13.0.0 and the system fonts. The scorer uses NumPy 2.5.5 and checks the PNG hashes before sending files.

Set `S` to that evidence folder and `SHATTER_DEV_HOME` to a short private path. From the checkout at the revision to measure, run the commands below. Use a fresh run name for each build. The frozen-set records are in `baseline.noindex/scores.jsonl`, with the corresponding exports in `first.noindex`. The replay is in `candidate.noindex` and the editor proofs are in `proof.noindex`.

```sh
export SHATTER_WINDOW=0 SHATTER_BUILD=dev CARGO_BUILD_JOBS=4
tools/slot tools/dev up --no-keys
tools/dev settings apply '{"text_language":"","text_scale":100,"index_text":false,"copy_after_capture":false,"save_after_capture":false,"toast":false}' --json
nice -n 12 "$S/venv/bin/python" "$S/score.py" RUN
"$S/venv/bin/python" "$S/report.py" RUN
tools/dev down
```

## Earlier measurements

**First run on new pictures at `4c71b0f` — 255/320 fully covered (79.7%).** Shatter missed 60 values entirely and covered only part of five. **55 of those 65 had no warning**, including every partial cover. Five of 130 look-alikes lost ink. Two of 130 pictures without private values triggered a warning. This is the third set, measured before changing the matcher. The result applies only to this generated sample.

**Look at the whole export before sharing.** Check both ends of each cover and read the words that remain. The reader can skip a whole line, and a missing label leaves nothing to warn about. A zero count or no warning cannot establish that the picture is safe.

## Third set

I drew one invented target per picture at 2×, 11 to 18 points, with nearby headings and ordinary text. The 320 positives included 82 code editor views, 74 chat messages, 60 dashboards, 56 terminals and 48 emails. The mix is a judgment about common sharing situations. It includes international phone and bank formats, several street conventions, code assignments, misspelled labels, incorrect check digits, wide gaps and line wraps. The 130 controls included 20 each of releases, dates, orders, hashes and prices plus 30 ordinary phrases about accounts. I used neither earlier generator.

The comparison uses the same shuffled files, original ink masks and settings on both builds. Found means at least one target pixel became solid black in the flattened PNG. Full means every pixel did, including faint edges. Miss means zero. Extra counts pictures with other covered ink at least 85 gray levels away from the background, including separators and authorization schemes. Silent counts misses and partial covers with no `warning`. A general reminder in `advice` does not count as a warning.

### Why the first run failed

I checked the original words and masks against Vision's word boxes and the exported pixels. Each failure is counted once by the first cause that prevented full coverage. A character substitution still counts as a reading if Vision supplied a box.

| Cause | Failed | Without warning |
| --- | ---: | ---: |
| Vision returned no text for the value | 0 | 0 |
| The pattern missed a reading or label | 44 | 38 |
| The join missed a fragment or field association | 21 | 17 |
| The cover was too small for a complete match | 0 | 0 |

Of the 65 failures, 58 stopped the one-picture batch with `not-found`. Seven produced a file, including two where only the label was covered. Six of those seven had no warning. A refusal stops that export, but the same miss beside a successful match can go through. In a separate picture with one email and empty password, IBAN and access token fields, the original reply found the email and gave no warning.

### Tuned result on those same pictures

**320/320 fully covered after tuning.** No missed or partial values remained on this set, so it cannot estimate how often a future miss will trigger a warning. Warnings on pictures with private values rose from 31 to 57. The two warnings on 130 controls (1.5%) were unchanged, on a hash page and a password policy page. No control lost ink after tuning. Separate dry runs on the earlier 100 and 88 look-alikes proposed no covers and returned zero and one warnings respectively. Every earlier set has also been used to improve the matcher. The first set reached 450/450, then the first run on the second set covered just 174/238 (73.1%).

| Kind | Values | Found before | Miss | Full | Extra | Silent | Found tuned | Miss | Full | Extra | Silent |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Address | 24 | 15 | 9 | 15 | 0 | 9 | 24 | 0 | 24 | 0 | 0 |
| Card | 12 | 11 | 1 | 10 | 1 | 1 | 12 | 0 | 12 | 0 | 0 |
| Cookie | 12 | 11 | 1 | 11 | 0 | 1 | 12 | 0 | 12 | 0 | 0 |
| Email | 48 | 46 | 2 | 46 | 1 | 0 | 48 | 0 | 48 | 1 | 0 |
| IBAN | 12 | 11 | 1 | 11 | 0 | 0 | 12 | 0 | 12 | 0 | 0 |
| ID and SSN | 14 | 8 | 6 | 8 | 0 | 6 | 14 | 0 | 14 | 0 | 0 |
| IP | 20 | 20 | 0 | 20 | 0 | 0 | 20 | 0 | 20 | 0 | 0 |
| Key | 24 | 21 | 3 | 20 | 5 | 4 | 24 | 0 | 24 | 2 | 0 |
| MAC | 8 | 7 | 1 | 7 | 0 | 1 | 8 | 0 | 8 | 0 | 0 |
| Password | 36 | 19 | 17 | 19 | 0 | 14 | 36 | 0 | 36 | 0 | 0 |
| PEM | 6 | 6 | 0 | 6 | 0 | 0 | 6 | 0 | 6 | 0 | 0 |
| Phone | 40 | 40 | 0 | 39 | 0 | 1 | 40 | 0 | 40 | 1 | 0 |
| Token | 36 | 21 | 15 | 20 | 5 | 14 | 36 | 0 | 36 | 3 | 0 |
| URL | 28 | 24 | 4 | 23 | 0 | 4 | 28 | 0 | 28 | 4 | 0 |
| All | 320 | 260 | 60 | 255 | 12 | 55 | 320 | 0 | 320 | 11 | 0 |

Five tracking numbers were mistaken for phone numbers before. Version, date, hash, price and ordinary phrase controls had zero wrong covers in both scored runs. The extra ink in 11 tuned pictures was two Bearer prefixes, two key labels, six equals signs and a word merged into an email address by Vision. Cutting a merged box short risks leaving part of the private value visible.

The matcher now recognizes compound field names, assignment signs joined to values, transposed letters in strong labels and more international address and ID forms. It follows plausible continuations back to the left edge of the same line of text. Review boxes flag private labels with no nearby match. A reminder to check the picture appears even when there is no specific warning.

The empty-field picture now produced three review boxes, all assigned to the right picture in a two-file batch. The offscreen editor showed three covers and one review for the mixed picture. Undo removed the three together and Redo restored them. A fourth editor shot returned `not-running` under load and worked on retry. A separate token split after a dot across a wider gap initially had only the first half covered with a warning. The final export covered both halves, reported one token and two review boxes, and kept the following sentence visible. Large gaps, unrelated columns and dropped labels still need inspection.

On the M1 Max with other work running, median chat command time went from 302.16 to 307.55 ms (+1.8%). Median one-file batch time across the full shuffled set went from 186.16 to 193.90 ms (+4.2%). These are end-to-end times including startup, Vision and file access.

### Repeat this review

The private scratch folder for this wave is `work/72/review/third`. The frozen `pages.json` has SHA-256 `ab28b56a394a8fa27c820886b3b8386d07504dc5bf5a885ac8ca29626e683044`. Each row includes the SHA-256 of its source PNG. Keep `pages.noindex` and its masks for both runs. The independent drawing program is `draw.py` in that folder. To regenerate in a separate folder, copy the program there first. It uses Pillow 13.0.0 and the standard Mac fonts. No screen, clipboard or upload is involved.

From the checkout at each revision, set `S` to that scratch folder and use a fresh run name. The recorded runs are `before` and `final`. The scorer uses the development resident, one picture at a time. It times `tools/dev text examples/chat.png --on-pattern private --json` twice to warm up and 21 more times, then calls `tools/dev prepare batch FILE --redact private --folder NEW --json` per picture. For failures, nearby ink and flagged controls it also reads the source with `text --on-pattern private`. `causes.py` records the manual split based on those readings.

```sh
export SHATTER_DEV_HOME="$S/home.noindex" SHATTER_WINDOW=0
uv venv --allow-existing "$S/env"
uv pip install --python "$S/env/bin/python" pillow==13.0.0
tools/dev up --no-keys
tools/dev settings apply '{"text_language":"en-US","text_scale":100,"index_text":false,"copy_after_capture":false,"save_after_capture":false,"toast":false}' --json
nice -n 12 "$S/env/bin/python" "$S/score.py" RUN
tools/dev down
python3 "$S/report.py" RUN
python3 "$S/paired.py" before RUN
```

## First set

On 2026-12-26 the signed development app covered every ink pixel of 240 out of 240 ordinary values, up from 107. It also covered all 210 harder values, up from 69. Of 100 similar-looking values that should stay, 60 got covered before and none after. One label lost part of its colon in both runs. See [#72](https://github.com/wlkr-si/shatter/issues/72) and the [pattern names and review fields](../docs/edit.md#private-words).

The [independent review](#independent-review) used a separate set and compared its exported pixels before and after the review fixes.

These are generated pictures with invented values and English labels. A good result here cannot tell you a particular picture is safe to share. Check every cover and read the rest of the picture for misses. In particular, Vision can skip a whole word, confuse a label or place a box over its neighbor. A line outside the matching window, an unfamiliar language or a value cropped at the edge may go unrecognized.

## What changed

One pass over words in reading order can follow a value across separate boxes and nearby lines. A wrapped value counts once and gets a separate cover on each line. The matcher uses field names, service prefixes, Luhn for cards and mod 97 for IBANs. A labeled card or IBAN with a bad checksum still gets a cover and a request for review. For each cover the app adds a fifth of the shorter side, at least two pixels, where neighboring words allow it. In `ip-8` Vision put the left edge of the address at x=141 and the end of `Host:` at x=151. Shatter kept the full address box. Narrowing it could expose a digit.

The Redact tool's **Redact private words** made 15 covers on a separate mixed page. It asked for a check in two places. Undo removed all 15 together and Redo restored them. A second page kept the heading after a cookie visible while covering a full Basic authorization value and a card split after 12 digits. The editor shows a count when it is unsure. Command replies include review rectangles. A missing match stops `prepare` before export.

## How much ink disappeared

The [measurement program](private-words.swift) records the positions of all ink in the value before drawing the surrounding text. It calls `tools/dev prepare batch FILE --redact private --folder NEW --json` once per picture and reads the flattened `1.png`. A missing match counts as zero covered pixels. Other command errors stop the run.

**Found** means at least one ink pixel of the target turned black, even if an older matcher called it the wrong kind. **Miss** means none did. **Full** means every ink pixel, including faint edges, turned black. **Extra** counts pictures where a cover hit any other ink. Each row has 30 values. The two builds used the matcher at `6b2c6ae` and the changes landed through `08958cb`.

| Value | Found before | Miss | Full | Extra | Found after | Miss | Full | Extra |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Email | 26 | 4 | 26 | 0 | 30 | 0 | 30 | 0 |
| Phone | 28 | 2 | 26 | 0 | 30 | 0 | 30 | 0 |
| Card | 30 | 0 | 30 | 0 | 30 | 0 | 30 | 0 |
| IBAN | 7 | 23 | 0 | 0 | 30 | 0 | 30 | 0 |
| SSN | 26 | 4 | 26 | 0 | 30 | 0 | 30 | 0 |
| ID | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| Address | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| IP | 27 | 3 | 25 | 1 | 30 | 0 | 30 | 1 |
| MAC | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| Key | 19 | 11 | 17 | 0 | 30 | 0 | 30 | 0 |
| Token | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| Password | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| PEM | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| Cookie | 0 | 30 | 0 | 0 | 30 | 0 | 30 | 0 |
| URL | 30 | 0 | 26 | 0 | 30 | 0 | 30 | 0 |
| All 450 | 193 | 257 | 176 | 1 | 450 | 0 | 450 | 1 |

There were 17 partial covers before and none after. The revised matcher named the correct kind on all 450 pictures. It asked for review on 2 ordinary pictures and 61 harder ones. None of the 100 controls triggered a warning.

| Should stay visible | Pictures | Wrong before | Wrong after |
| --- | ---: | ---: | ---: |
| Versions | 20 | 20 | 0 |
| Dates | 20 | 20 | 0 |
| Order numbers | 20 | 20 | 0 |
| Hashes | 20 | 0 | 0 |
| Prices | 20 | 0 | 0 |

## Pictures

For each kind the first 16 are ordinary 2× pictures at 11 to 24 points. They use light and dark backgrounds, three proportional fonts and the system fixed-width font, field and value columns, prompt lines and code assignments. The other 14 include four at 1× from 9 to 14 points, two low contrast, four with line breaks, two with extra letter spacing, one tilted about two degrees and one turned 90 degrees. Key blocks always occupy four lines. Each control uses the first 20 styles. The numbers and letters are deterministic. The keys use public prefixes with invented letters. The phone examples use US, UK, Australian and French formats. The address examples use English street endings. No screen or clipboard is involved.

## Repeat on a Mac

Use an isolated checkout with its own development home. Run these commands from the repository root. To compare revisions keep the same compiled helper outside the checkout and choose a fresh `work` directory for each run. The helper refuses an existing output directory. The measurements used macOS 27.3 on an M1 Max with Blood 0.0.21.

```sh
work=$(mktemp -d)
tools/slot swiftc -O wiki/private-words.swift -o "$work/measure"
SHATTER_WINDOW=0 tools/dev up
tools/dev settings apply '{"text_language":"en-US","text_scale":100,"index_text":false,"copy_after_capture":false,"save_after_capture":false,"toast":false}' --json
nice -n 12 "$work/measure" "$work/pictures.noindex" > "$work/ink.tsv"
tools/dev down
```

Each line gives the picture, group, found, full, extra or wrongly covered, covered/total ink pixels, kinds reported and warning. For controls read the wrong column to count false positives. To group the results by kind and by difficulty use the following command.

```sh
awk -F '\t' '
function add(key) {
    n[key]++
    found[key] += $3
    full[key] += $4
    wrong[key] += $5
    warnings[key] += ($8 != "")
}
{
    split($1, parts, "-")
    add(parts[1])
    add(parts[1] ~ /^(version|date|order|hash|price)$/ ? "controls" : $2)
}
END {
    print "kind n found miss full wrong warnings"
    for (k in n) print k, n[k], found[k], n[k]-found[k], full[k], wrong[k], warnings[k]
}' "$work/ink.tsv"
```

## Time on a normal picture

The median for `tools/dev text examples/chat.png --on-pattern private --json` went from 254.4 ms to 264.1 ms, up 3.8%. Both reported two emails, one phone and one link. This measures the whole command including startup, the resident request and recognition. Other builds were running on the Mac. Use normal priority only during timing, with the same settings as above.

```sh
SHATTER_WINDOW=0 SHATTER_DEV_NICE=0 tools/dev up
python3 - <<'PY'
import statistics, subprocess, time
cmd = ["tools/dev", "text", "examples/chat.png", "--on-pattern", "private", "--json"]
times = []
for i in range(23):
    start = time.monotonic()
    subprocess.run(cmd, check=True, capture_output=True)
    times.append((time.monotonic() - start) * 1000)
print(round(statistics.median(times[2:]), 1), "ms")
PY
tools/dev down
```

## Independent review

A second set was frozen before reading the builder's generator. At `0d4d00c`, 174 of 238 invented values were fully covered. After the review fixes, 231 of 238 were fully covered. For ordinary 2× text from 11 to 18 points, coverage rose from 113/136 to 135/136. The harder cases went from 61/102 to 96/102. Wrong covers on look-alikes were 0/88 before and 0/88 after.

The pages used eight typefaces, six absent from the earlier set, and separate chat, email, invoice, terminal, code editor, spreadsheet, simulated photographed page and phone layouts. The harder group included 1×, low contrast, tightly spaced words, line wraps, two columns and quarter-turn and upside-down text. A separate editor picture joined two independent panels side by side.

The scores below count a value as found when at least one pixel of its original ink turned solid black. Full cover requires every pixel of the text mask to be black, including antialiasing. Miss means no ink was covered. Neighboring ink counts pictures where a cover also changed other text at half opacity or above. The separate look-alikes have no private ink.

| Value | Found before | Missed | Full | Found after | Missed | Full |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Email | 11 | 3 | 11 | 14 | 0 | 14 |
| Phone | 13 | 1 | 11 | 14 | 0 | 14 |
| Card | 14 | 0 | 13 | 14 | 0 | 14 |
| IBAN | 13 | 1 | 10 | 14 | 0 | 13 |
| SSN | 14 | 0 | 14 | 14 | 0 | 14 |
| Passport | 0 | 14 | 0 | 14 | 0 | 14 |
| National Insurance | 13 | 1 | 13 | 14 | 0 | 14 |
| Address | 11 | 3 | 11 | 13 | 1 | 13 |
| IPv4 | 13 | 1 | 13 | 14 | 0 | 14 |
| IPv6 | 10 | 4 | 10 | 13 | 1 | 13 |
| MAC | 6 | 8 | 6 | 14 | 0 | 14 |
| Key | 13 | 1 | 10 | 14 | 0 | 13 |
| Token | 14 | 0 | 10 | 14 | 0 | 13 |
| Password | 3 | 11 | 3 | 14 | 0 | 13 |
| PEM | 14 | 0 | 13 | 14 | 0 | 14 |
| Cookie | 13 | 1 | 12 | 14 | 0 | 13 |
| URL | 14 | 0 | 14 | 14 | 0 | 14 |
| All 238 | 189 | 49 | 174 | 236 | 2 | 231 |

Neighboring ink was touched in 45/238 pictures before and 0/238 after. The scanner asked for review in 56 and 63 pictures respectively. Whole-command batch preparation on the ordinary group had a median of 186.8 ms before and 186.4 ms after on the same M1 Max, with other work running.

Every flattened PNG was read again using `text --on-pattern private`. Searching the rereading for seven or more consecutive alphanumerics from the invented values surfaced 9 baseline exports and 2 revised exports with possible fragments. The pixel check also catches short fragments and characters Vision misreads or skips.

Remaining incomplete covers and misses were ipv6-07, token-08, iban-09, address-09, key-09, password-09, cookie-13. Rotated text can be grouped in its reading direction when Vision reports that direction. Nearby lines can join when their fragments have evidence they belong to the same value. Widely separated pieces without that evidence can still be missed or covered only in part. A false or missing Vision word or an overlapping box can defeat automatic redaction even when the reply has no warning.

The earlier generator's 550 images were also replayed through the revised app. Both sets of private key images were replayed again after allowing for PEM markers whose leading dashes Vision omitted. The comparison checked previously blacked-out ink against the new exports, excluding the known label overlap in `ip-8`. It found 0 changed positive covers with ink left visible and 0 covered controls.

### Editor and failure checks

The side-by-side picture covered all 5,191 private ink pixels and touched eight nearby label pixels. Both labels remained readable. The light and dark offscreen editor showed “Covered 2 private values. Check 1 place.” One Undo took the document from two marks to zero, Redact private words worked again, and Redo restored both marks after a second Undo. A loopback upload through `tools/mock-host` returned HTTP 200. The received PNG had identical decoded pixels to the export, and Vision read both labels and neither value.

A blank image returned `incomplete:true` in `text` and `look` and showed the incomplete-reading notice in the editor. An unsupported recognition language produced a visible refusal. A malformed PNG was refused before batch output, and a 50 ms file-based wait returned a timeout. A dense page verified the truncated flag on the 16-box look reply. A blank single-pattern batch kept its not-found refusal and included the incomplete-reading message. Live capture and the installed editor still need a check with an invented page at actual display scale.

### Repeat the independent measurement

The generated corpus, masks, replies and exports were discarded after scoring. Copy the Python scripts from `work/72/review` to a fresh directory, set `review` to its path and run `python3 "$review/make_review.py"` with Pillow and the standard macOS fonts. Use the same regenerated `corpus.noindex` for both revisions. Run these from the corresponding repository checkout after starting an isolated development resident with `SHATTER_DEV_HOME="$review/home.noindex" tools/dev up --no-keys`.

```sh
python3 "$review/score_review.py" RUN
python3 "$review/audit_pixels.py" 1 RUN
python3 "$review/summarize.py" "$review/RUN-ink1.jsonl"
```

Use a fresh output label for each run. The scorer uses `tools/dev prepare batch FILE --folder NEW --redact private --json` followed by `tools/dev text NEW/1.png --on-pattern private --json` for each export.
