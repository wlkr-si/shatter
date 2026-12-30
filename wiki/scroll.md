# Joining a scrolling page

## Repeated rows and Join repair

In 0.0.11, start with the dashboard header and column titles in the top 144 pixels of a 1200 × 800 view. Stack 76 orders, each 36 pixels tall. Change only the order number and alternate the other fields between two values. Take the 656-pixel body at offsets 0, 454, 930, 1548 and 2080. The last 38 pixels of the third view start the fourth. A plausible 546-pixel step used to drop two rows. The measured step is 618. The result matches the 1200 × 2880 page pixel for pixel.

Repeat backwards and with a 12-pixel moving scrollbar. Try an extra view at 1311. Remove the view at 930 to create a real gap. Each complete page matched, including the 1188-pixel-wide one without its scrollbar. All six gaps, in short pairs and longer sequences, were flagged. The [49-page set](#repeat-the-measurement) still gave 43 exact pictures and six refusals.

To distinguish brightness from color, make two 512 × 160 views with a 26-pixel overlap. Use a different pattern of eight-pixel blocks for each row. In the second view, increase red by 150 and decrease green by 90 without clipping. Also try reversing the pixels inside each block of a textured picture. Both changes keep the old brightness averages. Shatter flagged both pairs, including at longer overlaps of 28, 33 and 121 rows. With the original pixels back, give the rightmost 32 columns a single dark-to-light change at page row 120. The whole strip stays in the result in both directions.

To try the repair, make a 1370 × 2922 table with a 170-pixel sidebar, 144-pixel header and 42-pixel footer. Use 842-pixel views at 0, 500, 1650 and 2080. Keep an extra view at 1080 in the same Library among other pictures. **Join → Stitch overlaps** shows the gap between the second and third views. In a trial with 13 choices the 1080 view moved from last to first. **Insert** puts it in the preview. **Cancel** brings back the four original selections. Try it again and save. All 4,003,140 pixels matched, including in reverse order.

To try cancellation, select seven 4096 × 2048 views spaced 1280 pixels apart. Press Escape 120 ms after choosing Stitch overlaps. The Library appeared at once in both trials. Before the change the window reported ready 1388 ms later and left a 2.3 MiB preview. With the change, the Library and ready replies arrived in the same millisecond and the preview folder was empty. This measures a single offscreen run, excluding editor startup.

## Independent review of #80

| 30 new pages | Choice | Exact | Usable with a named gap | Refused | Wrong |
| --- | --- | ---: | ---: | ---: | ---: |
| Before | Ask | 13 | 0 | 14 | 3 |
| Before | Save with gaps | 13 | 3 | 0 | 14 |
| After | Ask | 15 | 0 | 15 | 0 |
| After | Save with gaps | 15 | 11 | 4 | 0 |

Three variants each covered late chat pictures, a floating form button, sticky shop filters, playing video, repeated table rows, a map, a code review, an infinite list, a footnoted document and a dark page. The scroll steps varied and some sequences backed up. The score compares saved rows to their known page positions. A video can match any one captured phase across its full picture. A partial with repeated rows counts as wrong even when it has a break marker.

A short match can now use the rows beside a fixed control. A loading rectangle that has been seen to resolve stays out of the output when the same placeholder comes back. When a single view covers a moving picture’s changing area, Shatter uses that view. When a failed join may repeat page rows, Save with gaps is unavailable. The repair preview still offers alignment, Save longest and Save separately.

All 11 labeled partials kept their missing ranges in the reply and Library title. Their PNG exports and the PNGs received by the loopback uploader matched the marked output pixel for pixel. Offscreen repair used generated 1× and 2× views. Drag moved both previews by the requested pixel distance, the arrows changed the distance or selected a suggestion, and Return saved both repaired tables with exact pixels and the estimated tag.

The earlier 49-page set still joined 43 pages exactly. The 41-page set still joined 34 exactly and now saves three labeled composites, each with every kept pixel matching the known page. Save with gaps refuses the other ten incomplete pages across the two sets. Some of the earlier composites verified each section in isolation and repeated rows across breaks. All 24 forward and reverse example crops still matched.

The 720 × 60,000 page matched all 43.2 million pixels across 165 views. The median of three joins, each from a fresh resident with the same development build settings, went from 3.499 to 2.929 seconds and from 335.5 to 318.7 MiB peak resident memory. Equal right margins share one copy and skip repeat scrollbar scans.

The installed app still needs a check at both display scales with momentum, a late picture, a floating control, trackpad dragging, keyboard focus, Return, the save choices and Discard.

## Earlier measurements

On 2026-12-26, [#73](https://github.com/wlkr-si/shatter/issues/73) ran 517 generated frames through 49 calls to the signed development resident. Automatic joins went from **24 to 43 exact pages**. The old build saved 20 incorrect pictures and refused five joins. The new build saved no incorrect pictures and refused six. All six matched the full page after a separate retry with the known distance.

## What matched

The [generator](scroll-pages.py) draws a full page and cuts views in scroll order. Each run checks the dimensions and every RGB pixel of the returned PNG. Only the rectangles painted by the moving caret and animation are masked. The loaded picture, sticky parts and every pixel of the fractional case count. Each differing, extra or missing pixel counts once. The comparison starts at the top left, so dropping a header also misaligns the rows below it.

Each pair of numbers is **1× / 2× differing pixels**, comparing `6b2c6ae` with `c23876e`. A refusal has no output to compare. The last page runs once at its stated pixel size.

| Page | Before | After | What happened |
| --- | ---: | ---: | --- |
| Plain | 0 / 0 | 0 / 0 | Eight views, 157-point steps |
| Sticky header | 159,835 / 531,023 | 0 / 0 | Lost 54 points at the top |
| Sticky footer | 17,760 / 71,040 | 0 / 0 | Lost 37 points at the bottom |
| Both edges | 175,076 / 594,886 | 0 / 0 | Both strips now appear once |
| Left sidebar | 723,532 / 2,800,598 | 0 / 0 | False upward motion of 343 points per frame |
| Right sidebar | 723,532 / 2,800,598 | 0 / 0 | Same false motion on the other side |
| Late picture | 308,230 / 1,136,810 | 0 / 0 | A placeholder changed in the first overlap |
| Repeated rows | Refused / refused | Refused / refused | Many offsets fit equally well |
| Repeated rows with numbers | 504,000 / 404,149 | 0 / 0 | Only the far right identifies a row |
| Identical views | 504,000 / 2,016,000 | Refused / refused | The old answer collapsed eight views to one |
| 197-point blank space | 0 / 0 | 0 / 0 | The overlap still has detail |
| 555-point blank space | Refused / refused | Refused / refused | Frame 4 is entirely blank |
| Blinking caret | 0 / 0 | 0 / 0 | One point wide |
| Small animation | 0 / 785,241 | 0 / 0 | The old 2× result reversed direction |
| Smooth scroll | 0 / 0 | 0 / 0 | Includes intermediate positions one point apart |
| Uneven steps | 0 / 0 | 0 / 0 | One to 206 points |
| End bounce | 0 / 0 | 0 / 0 | Back up, return and stop on a duplicate |
| Upward | 0 / 0 | 0 / 0 | Uneven steps in reverse |
| Fractional, blended | Refused / 0 | 0 / 0 | Skipped views 2, 4, 6 and 8 at 1× after checking both neighbors |
| Fractional, snapped | 0 / 0 | 0 / 0 | Fractional positions rounded down to whole pixels |
| Dark | 0 / 0 | 0 / 0 | Light type on a dark surface |
| Narrow | 0 / 0 | 0 / 0 | 51 and 102 pixels wide |
| Wide | 0 / 0 | 0 / 0 | 3,072 and 6,144 pixels wide |
| Dark with both edges, sidebar, animation and uneven steps | 294,844 / 1,300,712 | 0 / 0 | Both old joins chose some upward steps |
| 720 × 60,000 | 2,880 | 0 | Four rows were missing at the bottom |

The longest page used 109 views of 720 × 900. From CLI launch through the Library import and output copy, the old build took 2.597 seconds and the new one took 2.955 seconds. Peak sampled resident RSS was 354.7 and 345.6 MiB respectively. The generator sampled `ps -o rss=` about every 20 ms during that command. This includes the resident's existing memory and excludes the generator. These are single runs on a busy M1 Max with developer build settings. The later resident ran at nice 10. The different scheduling priorities and machine loads limit the timing comparison.

## Where the pixels run out

| Identical views | Blank overlap | After retrying the blank overlap |
| --- | --- | --- |
| ![Frames with the same repeating list](../docs/pictures/scroll-repeat.png) | ![Frame 3 ends in blank space and frame 4 has no detail](../docs/pictures/scroll-gap.png) | ![Frames 4 and 5 are still marked Estimated after saving](../docs/pictures/scroll-repaired.png) |

The first case could be a stationary view or a move of any whole number of rows. In the second case the length of empty space is unknowable from frames 3–4 and 4–5. Shatter names the pairs, retains the frames for a scroll retry and marks each supplied distance as estimated. The pictures above are offscreen `scroll shot` results.

At 1× the recovery steps were 150 pixels for the identical views and 157 for the repeating list and blank gap. At 2× they were 300, 314 and an overlap of 526 pixels respectively. The lists needed seven estimates each and the gap needed two. Every retry dry run returned `changed:false`. Inserting an unrelated dark frame into a plain sequence instead failed at 1–2 and 2–3. Skipping frame 2 restored the page without estimates.

## Repeat the measurement

Run from a development checkout with Blood 0.0.21 and Python with Pillow. This run used Python 3.13.3 and Pillow 12.2.0. The command uses a fresh private home and a single stitch at a time. On a checkout without the generator, run the same script from the newer revision with the old checkout as the working directory.

```sh
work=$(mktemp -d /tmp/shatter-scroll.XXXXXXXX)
export SHATTER_DEV_HOME="$work/home.noindex" SHATTER_WINDOW=0
tools/dev up --no-keys
tools/dev settings set index_text false
tools/dev settings set copy_after_capture false
tools/dev settings set save_after_capture false
tools/dev settings set toast false
nice -n 16 /usr/local/bin/python3 wiki/scroll-pages.py "$work/pages.noindex"
tools/dev down
```

The generator removes the views and comparisons as it goes. To inspect a particular page, run the following before `tools/dev down` in the same shell. `--keep` writes the input views, full page and any returned PNG and difference map in a new folder for each scale.

```sh
nice -n 16 /usr/local/bin/python3 wiki/scroll-pages.py "$work/gap.noindex" gap --keep
set --
for file in "$work"/gap.noindex/gap-1x-*/0*.png
do
  set -- "$@" --frame "$file"
done
tools/dev scroll start "$@" --interval-ms 60 --json
tools/dev scroll status --json
```

Once status reports `failed`, inspect the two pairs and retry.

```sh
tools/dev scroll pan -94
tools/dev scroll shot "$work/gap.png"
tools/dev scroll retry --step 157 --dry-run --json
tools/dev scroll retry --step 157 --out "$work/joined.png" --json
tools/dev compare "$work"/gap.noindex/gap-1x-*/page.png "$work/joined.png" --json
tools/dev scroll shot "$work/saved.png"
```

After stopping the resident, remove the temporary work directory created above. Its private Library contains only the generated captures.

## Other checks and limits

Two different crop sequences from each of the six PNGs in `examples/` gave 12 exact pages. The same 12 sequences encoded as JPEG at quality 88 joined at the right offsets. Seven disjoint pairs from the same list were refused. A 70-pixel overlap on a 420-pixel view worked. Two shorter overlaps were refused. A table with identical icons kept its first column when advancing three rows at a time. A small blinking patch inside the fixed header left the page aligned. A separate moving scrollbar was removed at either scale, including over a stationary right sidebar.

A late picture needs a later view covering the missing pixels. A fixed sidebar uses a quiet row of its own background beneath the first view. Shatter cannot recover unseen detail. Fractional recovery needs two sharp views that overlap unambiguously and a middle view that fits a blend of adjacent rows. Larger animations, changes to the page layout and continuous blur can still defeat the matcher.

Only generated files and offscreen views were used. The installed app still needs a manual scroll at both scales with momentum, sticky controls, a loading picture and a bounce, followed by a check of preview panning, Retry and Discard.

## Independent review

The review generated 41 separate pages before reading the first generator. It rendered the full page and the sampled views independently and ran one file join at a time. A successful PNG had to match the test page in size and in every unmasked RGB pixel. Only the document-anchored video rectangle was masked. Floating controls, late pictures, fixed edges and extra or missing rows all counted.

Scores are **exact / refused / incorrect save**, with the original joiner at `5f91486` and after the review fixes.

| Page | Before | After |
| --- | ---: | ---: |
| Chat with lazy pictures | 0 / 3 / 1 | 0 / 4 / 0 |
| Alternating table rows and stationary sidebar | 4 / 0 / 0 | 4 / 0 / 0 |
| Numbered code | 4 / 0 / 0 | 4 / 0 / 0 |
| Photo wall and map | 5 / 0 / 0 | 5 / 0 / 0 |
| Form with a floating button | 0 / 0 / 2 | 0 / 2 / 0 |
| Collapsing header | 0 / 0 / 2 | 1 / 1 / 0 |
| Disappearing cookie bar | 0 / 2 / 0 | 0 / 2 / 0 |
| Playing video and picture-in-picture | 0 / 1 / 1 | 0 / 2 / 0 |
| Right-to-left lists | 2 / 0 / 0 | 2 / 0 / 0 |
| Overscroll at both ends | 0 / 0 / 2 | 2 / 0 / 0 |
| Duplicate or delayed views | 1 / 3 / 0 | 1 / 3 / 0 |
| Blended motion and one-frame content | 0 / 3 / 1 | 1 / 3 / 0 |
| Static footer, blank gap and repeating rows | 1 / 2 / 0 | 1 / 2 / 0 |
| Long numbered code at 2× | 1 / 0 / 0 | 1 / 0 / 0 |
| **Total** | **18 / 14 / 9** | **22 / 19 / 0** |

A reverse chat chose one false forward step and lost 351 rows. The join now refuses a weak reverse match when the sequence strongly establishes travel in the other direction. The floating control and video were stamped into the output at several seams. Repeated screen-fixed edges that disagree with the aligned page now flag the affected pairs. A collapsing header can use the later stable edge. A sidebar that changes with the header can still require a new capture.

Both overscroll runs omit frames 2 and 13 after checking that their extra pixels are blank, all shared pixels agree and the scroll returns to the same view. The blended map skips nine intermediate frames and retains its full 394-pixel width. The join checks the blend against the sharp views in RGB before skipping a frame and measures the scrollbar between the sharp views. A blend with one-frame-only content remains a refusal. The original 49-page corpus repeats at **43 / 6 / 0**, with the same six refusals. All 24 forward and reverse crop sequences from the six example PNGs matched pixel for pixel at both `89688d9` and the reviewed build.

The 788 × 60,068 pixel page from 144 views matched exactly in both runs. It took 3.415 s and 351.3 MiB peak resident RSS before and 3.283 s and 350.0 MiB after. RSS was sampled every 80 ms on the same busy Mac. Disconnecting the requesting socket about 650 ms into that join previously published a picture and a Library entry. After the fix the staged files cleared within 36 ms of disconnect, with no picture or Library entry.

A refused join retained 256 frames and rejected 257. Another refused join retained exactly 268,435,456 staged bytes. A larger sequence was refused before sampling. Discard removed both retained sets. A blank-gap sample drew the failed frame markers and Retry and Discard controls in an offscreen shot. A retry dry run reported three estimates and no change.

The review ran on generated files. On the installed app, check a real page at 1× and 2× with lazy content, changing controls and momentum at both ends. Inspect the first and last rows, pan the preview and exercise Retry and Discard.

## Recovering a partial page

On 2026-12-26, [#80](https://github.com/wlkr-si/shatter/issues/80) reran both sets through the signed development resident, one join at a time. The first run left the default decision to the person. The rows marked Save with gaps include a partial save only after an explicit request. Exact pages keep the comparisons and masks described above.

| Pages | Choice | Exact | Usable with a named gap | Refused | Wrong |
| --- | --- | ---: | ---: | ---: | ---: |
| Original 49 | Ask | 43 | 0 | 6 | 0 |
| Original 49 | Save with gaps | 43 | 6 | 0 | 0 |
| Independent 41 | Ask | 34 | 0 | 7 | 0 |
| Independent 41 | Save with gaps | 34 | 7 | 0 | 0 |

Distinctive rows that agree across both views establish the distance while a picture loads or a video changes. Later clear views supply the shared pixels. A stationary control can cover parts of both views. The join checks competing distances again on the clear rows and only uses page rows with a clear source. If every view of part of the page is covered, the plan names the missing rows. A skipped blend must agree with its sharp neighbors in RGB.

Compared with the independent review, all four lazy chats, both disappearing cookie bars, the collapsing header with a sidebar, the playing video, three more duplicate or delayed sequences and the blended views now match. Both forms and the floating video still hide pixels. The blank view, identical rows and two blends with unique content still lack a proven join. The six original gaps are unchanged. All 24 forward and reverse sequences from the example PNGs still matched.

An extra map with a bar that appeared near the end kept all 394 columns. Its 1,643 visible rows matched and the bottom label named the 58 covered rows. Covered rows no longer count as evidence of a scrollbar.

On each of the 13 refusals, `stitch` with `--partial gaps` returned the missing rows or frame pairs and a Library capture tagged `partial`. Its 69 retained stretches matched their known page rows or, across an unknown distance, the individual sections rebuilt from their input views. All 56 breaks contained a visible marker. The form at 1× had two breaks for rows 1638–1643 and 1667–1678. On a blank gap, `scroll retry --partial longest` kept frames 6–10 at 394 × 911. With `--partial separate`, all four captures had a part number and a title listing the missing joins.

For a keyboard repair, use three 480 × 420 crops from the repeated-row page starting at rows 0, 157 and 364. Once `scroll status` reports two unresolved pairs, these commands nudge the first estimate, return it to 157, pick 207 for the next pair and confirm the result.

```sh
tools/dev scroll start --frame "$a" --frame "$b" --frame "$c" --interval-ms 60 --json
tools/dev scroll status --json
tools/dev scroll key down
tools/dev scroll key up
tools/dev scroll key return
tools/dev scroll key right
tools/dev scroll shot "$work/second-pair.png"
tools/dev scroll key return --dry-run --json
tools/dev scroll key return --json
tools/dev compare "$work/first-784-rows.png" latest --json
```

The dry run returned offsets `[0,157,364]` and `changed:false`. The saved 480 × 784 picture matched all 376,320 pixels. Both pairs stayed marked as estimates and the Library tagged the result `estimated`. Going back one pair and returning preserved the second choice.

The offscreen preview and commands used generated pictures. On the installed app, check the panel with a real trackpad drag, arrow keys, Return, all three save choices and Discard. Try slow loading pictures, a floating control and momentum at both display scales.
