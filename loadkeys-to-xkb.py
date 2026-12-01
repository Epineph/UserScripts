#!/usr/bin/env python3
"""Compile a small loadkeys-like mapping file into a Hyprland XKB keymap.

Examples:
  python3 loadkeys-to-xkb.py ~/.config/xkb/heini.keys
  python3 loadkeys-to-xkb.py ~/.config/xkb/heini.keys --layout dk
  python3 loadkeys-to-xkb.py ~/.config/xkb/heini.keys --variant nodeadkeys

The Linux console keycodes in the input file are translated to XKB key names.
Normal and Shift symbols come from the selected base layout. AltGr and
Control+Alt are aliases for the specified third-level symbol.
"""

from __future__ import annotations

import argparse
import ctypes
import ctypes.util
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
from datetime import datetime

# ---------------------------------------------------------------------------
# Input format and XKB type
# ---------------------------------------------------------------------------

LINE = re.compile(
  r"^(altgr|control\s+alt|ctrl\s+alt)\s+keycode\s+"
  r"([0-9]+)\s*=\s*([^\s]+)$",
  re.IGNORECASE,
)
ALIASES = {"<": "less", ">": "greater", "\\": "backslash", "~": "asciitilde"}
TYPE = '''\ttype "HEINI_PUNCT" {
\t\tmodifiers = Shift+LevelThree+Control+Mod1;
\t\tmap[None] = Level1;
\t\tmap[Shift] = Level2;
\t\tmap[LevelThree] = Level3;
\t\tmap[Shift+LevelThree] = Level4;
\t\tmap[Control+Mod1] = Level3;
\t\tmap[Shift+Control+Mod1] = Level4;
\t\tlevel_name[Level1] = "Base";
\t\tlevel_name[Level2] = "Shift";
\t\tlevel_name[Level3] = "Symbol";
\t\tlevel_name[Level4] = "Shift+Symbol";
\t};
'''


class XkbNames(ctypes.Structure):
  _fields_ = [
    ("rules", ctypes.c_char_p),
    ("model", ctypes.c_char_p),
    ("layout", ctypes.c_char_p),
    ("variant", ctypes.c_char_p),
    ("options", ctypes.c_char_p),
  ]


class Xkb:
  """Only the libxkbcommon functions needed for this generator."""

  def __init__(self) -> None:
    libname = ctypes.util.find_library("xkbcommon")
    if not libname:
      raise ValueError("libxkbcommon is missing")
    self.lib = ctypes.CDLL(libname)
    lib = self.lib
    lib.xkb_context_new.argtypes = [ctypes.c_int]
    lib.xkb_context_new.restype = ctypes.c_void_p
    lib.xkb_context_unref.argtypes = [ctypes.c_void_p]
    lib.xkb_keymap_new_from_names.argtypes = [
      ctypes.c_void_p, ctypes.POINTER(XkbNames), ctypes.c_int
    ]
    lib.xkb_keymap_new_from_names.restype = ctypes.c_void_p
    lib.xkb_keymap_new_from_string.argtypes = [
      ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_int
    ]
    lib.xkb_keymap_new_from_string.restype = ctypes.c_void_p
    lib.xkb_keymap_unref.argtypes = [ctypes.c_void_p]
    lib.xkb_keymap_get_as_string.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.xkb_keymap_get_as_string.restype = ctypes.c_void_p
    lib.xkb_keymap_key_get_name.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
    lib.xkb_keymap_key_get_name.restype = ctypes.c_char_p
    lib.xkb_keymap_key_get_syms_by_level.argtypes = [
      ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32,
      ctypes.c_uint32, ctypes.POINTER(ctypes.POINTER(ctypes.c_uint32))
    ]
    lib.xkb_keymap_key_get_syms_by_level.restype = ctypes.c_int
    lib.xkb_keysym_from_name.argtypes = [ctypes.c_char_p, ctypes.c_int]
    lib.xkb_keysym_from_name.restype = ctypes.c_uint32
    lib.xkb_keysym_get_name.argtypes = [
      ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t
    ]
    lib.xkb_keysym_get_name.restype = ctypes.c_int
    self.ctx = lib.xkb_context_new(0)
    if not self.ctx:
      raise ValueError("Could not create an XKB context")

  def close(self) -> None:
    self.lib.xkb_context_unref(self.ctx)

  def base_map(self, layout: str, variant: str, options: str) -> int:
    names = XkbNames(
      b"evdev", b"pc105", layout.encode(), variant.encode(),
      options.encode()
    )
    result = self.lib.xkb_keymap_new_from_names(
      self.ctx, ctypes.byref(names), 0
    )
    if not result:
      raise ValueError(f"Cannot compile base layout {layout!r}")
    return result

  def keysym_name(self, symbol: int) -> str:
    buf = ctypes.create_string_buffer(128)
    if self.lib.xkb_keysym_get_name(symbol, buf, len(buf)) < 1:
      raise ValueError(f"Cannot name XKB symbol {symbol}")
    return buf.value.decode("ascii")

  def normal_symbols(self, keymap: int, console_code: int) -> tuple[str, str, str]:
    # The evdev XKB keycode is the Linux input keycode plus eight.
    xkb_code = console_code + 8
    name = self.lib.xkb_keymap_key_get_name(keymap, xkb_code)
    if not name:
      raise ValueError(f"Unknown Linux console keycode: {console_code}")
    symbols = []
    for level in (0, 1):
      ptr = ctypes.POINTER(ctypes.c_uint32)()
      count = self.lib.xkb_keymap_key_get_syms_by_level(
        keymap, xkb_code, 0, level, ctypes.byref(ptr)
      )
      if count != 1:
        raise ValueError(
          f"Keycode {console_code} requires exactly one symbol at "
          f"base and Shift levels (level {level + 1} has {count})"
        )
      symbols.append(self.keysym_name(ptr[0]))
    return name.decode("ascii"), symbols[0], symbols[1]

  def validate_symbol(self, name: str) -> None:
    if not self.lib.xkb_keysym_from_name(name.encode(), 0):
      raise ValueError(f"Unknown XKB keysym: {name!r}")

  def check_keymap(self, source: str) -> None:
    compiled = self.lib.xkb_keymap_new_from_string(
      self.ctx, source.encode(), 1, 0
    )
    if not compiled:
      raise ValueError("Generated XKB keymap failed to compile")
    self.lib.xkb_keymap_unref(compiled)

  def keymap_text(self, keymap: int) -> str:
    ptr = self.lib.xkb_keymap_get_as_string(keymap, 1)
    if not ptr:
      raise ValueError("Could not serialize the base XKB keymap")
    try:
      return ctypes.string_at(ptr).decode("utf-8")
    finally:
      ctypes.CDLL(None).free.argtypes = [ctypes.c_void_p]
      ctypes.CDLL(None).free(ptr)


def read_mappings(path: Path) -> dict[int, str]:
  """Collect keycodes; both accepted modifier spellings must agree."""
  parsed: dict[int, str] = {}
  for number, raw in enumerate(path.read_text().splitlines(), 1):
    line = raw.split("#", 1)[0].strip()
    if not line:
      continue
    match = LINE.fullmatch(line)
    if not match:
      raise ValueError(f"{path}:{number}: invalid mapping: {raw!r}")
    code = int(match.group(2))
    symbol = ALIASES.get(match.group(3), match.group(3))
    if code in parsed and parsed[code] != symbol:
      raise ValueError(
        f"{path}:{number}: AltGr and Control+Alt for keycode "
        f"{code} must produce the same symbol"
      )
    parsed[code] = symbol
  if not parsed:
    raise ValueError(f"No mappings found in {path}")
  return parsed


def add_before_section_end(text: str, section: str, addition: str) -> str:
  start = re.search(rf'(?m)^xkb_{section}\b[^\n]*\{{$', text)
  if not start:
    raise ValueError(f"Generated keymap lacks xkb_{section} section")
  end = re.search(r"(?m)^};$", text[start.end():])
  if not end:
    raise ValueError(f"Generated xkb_{section} section is unterminated")
  pos = start.end() + end.start()
  return text[:pos] + addition + text[pos:]


def build(xkb: Xkb, mappings: dict[int, str],
          layout: str, variant: str, options: str) -> str:
  base = xkb.base_map(layout, variant, options)
  try:
    output = xkb.keymap_text(base)
    output = add_before_section_end(output, "types", TYPE)
    for code, symbol in sorted(mappings.items()):
      xkb.validate_symbol(symbol)
      key, normal, shifted = xkb.normal_symbols(base, code)
      # The compiled keymap contains one line per key in xkb_symbols.
      pattern = re.compile(rf"(?m)^\s*key <{re.escape(key)}>\s*\{{[^\n]*\}};$")
      replacement = (
        f'\tkey <{key}> {{ type[Group1] = "HEINI_PUNCT", '
        f'[ {normal}, {shifted}, {symbol}, {symbol} ] }};'
      )
      output, count = pattern.subn(lambda _: replacement, output, count=1)
      if count != 1:
        raise ValueError(f"Cannot find the original <{key}> definition")
    xkb.check_keymap(output)
    return output
  finally:
    xkb.lib.xkb_keymap_unref(base)


def save(path: Path, content: str) -> None:
  path.parent.mkdir(parents=True, exist_ok=True)
  if path.exists() and path.read_text() == content:
    print(f"Already current: {path}")
    return
  if path.exists():
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = path.with_name(f"{path.name}.bak.{stamp}")
    shutil.copy2(path, backup)
    print(f"Backup: {backup}")
  fd, temp = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
  try:
    with os.fdopen(fd, "w") as stream:
      stream.write(content)
    os.chmod(temp, 0o644)
    os.replace(temp, path)
  finally:
    if os.path.exists(temp):
      os.unlink(temp)
  print(f"Wrote: {path}")


def main() -> int:
  parser = argparse.ArgumentParser(
    description="Compile loadkeys-like AltGr mappings into a Hyprland XKB file.",
    epilog=(
      "Example: altgr keycode 39 = asciitilde\n"
      "         control alt keycode 39 = asciitilde\n"
      "After generating, use input { kb_file = /absolute/path/to/file } "
      "in Hyprland and run hyprctl reload."
    ),
    formatter_class=argparse.RawDescriptionHelpFormatter,
  )
  parser.add_argument("input", type=Path, help="Plain-text mapping file")
  parser.add_argument(
    "--output", type=Path,
    default=Path.home() / ".config/xkb/heini-keymap.xkb",
    help="Generated XKB path (default: ~/.config/xkb/heini-keymap.xkb)",
  )
  parser.add_argument("--layout", default="dk", help="Base XKB layout (default: dk)")
  parser.add_argument("--variant", default="", help="Base XKB variant")
  parser.add_argument("--options", default="", help="Base XKB options, comma-separated")
  args = parser.parse_args()
  try:
    if args.input.expanduser().resolve() == args.output.expanduser().resolve():
      raise ValueError("Input and output must be different files")
    mappings = read_mappings(args.input)
    xkb = Xkb()
    try:
      generated = build(xkb, mappings, args.layout, args.variant, args.options)
    finally:
      xkb.close()
    save(args.output.expanduser(), generated)
    return 0
  except (OSError, ValueError) as error:
    print(f"Error: {error}", file=sys.stderr)
    return 1


if __name__ == "__main__":
  raise SystemExit(main())




