# The second macOS dialog

- On 2026-12-25 macOS 27.3 showed "Shatter is requesting to bypass the system private window picker and directly access your screen and audio" once for each separate copy of the app that captured the screen, on top of the Screen Recording permission. Between 21:43 and 23:36 that made 28 dialogs, almost all from development builds in workers' checkouts. Captures went through all the same, so no worker noticed. The privacy log check for PROMPTING does not show these; `log show --predicate 'process == "replayd" AND eventMessage CONTAINS "showAlertWithTitle"'` does.
- The installed copy was asked about once. Reinstalling over the same path did not bring the dialog back (install at 23:36, captures at 23:36 and 23:37, no new dialog).
- In that log the lines ending `:145` are a dialog being shown. Lines ending `:161 user acknowledgement refused` are a person closing one. Shane closed last night's stack between 07:36 and 07:37 on 2026-12-26, which left 30 such lines and no new dialog.
- On 2026-12-26 the `SHATTER_LIVE` override was removed, so a development build has no way to reach the screen.
- Decision: nobody clicks or scripts those dialogs for Shane, and development builds make no live captures. Live proof uses the installed app.
