# Private words

On 2026-12-26 the signed development app covered every ink pixel of 240 out of 240 ordinary values, up from 107. It also covered all 210 harder values, up from 69. Of 100 similar-looking values that should stay, 60 got covered before and none after. One label lost part of its colon in both runs. See [#72](https://github.com/wlkr-si/shatter/issues/72) and the [pattern names and review fields](../docs/edit.md#private-words).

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
