# Install dependencies (only required once).
install.packages(c("rstudioapi", "later"))

# Load the listener.
source("~/.local/share/rstudio-context-ipc/rstudio-context-listener.R")

# Start listening.
rstudio_context_ipc$start()
