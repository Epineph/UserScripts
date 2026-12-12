#!/usr/bin/env bash

mkdir -p "$HOME/.local/bin"
mkdir -p "$HOME/.local/share/rstudio-context-ipc"

install -m 755 rstudio-context-ipc.sh \
  "$HOME/.local/bin/rstudio-context-ipc"

install -m 644 rstudio-context-listener.R \
  "$HOME/.local/share/rstudio-context-ipc/rstudio-context-listener.R"
install -m 755 "$(pwd)/R-IPC-README.md" \ 
  "$(pwd)/../R-IPC/README.md" # This should be at 
                              # ~/my_repos/R-IPC/README.md, I think?
