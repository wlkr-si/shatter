---
name: shatter
description: Control Shatter, the local Mac capture and markup app, by command.
---

# Shatter

Start with `shatter status --json` and `shatter describe --json`. Send one request with `shatter ask '{"ask":"status"}' --json`. Use --dry-run before making changes.

Ask before capturing someone's screen, recording audio, replacing a clipboard, opening a window in front, or sharing outside the Mac. Use a sample file to try a feature. Leave privacy settings alone.

Keep a file in the library with `shatter import FILE --name NAME --tag TAG --json`. The result includes id, original and thumb.
