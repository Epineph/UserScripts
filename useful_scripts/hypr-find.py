#!/usr/bin/env python3
"""Locate, visit and summon Hyprland windows without a background service."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


# -----------------------------------------------------------------------------
# IPC: use argv, never interpolate window titles into a shell or Lua expression.
# -----------------------------------------------------------------------------
def ctl(*args, json_output=False):
  result = subprocess.run(
    ["hyprctl", *( ["-j"] if json_output else []), *args],
    capture_output=True, text=True, timeout=10,
  )
  output = result.stdout.strip()
  if result.returncode or re.search(
    r"(?im)^(error|invalid|unknown|failed|no such)", output
  ):
    raise RuntimeError(result.stderr.strip() or output or "hyprctl failed")
  return json.loads(output) if json_output else output


def lua_string(value):
  # Lua accepts these decimal escapes for every UTF-8 byte.
  return '"' + ''.join(f"\\{b:03d}" for b in str(value).encode()) + '"'


def action(kind, value, window=None):
  if USE_LUA:
    val = lua_string("address:" + value if kind == "window" else value)
    if kind == "move":
      expr = ("hl.dsp.window.move({workspace=" + val + ",window="
              + lua_string("address:" + window) + ",follow=false})")
    else:
      field = {"window": "window", "monitor": "monitor",
               "workspace": "workspace"}[kind]
      expr = "hl.dsp.focus({" + field + "=" + val + "})"
    ctl("eval", "hl.dispatch(" + expr + ")")
  else:
    dispatcher = {"window": "focuswindow", "monitor": "focusmonitor",
                  "workspace": "workspace", "move": "movetoworkspacesilent"}
    if kind == "move":
      value = f"{value},address:{window}"
    elif kind == "window":
      value = "address:" + value
    ctl("dispatch", dispatcher[kind], str(value))


def workspace_selector(workspace):
  if workspace["id"] > 0:
    return str(workspace["id"])
  if workspace["name"].startswith("special"):
    raise RuntimeError("Special workspaces are listed but not navigated here.")
  return "name:" + workspace["name"]


def clean(value):
  return ''.join(c if c.isprintable() else ' ' for c in str(value))


def label(window, monitors):
  monitor = next((m["name"] for m in monitors
                  if m["id"] == window["monitor"]), "disconnected")
  return (f"{window['address']}  {monitor}  "
          f"ws:{clean(window['workspace']['name'])}  "
          f"{clean(window.get('class', ''))}  {clean(window.get('title', ''))}")


def choose(windows, monitors, args):
  query = args.query.casefold()
  candidates = [w for w in windows if (
    w["address"] == args.address if args.address else
    query in (w.get("class", "") + " " + w.get("title", "")).casefold()
  )]
  if not candidates:
    raise RuntimeError("No matching window. Use 'hypr-find list'.")
  if len(candidates) == 1:
    return candidates[0]
  lines = [label(w, monitors) for w in candidates]
  if not args.pick:
    raise RuntimeError("Several windows match; use --pick or --address:\n"
                       + '\n'.join(lines))
  menu = shutil.which("wofi") or shutil.which("rofi")
  if menu:
    command = [menu, "--dmenu", "--prompt", "Window"] if (
      Path(menu).name == "wofi"
    ) else [menu, "-dmenu", "-i", "-p", "Window"]
  elif shutil.which("fzf") and sys.stdin.isatty():
    command = ["fzf", "--prompt=Window> "]
  else:
    raise RuntimeError("--pick needs wofi/rofi, or fzf inside a terminal.")
  result = subprocess.run(command, input='\n'.join(lines), text=True,
                          stdout=subprocess.PIPE)
  selected = result.stdout.strip()
  if result.returncode or not selected:
    raise SystemExit(0)
  if selected not in lines:
    raise RuntimeError("Choose an existing entry from the menu.")
  chosen = candidates[lines.index(selected)]
  live = ctl("clients", json_output=True)
  if not any(w["address"] == chosen["address"] for w in live):
    raise RuntimeError("That window closed while the menu was open.")
  return chosen


# -----------------------------------------------------------------------------
# A bookmark records visible normal workspaces and focus, not window positions.
# State belongs to this compositor session and is serialized with flock.
# -----------------------------------------------------------------------------
def snapshot(monitors):
  if any(m.get("specialWorkspace", {}).get("id", 0) for m in monitors):
    raise RuntimeError("Close visible special workspaces before saving a view.")
  return {
    "monitors": [{"name": m["name"], "workspace": m["activeWorkspace"]}
                 for m in monitors],
    "focus": next(m["name"] for m in monitors if m.get("focused")),
    "window": ctl("activewindow", json_output=True).get("address"),
  }


def write_state(state):
  temp = STATE.with_suffix(".tmp")
  temp.write_text(json.dumps(state), encoding="utf-8")
  temp.replace(STATE)


def restore(saved, monitors, windows):
  names = {m["name"] for m in monitors}
  if any(m["name"] not in names for m in saved["monitors"]):
    raise RuntimeError("Monitor setup changed. Save a new view with 'mark'.")
  workspaces = ctl("workspaces", json_output=True)
  for item in saved["monitors"]:
    ws = item["workspace"]
    if any(w["id"] == ws["id"] and w["monitor"] != item["name"]
           for w in workspaces):
      raise RuntimeError("A saved workspace changed monitor. Save a new view.")
  for item in saved["monitors"]:
    action("monitor", item["name"])
    action("workspace", workspace_selector(item["workspace"]))
  action("monitor", saved["focus"])
  valid = {m["workspace"]["id"] for m in saved["monitors"]}
  if any(w["address"] == saved["window"] and
         w["workspace"]["id"] in valid for w in windows):
    action("window", saved["window"])


def explore(directory):
  """Keep the initial view in memory, separate from the mark/back bookmark."""
  if not sys.stdin.isatty():
    raise RuntimeError("Run 'explore' interactively in a terminal.")
  with (directory / "lock").open("a") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    initial = snapshot(ctl("monitors", json_output=True))
  print("Exploring. Browse workspaces, then return to this terminal.")
  print("Type b, back, q or quit and press Enter to restore the initial view.")
  print("Ctrl+C or Ctrl+D also returns. Input here does not execute commands.")
  try:
    while True:
      reply = input("explore> ").strip().casefold()
      if reply in {"b", "back", "q", "quit"}:
        break
      if reply:
        print("Use b, back, q or quit to finish exploring.")
  except (EOFError, KeyboardInterrupt):
    print()
  finally:
    # Never hold the IPC lock while waiting for input: goto/back remain usable
    # from keybindings and other terminals throughout the exploration session.
    with (directory / "lock").open("a") as lock:
      fcntl.flock(lock, fcntl.LOCK_EX)
      restore(initial, ctl("monitors", json_output=True),
              ctl("clients", json_output=True))
  print("Restored the initial workspace view.")


def main():
  parser = argparse.ArgumentParser(
    description=__doc__,
    epilog="Matches are literal, case-insensitive class/title substrings. "
           "Ambiguous matches require --pick or --address. "
           "explore waits for b/back/q/quit, then restores its initial view. "
           "back restores views, not moved windows. No daemon is needed.",
  )
  parser.add_argument("command", choices=[
    "list", "goto", "summon", "mark", "back", "previous", "explore",
  ])
  parser.add_argument("query", nargs="?", default="")
  parser.add_argument("--pick", action="store_true", help="select a match")
  parser.add_argument("--address", help="select an exact window address")
  parser.add_argument("--monitor", default="here",
                      help="summon destination: here, other, or monitor name")
  args = parser.parse_args()
  if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
    raise RuntimeError("Run this command inside your Hyprland session.")
  global USE_LUA, STATE
  version = ctl("version", json_output=True).get("version", "")
  match = re.search(r"(\d+)\.(\d+)", version)
  if not match:
    raise RuntimeError("Cannot detect Hyprland version: " + version)
  USE_LUA = tuple(map(int, match.groups())) >= (0, 55)
  session = hashlib.sha256(
    os.environ["HYPRLAND_INSTANCE_SIGNATURE"].encode()
  ).hexdigest()[:16]
  directory = Path(os.environ.get("XDG_RUNTIME_DIR", f"/tmp")) / (
    f"hypr-find-{os.getuid()}-{session}"
  )
  directory.mkdir(mode=0o700, exist_ok=True)
  if directory.is_symlink() or directory.stat().st_uid != os.getuid():
    raise RuntimeError("Unsafe state directory.")
  directory.chmod(0o700)
  STATE = directory / "view.json"
  if args.command == "explore":
    explore(directory)
    return
  monitors = ctl("monitors", json_output=True)
  windows = [w for w in ctl("clients", json_output=True)
             if w.get("mapped", True)]
  if args.command == "list":
    for window in sorted(windows, key=lambda w: (
      w["monitor"], w["workspace"]["id"], w.get("class", "")
    )):
      if args.query.casefold() in label(window, monitors).casefold():
        print(label(window, monitors))
    return
  chosen = choose(windows, monitors, args) if args.command in (
    "goto", "summon"
  ) else None
  with (directory / "lock").open("a") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    # Menus can outlive a workspace switch: capture the destination afterward.
    monitors = ctl("monitors", json_output=True)
    if args.command == "previous":
      action("workspace", "previous_per_monitor")
    elif args.command == "mark":
      write_state(snapshot(monitors))
    elif args.command == "back":
      if not STATE.exists():
        raise RuntimeError("No saved view. Use 'mark' or 'goto' first.")
      current = snapshot(monitors)
      restore(json.loads(STATE.read_text()), monitors,
              ctl("clients", json_output=True))
      write_state(current)
    elif args.command == "goto":
      workspace_selector(chosen["workspace"])
      write_state(snapshot(monitors))
      action("window", chosen["address"])
    else:
      focused = next(m for m in monitors if m.get("focused"))
      if args.monitor == "here":
        destination = focused
      else:
        matches = [m for m in monitors if (
          m["name"] != focused["name"] if args.monitor == "other" else
          m["name"] == args.monitor
        )]
        if len(matches) != 1:
          raise RuntimeError("Choose a connected monitor by its exact name.")
        destination = matches[0]
      if destination.get("specialWorkspace", {}).get("id", 0):
        raise RuntimeError("Close the destination's special workspace first.")
      action("move", workspace_selector(destination["activeWorkspace"]),
             chosen["address"])
      # On another monitor, deliver silently and retain the current focus.
      if destination["name"] == focused["name"]:
        action("window", chosen["address"])


if __name__ == "__main__":
  try:
    main()
  except (RuntimeError, OSError, ValueError, StopIteration,
          subprocess.TimeoutExpired) as error:
    print(f"hypr-find: {error}", file=sys.stderr)
    sys.exit(1)
