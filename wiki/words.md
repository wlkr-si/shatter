# Copying words from pictures

**Expect to check a copy. On 30 harder pictures drawn by the reviewer (sparse tables, prices, code in four languages, tiny and faint text) only 1 copied exactly, with 94.6% of characters and 173 of 200 cells right.** At first sight one of those pictures had wrong content on a line without a **Check** mark; the review fixed that. Two older pictures still have a wrong word with no mark. The builder's own 40 new pictures below were easier.

**There, 25 of 40 copied exactly (62.5%), up from 14 (35%).** Characters rose from 97.2% to 98.9% and cells from 85.0% to 91.7%. All 15 remaining wrong copies had a **Check** mark on each affected line or next to a missing line. Raw text, lines and word boxes matched on all 40. Median command time rose from 166.0 to 267.5 ms.

## A second look at small marks

For [#88](https://github.com/wlkr-si/shatter/issues/88), we froze the copy code at `8903044` and then drew 40 new scenes. The comparison was `c2a2943`, which could measure ink but still made copies from one reading. Both signed development builds used automatic language detection and 100% scale on the same M1 Max. Each kind has three 1× pictures and two 2× pictures, with both light and dark backgrounds.

| Picture | Exact | Characters % | Cells % | Unmarked | Median ms | Extra reads |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| All | 14/40 → 25/40 | 97.2 → 98.9 | 85.0 → 91.7 | 0 | 166.0 → 267.5 | 37 |
| Form | 1/5 → 2/5 | 96.2 → 96.8 | 83.3 → 86.7 | 0 | 153.2 → 234.1 | 5 |
| JavaScript | 0/5 → 3/5 | 94.2 → 99.0 | – | 0 | 189.2 → 308.0 | 5 |
| List | 3/5 | 99.0 | – | 0 | 161.6 → 224.3 | 4 |
| Note | 4/5 | 99.7 | – | 0 | 161.8 → 275.6 | 3 |
| Python | 4/5 → 5/5 | 99.8 → 100.0 | – | 0 | 162.0 → 272.0 | 5 |
| Swift | 0/5 → 2/5 | 94.4 → 98.6 | – | 0 | 181.9 → 294.9 | 5 |
| Table | 1/5 → 4/5 | 96.7 → 99.4 | 86.7 → 96.7 | 0 | 195.0 → 234.0 | 5 |
| Terminal | 1/5 → 2/5 | 97.3 → 98.7 | – | 0 | 160.5 → 227.7 | 5 |

An arrow runs from before to after. A single score applies to both. Characters include whitespace and punctuation. Cells compare values at the same row and column, including blanks. Both are averages over applicable pictures. **Unmarked** counts pictures with an edit on an unmarked copy line. We aligned the target and output with Python’s `SequenceMatcher`, counting a prefix with its line and a missing final line with its neighbor. Both builds marked code and tables liberally. Of the 25 exact copies, 22 still carried a mark.

**Extra reads** counts additional accurate Vision requests on the new build. Thirty-seven copies used one sheet of enlarged crops each and three used none. No copy reached a limit. A failed Vision request can still retry on the CPU. The new copies recovered three sparse tables and the terminal’s lone zero. Vision still confused `O011` with `0011`, lost the dash in Swift arrows and missed a final JavaScript brace. The brace left an unread box at x 26, y 154, 8 by 15 pixels. Check the picture before using code or identifiers.

We ran `tools/dev text view FILE --shape auto --json` serially after warming each resident. Three runs per build in alternating order gave identical copies within each build. We took the median for each picture, then the median across pictures. The largest increase for any picture was 148.2 ms (1.92×). Eight of 120 individual pairs exceeded 2×, with at most 200.7 ms added. The 900 ms budget covers the extra look. It cannot bound scheduling delays or the first read.

The fixtures, intended text and logs are in `work/88/second`. The drawing program is `draw.py` and the SHA-256 of `fresh.json` is `103aeb71b918d2538284da006e7ca9b81eecf15de5b253b3ff8821c71efdaf36`. Run `python3 wiki/words.py read DIR OUTPUT` with `fresh.noindex` on each build. Use `python3 wiki/words.py report BEFORE AFTER` for a single pair and `python3 work/88/second/score.py` with the six saved runs for the table above, using the full scratch path.

### Earlier checks for #88

The first freeze at `5ed34b1` also went from 14 to 25 exact on a different 40 pictures in `work/88/fresh.noindex` (97.3% → 98.7% characters and 86.2% → 94.5% cells). One Python header read `det` for `def` without a mark. The final build recognizes the punctuation of a function header alongside another code line. It preserved the indentation and marked the header, leaving the uncertain spelling alone. That was the only copy changed between freezes on these 40 and the 190 earlier pictures.

Against `9435597` the final build went from 7 to 16 exact on the earlier 30 review pictures, 31 to 38 on the earlier 40 and 103 to 105 on the 120 tuning pictures. It kept every previously exact copy and all raw readings. It used 28, 24 and 84 extra reads respectively. Three isolated tuning runs exceeded the earlier time by over a second, up to 1.67 seconds. We repeated those files five times each with ordinary and shaped reads back to back on the final build. Median times were 169 → 258, 124 → 245 and 196 → 300 ms. The largest added time across those 15 pairs was 150 ms.

## Earlier review of 30 pictures

**7 of 30 fresh review pictures copied exactly (23.3%), up from 6 (20.0%) on `db62027`.** Character accuracy was 96.0% → 96.7%, word order 90.6% → 91.8%, breaks 76.2% → 84.5% and table cells 87.5% on both builds. Raw lines and word boxes matched on all 30 pictures. Median read time was 168.8 → 172.7 ms.

The file-only review fixed unmarked uncertainty. Twenty-one baseline copies had a changed literal or a code or table error, and 16 of those pages had no **Check** mark anywhere. After the fixes, all 20 remaining pages with those errors showed **Check** on the affected line or the adjacent recognized line when a line or cell was missing. The three remaining text mismatches were whitespace. Vision still read `O018` as `0018` and JavaScript `&&` as `&`, dropped a table's `0` and missed closing braces. Code and table readings now flag uncorrected words for review even at full Vision confidence. Text also flags digits and signs. Missing material has no box of its own. Check the source picture before using the copy.

The review fixtures are in `work/83/review/unseen.noindex` with their target text. The source is `draw.py` and the frozen manifest `unseen.json` has SHA-256 `d5c1912af893c194a6b030f44751dfdbe23422920f1bd3de740ab8a3f206d5a1`. Run `wiki/words.py read` from each build with that folder, then `report` on the two JSONL files. The 30 pictures cover tables, aligned lists in two columns, numbered and bulleted lists, Python, JavaScript, Rust, Ruby, terminal, chat and forms. The earlier scores below use different pictures.

## Earlier review

**31 of 40 new pictures copied exactly (77.5%), up from 6 (15%).** Character accuracy including whitespace rose from 86.9% to 99.6%. The median time for `tools/dev text view FILE --shape auto --json` went from 165.2 to 177.2 ms, up 7.3%. The means were 178.1 and 176.5 ms. These pictures were made after the formatter at `e6d5933` was frozen for [#84](https://github.com/wlkr-si/shatter/issues/84). The comparison build was `211d962`.

All six new programming pictures still needed edits. Vision missed or confused punctuation including parentheses, a closing brace and an arrow. It also missed a single-letter shelf entry at both scales and inserted a space in a terminal filename at 2×. Check code against the picture before using it. A **Check** mark catches some uncertain readings, and Vision can be confidently wrong or leave a word out entirely.

## What gets copied

[Words](../docs/edit.md#reading-words) offers Text, Code or Table. Run `text view FILE --shape auto --json` and read `copy.text` for the same suggestion. On a capture, use `text copy ID --reading TOKEN --shape auto` or specify a shape. `text FILE --shape table --plain --out rows.txt` produces UTF-8 with tabs between cells. A shape requests accurate recognition. Without a shape, `text FILE`, `text view FILE` and `text copy ID` return or copy the original reading.

The result is built from the visible reading. Neither the raw text nor any line or word box differed between builds on these 160 pictures. The saved reading, search and redaction use the original line numbers. The separate copy uses gaps between columns and rows, the widths of recognized characters for code and repeated cell positions for tables. It can join split addresses and words. For a requested shape it checks the ink, then submits up to ten doubtful areas on one padded sheet. A letter, digit or operator can change only to a reading Vision supplied. The copy flags disagreements, possible line-end hyphens, code, tables and low-confidence words. The JSON fields `copy.extra_reads`, `copy.unread` and `copy.limited` report the extra request count, remaining ink boxes in picture pixels and whether a limit was reached. A saved correction keeps the exact replacement. When a reread cannot place a saved correction, it reports a conflict and retains the saved reading.

Changing the shape preserved a selected field when the transcript changed order. On an edited form an old copy token returned `conflict`. The freshly read transcript, presentation and named pasteboard omitted the covered word. Covering part of the first row shifted its box far enough for this form to default to Text. Choose Table explicitly if the suggested arrangement is wrong.

## Scores on the 40 new pictures

Each row has two pictures of a new scene at 1× and 2×. There are 20 scenes. These are generated pages with known targets, not a sample of people's screens. Percentages are averages across pictures. An arrow runs from before to after. One number means both rounded scores agreed, and a dash means that measure did not apply.

- **Exact** counts whole copies that matched after Unicode NFC normalization.
- **Characters** subtracts Levenshtein edits, including punctuation and whitespace, from the target length and divides by that length, with a floor of zero. **Nonspace** removes whitespace from both sides first. Both scores include reading order.
- **Order** compares matching blocks of whitespace-separated words in sequence, using twice the number matched divided by both word counts together. Spelling mistakes also reduce it.
- **Breaks** compares the position and length of newline runs after aligning nonspace characters. It divides matched runs by the union of runs. A single newline differs from a paragraph break. Two copies without a break agree.
- **Indent** uses the same edit score on the sequence of leading space counts for nonblank lines of code and terminal output.
- **Cells** counts exact values at corresponding row and column coordinates divided by the union of cell positions, including empty cells. Forms and invoices count as tables.

| Picture | Exact | Characters | Nonspace | Order | Breaks | Indent | Cells |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| All | 15.0 → 77.5 | 86.9 → 99.6 | 89.4 → 99.6 | 86.1 → 98.1 | 41.9 → 96.2 | 56.7 → 95.0 | 46.9 → 98.8 |
| chat | 100.0 | 100.0 | 100.0 | 100.0 | 100.0 | – | – |
| email | 0.0 → 100.0 | 98.0 → 100.0 | 100.0 | 66.7 → 100.0 | 0.0 → 100.0 | – | – |
| faint | 0.0 → 100.0 | 96.7 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| form | 0.0 → 100.0 | 38.9 → 100.0 | 44.3 → 100.0 | 64.7 → 100.0 | 33.3 → 100.0 | – | 31.6 → 100.0 |
| hyphen | 0.0 → 100.0 | 94.4 → 100.0 | 96.7 → 100.0 | 76.9 → 100.0 | 0.0 → 100.0 | – | – |
| invoice | 0.0 → 100.0 | 99.2 → 100.0 | 100.0 | 100.0 | 100.0 | – | 86.7 → 100.0 |
| javascript | 0.0 | 98.0 → 99.0 | 98.7 | 95.7 | 100.0 | 80.0 → 100.0 | – |
| link | 0.0 → 100.0 | 98.3 → 100.0 | 100.0 | 40.0 → 100.0 | 0.0 → 100.0 | – | – |
| list | 100.0 | 100.0 | 100.0 | 100.0 | 100.0 | – | – |
| mixed | 100.0 | 100.0 | 100.0 | 100.0 | 100.0 | – | – |
| plain | 0.0 | 41.5 → 98.8 | 44.4 → 98.4 | 70.3 → 97.3 | 0.0 → 50.0 | – | 21.9 → 95.0 |
| prose | 0.0 → 100.0 | 96.7 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| python | 0.0 | 94.3 → 98.4 | 97.9 | 87.5 | 60.0 → 100.0 | 40.0 → 100.0 | – |
| rtl | 0.0 → 100.0 | 96.8 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| ruled | 0.0 → 100.0 | 49.5 → 100.0 | 52.9 → 100.0 | 73.3 → 100.0 | 44.4 → 100.0 | – | 47.6 → 100.0 |
| swift | 0.0 | 93.8 → 96.7 | 97.6 | 77.0 → 85.8 | 75.0 | 40.0 → 80.0 | – |
| terminal | 0.0 → 50.0 | 95.4 → 99.5 | 100.0 | 95.7 | 100.0 | 66.7 → 100.0 | – |
| three | 0.0 → 100.0 | 55.1 → 100.0 | 55.3 → 100.0 | 75.0 → 100.0 | 11.8 → 100.0 | – | – |
| tiny | 0.0 → 100.0 | 96.7 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| two | 0.0 → 100.0 | 95.6 → 100.0 | 100.0 | 100.0 | 14.3 → 100.0 | – | – |

## Scores on the 120 tuning pictures

**103 of 120 exact (85.8%), up from 19 (15.8%).** Each row has three examples at two scales. Median time went from 169.7 to 168.6 ms and mean time from 175.9 to 167.3 ms. Across all 160 files the median went from 167.8 to 169.3 ms, up 0.9%.

| Picture | Exact | Characters | Nonspace | Order | Breaks | Indent | Cells |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| All | 15.8 → 85.8 | 88.0 → 99.5 | 90.2 → 99.6 | 83.2 → 99.0 | 40.6 → 97.7 | 67.1 → 90.4 | 37.7 → 99.8 |
| chat | 100.0 | 100.0 | 100.0 | 100.0 | 100.0 | – | – |
| email | 0.0 → 100.0 | 95.9 → 100.0 | 100.0 | 0.0 → 100.0 | 0.0 → 100.0 | – | – |
| faint | 0.0 → 100.0 | 97.7 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| form | 0.0 → 100.0 | 39.1 → 100.0 | 42.6 → 100.0 | 63.6 → 100.0 | 44.4 → 100.0 | – | 31.2 → 100.0 |
| hyphen | 0.0 → 100.0 | 96.1 → 100.0 | 98.5 → 100.0 | 88.0 → 100.0 | 0.0 → 100.0 | – | – |
| invoice | 0.0 → 83.3 | 98.2 → 99.9 | 99.8 | 99.2 | 100.0 | – | 84.2 → 99.2 |
| javascript | 0.0 → 16.7 | 95.8 → 98.0 | 98.3 | 93.6 → 95.0 | 64.2 → 83.3 | 60.0 → 86.7 | – |
| link | 0.0 → 100.0 | 97.9 → 100.0 | 100.0 | 0.0 → 100.0 | 0.0 → 100.0 | – | – |
| list | 100.0 | 100.0 | 100.0 | 100.0 | 100.0 | – | – |
| mixed | 83.3 | 99.8 | 99.8 | 99.0 | 100.0 | – | – |
| plain | 0.0 → 100.0 | 54.1 → 100.0 | 55.7 → 100.0 | 79.6 → 100.0 | 7.4 → 100.0 | – | 21.3 → 100.0 |
| prose | 0.0 → 100.0 | 97.7 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| python | 33.3 → 66.7 | 98.8 → 99.5 | 99.1 → 99.3 | 96.9 → 97.9 | 100.0 | 86.1 → 100.0 | – |
| rtl | 0.0 → 100.0 | 96.5 → 100.0 | 100.0 | 100.0 | 0.0 → 100.0 | – | – |
| ruled | 0.0 → 100.0 | 54.1 → 100.0 | 55.7 → 100.0 | 79.6 → 100.0 | 0.0 → 100.0 | – | 14.0 → 100.0 |
| swift | 0.0 | 90.4 → 93.3 | 96.0 → 96.5 | 90.9 → 91.8 | 70.0 | 38.9 → 75.0 | – |
| terminal | 0.0 → 100.0 | 98.0 → 100.0 | 100.0 | 100.0 | 100.0 | 83.3 → 100.0 | – |
| three | 0.0 → 100.0 | 58.1 → 100.0 | 59.6 → 100.0 | 75.0 → 100.0 | 12.5 → 100.0 | – | – |
| tiny | 0.0 → 66.7 | 97.0 → 99.4 | 99.2 | 97.7 | 0.0 → 100.0 | – | – |
| two | 0.0 → 100.0 | 95.5 → 100.0 | 100.0 | 100.0 | 14.3 → 100.0 | – | – |

## Repeat on a Mac

The [drawing program](words.swift) writes PNGs and their intended text to a fresh folder. The [measurement program](words.py) reads files one at a time through the signed development app. It times complete commands after one warmup per folder, then scores the old `text` and new `copy.text`. This run used automatic language detection at 100% scale, macOS 27.3, M1 Max and Blood 0.0.21. Other work ran on the Mac, so timings vary.

From a checkout containing these scripts, set `before` and `after` to the absolute paths of isolated Shatter checkouts at `211d962` and `e6d5933`. Use a short scratch path for the resident socket. Each run uses a new development home. Nothing needs screen access.

```sh
set -e
work=$(mktemp -d /private/tmp/shatter-words.XXXXXX)
cp wiki/words.py "$work/"
tools/slot swiftc wiki/words.swift -o "$work/draw"
for group in new tuning; do
    nice -n 15 "$work/draw" "$work/$group.noindex" "$group"
done
measure_words() (
    cd "$1"
    kind=$2
    shift 2
    export SHATTER_DEV_HOME="$work/$kind.noindex" SHATTER_WINDOW=0
    trap 'tools/dev down' EXIT
    tools/dev up --no-keys
    tools/dev settings apply '{"index_text":false,"toast":false,"copy_after_capture":false,"save_after_capture":false}' --json
    for group in new tuning; do
        nice -n 15 python3 "$work/words.py" read "$work/$group.noindex" "$work/$group-$kind.jsonl" "$@"
    done
)
measure_words "$after" after
measure_words "$before" before --legacy
for group in new tuning; do
    python3 "$work/words.py" report "$work/$group-before.jsonl" "$work/$group-after.jsonl"
done
```
