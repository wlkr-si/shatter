# First agent trial

The 2026-12-25 trial started with the installed `575a70e` build. The first pass used the installed help, skill, command descriptions and replies. It used an isolated library and named clipboard. Live captures stayed in private scratch and were deleted. A generated picture with a fictional email supplied the saved examples.

| Task | Baseline calls | Replay calls | Result |
| --- | ---: | ---: | --- |
| Capture a window by app name or capture an area | 1 each | 1 each | Finder and a 320 × 120-point region at 2× |
| Read text and locate the email | 2 | 2 | Finder OCR returned 89 lines. The sample gave an email box |
| Redact the email | 1 | 1 | A solid cover hid the address in a flattened image |
| Place an arrow on a word | 2 | 1 | The first build asked for start coordinates |
| Place a numbered step and undo it | 2 | 2 | Step 1 appeared and undo removed that step |
| Export, compare and use Desktop | 1 each | 1 each | Both installed builds wrote a Desktop PNG that matched the folder export |
| Copy a picture and read it back | 2 | 2 | The named board returned a byte-identical image |
| Find the capture by a word | 1 | 1 | Search for Lantern returned the indexed sample |
| Record an area for five seconds and turn it into a GIF | 2 | 2 | Both yielded a 240 × 90 GIF under 250,000 bytes |
| Pin and unpin | 2 | 2 | Both ended with an empty pin list |
| Create a three-step workflow and run it on a file | 2 | 2 | Read, redact and export each returned a result |
| Capture and read over MCP | 2 | 2 | Both operations returned successfully |

Counts exclude discovery, verification and cleanup. The separate import, read, email match, redact, arrow, step and export actions took eight calls with one retry. The replay took seven separately or one with `prepare`. That command also worked on a live, non-activating sample window. The five forced error cases took eleven calls to fail and recover in the first build and ten in the replay. The arrow usage error now lists all four coordinates in one reply.

## Gaps

- A compare call with only one input directs the agent back to the catalog. The trial reported this on [issue #14](https://github.com/wlkr-si/shatter/issues/14).
- OCR returned an empty result on a region with no readable text. OCR can also miss sensitive text. Check a flattened result before sharing. The library keeps the original and its indexed text.
- The command catalog lists every public request name and CLI syntax. Common capture and read requests include targeted JSON examples. Other requests may still need help translating CLI switches into JSON.
- The trial proved an existing Desktop grant on this Mac. It did not exercise a fresh permission grant or public uploads.
- The recorded Shatter walkthrough is still to come.
