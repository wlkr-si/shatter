# Shatter

A macOS capture app for people and agents: capture, understand, mark up, compare and share anything on screen, with one hotkey or one command. The goal is everything ShareX does that makes sense on a Mac.

Read [docs/architecture.md](docs/architecture.md) before changing code, [docs/edit.md](docs/edit.md) before touching annotations, and [wiki/index.md](wiki/index.md) before a decision.

- **Open source.** Shatter is MIT licensed and public. Commits, issues and comments are all public, so keep home folder paths and private details out of each. Bundle only code and artwork whose license allows it inside an MIT app. GPL work stays out, ShareX's icons included.
- **Clean room.** ShareX is GPL-3.0. Use only its public documentation and what the program visibly does. Never open, search or copy its source or assets, or a fork of it. Anomaly's clip has no licence, so read it for ideas and copy nothing.
- **Languages.** Decisions, state, files, requests and commands are Blood. `native/*.m` is thin Objective-C that calls Apple frameworks and decides nothing. `app/` is Rust and Rune, only for the window. Look for a Blood or Rune package before writing your own.
- **One core.** Everything a person can do is a request to the engine, a command and an entry in `describe`, in the same change. The window only sends requests.
- **Agent rules** are in `~/.body/rules/agent-operable.md`: `--json` everywhere, named refusals with their own exit codes, `--dry-run`, trash instead of deletion, no prompts, bounded waits, nothing takes focus without `--front`. `~/dev/wlkr-si/body` is the worked example.
- **Permission belongs to Shatter.** Only the resident inside a signed Shatter.app touches ScreenCaptureKit. Never run a capture straight from a terminal, never reset a privacy setting, never change the bundle ID, the Apple Development identity, `--options runtime` or the team-pinned requirement in `tools/bundle`. Use ScreenCaptureKit, never `CGWindowListCreateImage`. Never ask for a second permission unless the person turned on the feature that needs it.
- **Files are first class.** Every step after capture must work on an image or video file through the same code, so work can be proven when the screen cannot be captured.
- **Originals are never changed.** Edits are a list beside the original. Anything shared is rendered fresh, so covered pixels are gone and the original's metadata is left out.
- **Network and secrets.** Uploads use NSURLSession and secrets live in Keychain, never in files, logs, errors or arguments. Never use Blood's `tls`. Never upload to a public host while testing; use `tools/mock-host`.
- **Privacy.** Never commit a picture of the real screen, a home folder path, or a real person's text. Make pictures from `examples/`.
- No comments in code. No automated test suites. Prove work on the real app with command output or a picture.
- For capture changes, run a fresh first-use pass through the Mac controls. Follow mouse-down, drag and release from the AppKit view to the resulting picture. A successful command alone missed a broken mouse path.
- Include a floating app panel over a larger window in selection trials. Check the initial highlight, a click inside, a click just outside and a drag across the edge.
- Make the everyday capture, markup and handoff fast and easy first. Leave fine tuning, including privacy warning thresholds, until that flow feels right.
- After a run, keep the result and how to reproduce it. Remove disposable test homes, generated pictures, recordings and duplicate exports once checked. Don’t archive bulk test output. Protect originals, deliverables and rollback copies.
- Try things in your own home: `tools/dev up` starts your build beside the installed one. Only `tools/install` touches `/Applications/Shatter.app`.
- Keep the working desktop clear. Even an inactive macOS window can rearrange a tiled workspace. Use `tools/dev up --no-keys` and file examples. Use `shot` for a single pass, or `tools/dev window show --json` for a session and check `offscreen` is true. Close the session when done. Never open a desktop window, switch Spaces or use `--front` during agent trials unless the person asks for that live check.
- Heavy builds go through `tools/slot`, which allows two at a time and stops below 5% free on the build volume. Measure the bundle and build files separately. Keep temporary batch limits out of normal builds. Land with `tools/land`, which checks, rebases and pushes to `main`.
- Use plain words in the interface. No helper text to explain a confusing screen, no ornaments, no ticket notches or dashed dividers. Give every control a plain, lasting key.
