# What a hostile file, link or page can do

Tried on 2026-12-25 against a signed development build in its own home, with made files and a loopback host. Every fix below was repeated on the fixed build.

## Broke, now fixed

| Tried | What happened | Now |
| --- | --- | --- |
| A 1.2 MB PNG claiming 100,000 by 100,000 pixels | Import, text and look each took 15 to 17 seconds and 9.5 GB of memory | Refused from the header in 0.01 seconds with memory level. The limit is 128 megapixels |
| A 1.6 KB movie whose track points at another movie on the Mac | Shatter opened the other movie, and a trim copied its pixels into a new file | Refused. A movie must hold its own picture and sound. AVFoundation already blocked references to the network |
| An upload reply in XML with nested entities or a costly XPath in the profile | 17 GB of memory, a request that never ended and a resident that could not restart | `xmllint` reads the reply in its own process and is stopped after 3 seconds. Replies that declare entities are refused |
| Terminal codes, bidirectional marks and long text in a server error, file name or window title | Printed raw to the terminal | Printed as `\u001b` and similar. Server errors are cut to 300 bytes |
| Upload links with line breaks, terminal codes or bidirectional marks | Kept in the receipt | Left out with a warning |
| An HTTPS host returning an `http://127.0.0.1` link or deletion link | `share delete` would have called a service on this Mac | Left out with a warning. A loopback uploader can still return loopback links |
| A restored uploader waiting for its credentials, then an .sxcu with the same name | The new file could take its place and send elsewhere | Refused unless it sends to the same host |
| A backup that sets an active uploader | Restored without saying so | `backup check` and `backup restore` name the uploader and host in `uploads` |
| A backup with a huge thumbnail | Accepted | Refused above 4096 pixels a side |
| A sandboxed app calling a Shatter service with a path it cannot read | Nothing asked the person first | The four services are marked `NSRestricted`, so macOS asks before a sandboxed app can use one |
| An agent with MCP and no shell approving its own workflow | It could run any program as the person | `workflow.allow` is refused over MCP. The window and the command still offer it |
| An agent with MCP pressing Allow in the window for the person | The window sent the approval as if the person had pressed it | Requests from MCP cannot press Allow this version or Open, or click while either is showing. MCP also refuses `front` on shares |
| An agent with MCP adding a storage profile, plain FTP included | It could approve FTP, or read any server the person's SSH key opens | `uploader.import` refuses storage over MCP, and MCP cannot press Add, Save copy or Import in the window |
| A shared file renamed on the server, then deleted from its receipt | S3 reported the deletion while the file stayed public under its new name | The receipt follows the rename |
| A password typed into an uploader prompt | A host could echo it into the receipt, and a fallback with the same prompt received it | Prompts named like a credential are masked in the window, left out of replies and receipts, and never sent to two hosts |
| A folder upload over a copied capture folder | The original under the edit was sent | Refused |
| An uploader template with 250,000 separators | Ten seconds of processor time | 0.08 seconds |
| Words from a picture, title, code or server that read like instructions | Nothing marked them | These replies start with `outside`, MCP says the same in its instructions and tool description, and so does the skill |
| A window title with 400 letters, a leading dot or dash, or control characters in a `%t` name | Saving was refused, so a page could block it | Cleaned and shortened |
| A web page calling the development mock host | Any page could send it requests | Requests with an `Origin` or another `Host` get 403 |

## Held

- 1,300 pictures and movies with damaged headers and bodies, seeds 26 and 27, through import, text, codes, metadata, conversion and effects: no crash, no hang, 233 MB of memory at the end.
- Oversized colour profiles and text chunks, a GIF with 5,000 frames, a movie with 60,000 frames, SVG and playlists named as pictures or movies. None reached the network.
- Backups with parent paths, absolute paths, links, pipes, names that differ only by case, records or marks that point outside, Keychain references, a wrong digest, and approvals. Workflows from a backup that share or run a program wait for approval. 150 damaged archives did no harm.
- `shatter://` links open a capture, a page or the overlay and nothing else. Queries, extra parts, escapes and 100,000 letters were refused.
- Regular expressions stop after a quarter of a second. Replies stop at 2 MB. Redirects cannot take credentials or a body to another host. File names and headers cannot add lines to a request.
- Watched folders skip links, pipes and folders. A folder swapped for a link stops being watched.
- The socket survives three million nested brackets, binary, 9 MB lines and repeated keys. Home, run folder and socket are open only to their owner, and nothing listens on TCP, so another user or a web page has no way in.
- The macOS app sandbox allows a socket only in `/private/var/run`, the app's container and its groups. The same rule in `sandbox-exec` got "Operation not permitted" on the socket and the settings.
- The log holds a time, a request name and an outcome. The crash report on this Mac held function names and no words.

## Accepted

- Any program running as the person, outside the sandbox, can ask Shatter for the screen, or start the installed app with another home. That is how agents use it. The socket cannot tell a welcome program from an unwelcome one, and a prompt for each request would end unattended use. The log shows each request.
- A page can offer `shatter://overlay`. The browser asks first. If someone lets a site always open it, the site can freeze the screen into the overlay until Escape. It gets nothing back.
- Another app can claim the same bundle ID or the `shatter` link. macOS ties the screen permission and Keychain items to the signing team, and a link carries nothing private.
- A hard link in a watched folder looks like a normal file, so it is imported.
- An agent may ignore the `outside` mark. Its own approval rules are the last guard, and an agent that may use Shatter can also share.
- A person who restores a stranger's backup takes its settings and uploader. The check names the host, and replaced files stay in the trash.

## Not proven live

- The macOS question for a restricted service. Services belong to the installed app's bundle ID, so trying it would have used the real one. The key is in the signed bundle and Apple documents the behaviour.
- The dropped loopback link from an HTTPS host. The test host is loopback, where such links are allowed.
