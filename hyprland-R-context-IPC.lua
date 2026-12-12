-- ---------------------------------------------------------------------------
-- RStudio - Toggle project context via inter-process communication
-- ---------------------------------------------------------------------------

hl.bind(
  "SUPER + SHIFT + R",
  hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/rstudio-context-ipc"),
  { description = "Toggle RStudio project indexing via IPC" }
)
