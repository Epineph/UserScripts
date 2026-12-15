# Console builds with all available CPUs

`tty-ionice.sh` runs a command on a spare Linux virtual console with
`ionice -c 2 -n 0`, as your normal user. It returns to the previous console
and reports the workload's exit status. Hyprland and SDDM keep running.

It now detects the available logical CPUs on every invocation and requests
that many parallel build jobs. On this host the detected count is **16**.
Inherited `OMP_NUM_THREADS` and `OMP_THREAD_LIMIT` do not reduce the count.
CPU affinity and operating system limits still apply; the count is not
hard-coded.

## Usage

Run these from a local desktop terminal, without prefixing `sudo`:

```bash
# Inspect the plan without switching consoles or running the workload.
tty-ionice --dry-run -- cargo build --bins -j 2
tty-ionice --dry-run -- yay -Syyu --noconfirm

# Build local Rust binaries using every available CPU job slot.
tty-ionice -- cargo build --bins
tty-ionice -- cargo +nightly build --release --bins

# AUR source builds receive temporary parallelism settings.
tty-ionice -- yay -Syyu --noconfirm
tty-ionice -- yay -S example-package --mflags '--nocheck'

# Either build-project CMake backend uses the same CPU count.
tty-ionice -- build-project -D "$HOME/src/project"
tty-ionice -- build-project -D "$HOME/src/project" --ninja

# Explicit lower job limits are replaced.
tty-ionice -- cmake --build build --parallel 2
tty-ionice -- ninja -C build -j 2
tty-ionice -- make -C "$HOME/src/project" --jobs=1

# Direct makepkg builds also receive assignments after their config loads.
tty-ionice -- makepkg -si
```

Use `./tty-ionice.sh` and `./build-project.sh` for the workspace copies.
`cargo build --bins` builds the current project; Cargo does not accept a
trailing `.` as a project directory. Change directory first or pass
`--manifest-path /path/to/Cargo.toml`.

## How the settings work

The child environment explicitly receives the following values after the
`sudo`/`runuser` handoff. These settings affect the workload and its children;
the calling shell and configuration files are not edited.

| Setting | Value on this host | Purpose |
| --- | --- | --- |
| `MAKEFLAGS` | `-j16` | GNU Make and recursive builds |
| `CARGO_BUILD_JOBS` | `16` | Cargo configuration default |
| `CMAKE_BUILD_PARALLEL_LEVEL` | `16` | CMake build default |
| `TTY_IONICE_JOBS` | `16` | Share the detected count with build-project |

Inherited `GNUMAKEFLAGS`, `MFLAGS` and `CARGO_MAKEFLAGS` are removed from the
workload environment so stale flags or an old jobserver do not constrain it.
The existing `MAKEFLAGS` value is replaced with the detected job count.

Direct Cargo build subcommands, Make, Ninja and `cmake --build` also receive
explicit job arguments. Conflicting `-j`, `--jobs` and `--parallel` forms are
replaced, including CMake's native build arguments after `--`. Cargo's
program/test arguments after `--` and Ninja subtool arguments stay intact.
Cargo commands such as `fmt`, and CMake configure commands, receive the
environment settings without an unsupported build jobs argument.

Yay receives a single `--mflags` value containing its existing makepkg flags
followed by temporary `NAME=value` assignments. makepkg applies these after
loading its normal configuration, including custom configuration files.
The wrapper preserves an explicit `--mflags` value, or reads saved flags with
the read-only `yay -Pg` query when launching. A dry run uses a clearly marked
placeholder for saved flags and never invokes Yay. `--save` is rejected to
prevent persisting the temporary overrides. A standalone `--` inside
`--mflags` is unsupported because it hides subsequent makepkg options.

`build-project.sh` reuses the wrapper's count, or detects the CPUs itself.
Its CMake, Ninja, Make, Autotools, Perl/Make and Cargo paths now pass explicit
job counts for both build and install steps. Python, Node and other backends
inherit the environment settings; their own implementations determine
whether these settings apply.

## Limits and existing build behavior

The job count sets the maximum concurrency. Dependency chains, linking,
configuration and other serial work can leave CPUs idle. A wrapper cannot
turn an arbitrary sequential program into a parallel one. Commands inside
shell strings, `env` wrappers and unknown tools inherit the environment, but
their explicit internal arguments are not rewritten.

A PKGBUILD can disable `MAKEFLAGS` with `options=(!makeflags)`, set its own
environment, use explicit serial build arguments, or select an unsupported
backend. Such package-specific choices can override these defaults.
Repository packages downloaded by Yay do not need local compilation.

`build-project` still installs under `$HOME/bin`, still supplies its existing
vcpkg toolchain path, and `--ninja` still clears an existing `build` directory
before reconfiguring. Those existing project-specific choices are unchanged.

Requirements: Arch/Linux, Bash, coreutils (`env`, `nproc`), util-linux
(`ionice`, `runuser`), kbd (`openvt`) and sudo. Reading Yay's saved flags also
requires `/usr/bin/python3`.

## Verification

```bash
bash -n tty-ionice.sh build-project.sh
shellcheck tty-ionice.sh build-project.sh
shfmt -i 2 -d tty-ionice.sh build-project.sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v
ruff check --no-cache tests/test_parallelism.py
```

The tests exercise real temporary Make/Ninja/CMake builds, an offline Cargo
build, read-only Yay configuration, and makepkg source metadata processing.
They also use command-recording fixtures to cover build-project's build and
install calls. They do not switch VTs, run sudo, upgrade packages, install
software or build a real AUR package.

Primary references:
[Cargo jobs and CLI precedence](https://doc.rust-lang.org/cargo/reference/config.html#buildjobs),
[CMake build parallelism](https://cmake.org/cmake/help/latest/envvar/CMAKE_BUILD_PARALLEL_LEVEL.html),
[Ninja command options](https://ninja-build.org/manual.html#_running_ninja),
[makepkg variable assignments](https://man.archlinux.org/man/makepkg.8.en),
[Yay makepkg options](https://github.com/Jguer/yay/blob/next/doc/yay.8).
