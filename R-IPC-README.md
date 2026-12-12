# RStudio context IPC prototype

An experimental local request/reply channel between a Bash controller and a
running RStudio Desktop R session on Linux. No direct JSON edits, external
network service, root privileges or modification of R's global RNG.

## Install

From the extracted directory:

```bash
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/rstudio-context-ipc"
install -m 755 rstudio-context-ipc.sh "$HOME/.local/bin/rstudio-context-ipc"
install -m 644 rstudio-context-listener.R \
  "$HOME/.local/share/rstudio-context-ipc/rstudio-context-listener.R"
```

In the running RStudio console:

```r
# Only necessary if these packages are not installed:
install.packages(c("rstudioapi", "later"))
source("~/.local/share/rstudio-context-ipc/rstudio-context-listener.R")
rstudio_context_ipc$start()
```

From a terminal, with RStudio idle:

```bash
~/.local/bin/rstudio-context-ipc --status
~/.local/bin/rstudio-context-ipc --toggle
~/.local/bin/rstudio-context-ipc --toggle
```

Compare the result with Global Options > Assistant (or Copilot) > project
indexing. Verify that the Copilot agent responds as expected. The reply confirms
IDE preference read-back only, not the agent's indexing or remote service state.

## Hyprland Lua binding

Replace any existing binding on the same combination rather than creating a
second binding. For a permanent binding in your Lua config:

```lua
hl.bind(
  "SUPER + SHIFT + R",
  hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/rstudio-context-ipc"),
  { description = "Toggle RStudio project indexing via IPC" }
)
```

Run `hyprctl reload`. Either Shift key works. The controller also emits a native
Hyprland notification when available. It works without Hyprland in a terminal.

## Protocol

A private directory under `$XDG_RUNTIME_DIR` holds per-session and per-request
mailboxes. Bash publishes a fixed command and UNIX expiration timestamp using an
atomic rename. R checks for pending requests every 250 ms using `later`, normally
when the R console is idle. R atomically claims each request, validates its
command and expiration, reads/writes the native RStudio preference and publishes
a reply. Bash reads only its own reply. `flock` prevents competing controllers.
The request lifetime is 8 seconds; the controller waits approximately 10 seconds.
Unclaimed requests are withdrawn after timeout. Claimed requests with no response
have an unknown outcome; check status rather than repeating a toggle blindly.
Abandoned request mailboxes are cleaned after 5 minutes by the active listener.
Session directories may remain after an abrupt R exit until runtime cleanup;
controllers ignore directories whose PID is no longer live. PID reuse is possible.

The listener selects the current `assistant_indexing_enabled` preference if it
can read a boolean, otherwise `copilot_indexing_enabled`. It does not write other
preferences, change providers or restart R. The setting is user-wide, not a
per-project access control. Project overrides and agent behaviour may differ.
Disabling indexing does not retract already transmitted data or stop ordinary
inline completions. No cryptographic authentication is provided against other
processes running as the same user. The private directory prevents ordinary
cross-user access; request IDs correlate messages, not identities.

## Stop / rollback

Disable indexing explicitly before stopping if desired:

```bash
~/.local/bin/rstudio-context-ipc --off
```

In RStudio:

```r
rstudio_context_ipc$stop()
```

Stopping the listener does not change the indexing preference. Stop it before
sourcing the R file again. A new R session requires starting the listener again.
No automatic `.Rprofile` changes are made. Remove the Hyprland binding if desired.

## Validation

Bash syntax and controller request/response, toggling, explicit on/off, multiple
listener refusal, concurrent request refusal, missing listener and unclaimed
request timeout were tested with a simulated listener. R and RStudio were not
available in the test environment, so native IDE and Copilot integration and
Hyprland notifications require testing on the target machine.
