# SSH and GPG key lifetimes: a practical guide

These tools answer two different questions:

| Question | Tool | What changes? |
|---|---|---|
| How long may this SSH identity stay loaded in an OpenSSH agent? | `ssh-lifetime` | A temporary agent constraint for one identity. |
| Until when is this OpenPGP key or subkey valid? | `gpg-lifetime` | Expiration information in the selected OpenPGP public key. |
| How long does GPG remember my passphrase? | GPG agent configuration | A cache setting; neither wrapper changes it. |

**A Git push and a signed Git commit are different operations.** A push can use
an SSH identity for authentication. A commit can be signed using an OpenPGP
key or an SSH key. You might use both kinds of key in the same workflow.

## 1. Find the key used by this repository

Run these commands **inside the repository**. Repository settings can override
global settings.

```bash
git config --show-origin --get gpg.format || \
  printf 'gpg.format is unset; Git defaults to openpgp.\n'

git config --show-origin --get user.signingkey || \
  printf 'user.signingkey is unset; key selection uses other defaults.\n'

git config --show-origin --get commit.gpgsign || \
  printf 'commit.gpgsign is unset.\n'

git log -1 --show-signature
```

Interpretation:

- `gpg.format=ssh`: Git is configured for SSH signatures. The configured
  signing key may be a path to a public or private key, or a public-key value.
- `gpg.format=openpgp`, or an unset `gpg.format`: Git uses OpenPGP when signing.
- `commit.gpgsign=true`: commits are configured to be signed automatically.
  An explicit `git commit -S` can request signing even if this is unset.
- The last command shows information about the most recent commit, which may
  have been signed with different settings or by someone else.

For an SSH key, compare its public fingerprint with the identities in the
agent:

```bash
ssh-keygen -lf "$HOME/.ssh/id_rsa.pub"
ssh-add -l
```

Replace `id_rsa` with your own key name. A fingerprint is public identifying
information; it is not the private key. Use the private-key path, without
`.pub`, when invoking `ssh-lifetime`.

For an OpenPGP key, list primary and subkey fingerprints:

```bash
gpg --list-secret-keys --keyid-format long \
  --with-fingerprint --with-subkey-fingerprint
```

A primary key is normally shown as `sec`; subkeys are shown as `ssb`. A
signing subkey may be the component actually used to sign a commit. Its expiry
and the primary key's expiry must both be considered.

## 2. Install

Download the two scripts. If your browser saved them in `~/Downloads`, run:

```bash
mkdir -p "$HOME/.local/bin"

install -m 755 "$HOME/Downloads/ssh-lifetime" \
  "$HOME/.local/bin/ssh-lifetime"

install -m 755 "$HOME/Downloads/gpg-lifetime" \
  "$HOME/.local/bin/gpg-lifetime"
```

Adjust the download paths if necessary. This assumes `~/.local/bin` is on your
`PATH`. Check with `command -v ssh-lifetime` and `command -v gpg-lifetime`.
The scripts require Bash, GNU `date`, and respectively OpenSSH or GnuPG.
They can be launched from Zsh: the `#!/usr/bin/env bash` line starts Bash.

Both scripts **preview by default**. Add `--apply` to request the change. They
then ask for confirmation; `--apply --yes` is available for automation. No
passphrase is put on the command line.

## 3. Your SSH experiment

You ran:

```bash
ssh-add -t $(( 60000 * 600 ))
```

The arithmetic is:

```text
60,000 × 600 = 36,000,000 seconds

36,000,000 / 3,600 = 10,000 hours
36,000,000 / 86,400 = 416 days + 16 hours
416 days = 59 weeks + 3 days
```

So OpenSSH reported **59 weeks, 3 days, 16 hours**. That is the requested agent
lifetime, not the expiration date of a GPG key or an SSH certificate.

Calculate the same duration in Bash:

```bash
seconds=$(( 60000 * 600 ))
weeks=$(( seconds / 604800 ))
days=$(( (seconds % 604800) / 86400 ))
hours=$(( (seconds % 86400) / 3600 ))
total_hours=$(( seconds / 3600 ))

printf 'Total: %d seconds = %d hours\n' "$seconds" "$total_hours"
printf 'Breakdown: %d weeks, %d days, %d hours\n' "$weeks" "$days" "$hours"
printf 'Estimated expiry if loaded now: '
date -d "+${seconds} seconds" '+%d.%m.%Y %H:%M:%S %Z (UTC%:z)'
```

This date is relative to the moment the `date` command runs. Since the earlier
`ssh-add` command did not record its load time, this cannot reconstruct the
exact remaining lifetime of that previous addition. `ssh-add -l` lists loaded
identities, but does not normally report their remaining lifetimes.

## 4. Set one SSH identity's lifetime

Replace the path with the private key you actually want:

```bash
# Preview the same 10,000-hour lifetime.
ssh-lifetime --key "$HOME/.ssh/id_rsa" --hours 10000

# Preview 7 calendar days, plus 2 elapsed hours and 15 minutes.
ssh-lifetime --key "$HOME/.ssh/id_rsa" --days 7 --hours 2 --minutes 15

# Preview two calendar days from now, at 18:30 local time.
ssh-lifetime --key "$HOME/.ssh/id_rsa" --days 2 --time 18:30

# Preview the next occurrence of 23:00 local time.
ssh-lifetime --key "$HOME/.ssh/id_rsa" --time 23:00

# Preview a specific date and time.
ssh-lifetime --key "$HOME/.ssh/id_rsa" \
  --date 31.12.2028 --time 23:59:59
```

Repeat the chosen command with `--apply`, for example:

```bash
ssh-lifetime --key "$HOME/.ssh/id_rsa" --hours 10000 --apply
```

The script invokes `ssh-add -k -t ...` for **only that key path**; `-k` avoids
also loading a matching SSH certificate. It never uses `ssh-add -D`, which
would remove all identities. If you want to require confirmation whenever this
key is used, include `--confirm-use`:

```bash
ssh-lifetime --key "$HOME/.ssh/id_rsa" \
  --hours 8 --confirm-use --apply
```

**Re-adding an already loaded identity can replace its previous constraints.**
For example, an existing confirmation or destination restriction may not be
preserved. The wrapper can explicitly request confirmation but does not restore
destination restrictions; use `ssh-add` directly if those are important.

To remove just the chosen SSH identity early, with a standard OpenSSH agent:

```bash
ssh-add -d "$HOME/.ssh/id_rsa"
```

The private-key file remains on disk. Check `ssh-add -l` afterwards. Agent
implementations can behave differently: in particular, `gpg-agent` acting as an
SSH agent has different persistence and cache behavior. `SSH_AUTH_SOCK` tells
`ssh-add` which agent socket it is using, but does not by itself prove which
implementation is behind it.

### Why the displayed SSH expiry is an estimate

`ssh-add -t` transmits a duration. The agent starts it when it accepts the key,
which can be later than the calculation if you spend time entering a
passphrase. The wrapper recomputes calendar deadlines immediately before
calling `ssh-add` and reports a new estimate after it succeeds; the actual
acceptance happened somewhere during that call.

The estimate also assumes a standard OpenSSH agent, no agent restart or manual
removal, and no clock or suspend effects. Agent expiry uses a monotonic timer;
wall-clock estimates can differ after suspend or clock changes. Other agents may
apply different rules. Use this as a convenience, not a hard real-time alarm.
A long lifetime also means a longer period during which access to your agent
could be used to request signatures or authentication.

## 5. Extend one OpenPGP key or subkey

Identify the primary and, if relevant, signing-subkey fingerprints first. The
following examples use placeholders; do not use them literally.

```bash
# Add 30 calendar days to the primary key's existing expiration.
gpg-lifetime --key PRIMARY_FINGERPRINT --days 30

# Extend one specific signing subkey by 30 calendar days.
gpg-lifetime --key PRIMARY_FINGERPRINT \
  --subkey SIGNING_SUBKEY_FINGERPRINT --days 30

# Add three calendar days and 90 elapsed minutes to the existing expiration.
gpg-lifetime --key PRIMARY_FINGERPRINT \
  --days 3 --hours 1 --minutes 30

# Aim for a particular date and time on the primary key.
gpg-lifetime --key PRIMARY_FINGERPRINT \
  --date 31.12.2028 --time 23:59:59
```

Append `--apply` after reviewing the result. A GPG pinentry or hardware token
may be required. The certification-capable primary secret key is required to
update the primary key or a subkey. A revoked key cannot be made valid again by
changing its expiry. The wrapper does not change all subkeys automatically.

By default, the starting point is the **current expiry**, not the current time.
To calculate from now, use `--from-now`:

```bash
gpg-lifetime --key PRIMARY_FINGERPRINT --from-now --days 365
```

This still refuses to shorten an existing later expiry. If the key never
expires, or if you intentionally want an earlier expiration, add the explicit
`--allow-shorten` option. Giving a non-expiring key a finite lifetime is a
shortening:

```bash
gpg-lifetime --key PRIMARY_FINGERPRINT --from-now \
  --days 365 --allow-shorten
```

Changing this expiration modifies the key's validity information; it does not
remove the key from memory at that time or guarantee a passphrase prompt. After
changing it, distribute the updated **public** key to any verifier that needs
the updated expiration, including your Git hosting service if applicable:

```bash
gpg --armor --export PRIMARY_FINGERPRINT
```

Never publish `--export-secret-keys` output. The wrapper disables GnuPG's
optional automatic key upload when the installed version supports that switch;
it does not explicitly upload your key.

## 6. GPG passphrase cache: the closer analogue to `ssh-add -t`

`gpg-agent` separately caches passphrases. The configuration values
`default-cache-ttl` and `max-cache-ttl` are measured in seconds: the first is
normally an idle timeout reset by use, and the second is a maximum lifetime.
These are agent-wide settings, not a way to set a hard independent lifetime for
just the one OpenPGP key. Your actual settings may differ from the defaults.

For example, an administrator could configure these lines in
`~/.gnupg/gpg-agent.conf`:

```text
# Example only: eight hours, in seconds.
default-cache-ttl 28800
max-cache-ttl 28800
```

This guide does not change your configuration. Reloading the agent would affect
its cache generally and may flush cached passphrases. The related
`default-cache-ttl-ssh` and `max-cache-ttl-ssh` options apply to GPG agent's SSH
support, not ordinary OpenPGP passphrase entries. GnuPG also provides
`gpg-preset-passphrase` for key-specific cache seeding, but it requires agent
configuration and is still subject to the maximum TTL; it is not a direct
per-key equivalent of `ssh-add -t`.

## 7. The date and time mathematics

In the simplest case, hours, minutes, and seconds are exact elapsed durations:

```bash
elapsed=$(( hours * 3600 + minutes * 60 + seconds ))
new_epoch=$(( base_epoch + elapsed ))
```

An epoch is a number of seconds since 1 January 1970, 00:00 UTC. Bash performs
the integer arithmetic; GNU `date` and the system time-zone database translate
between epochs and local calendar dates. Leap seconds are not represented as a
separate extra second in ordinary POSIX time.

A **calendar day** is handled differently because you asked for the same
clock time on the later date. In Copenhagen, for example:

```text
27.03.2027 12:00 CET  +  1 calendar day = 28.03.2027 12:00 CEST
```

The clocks advance during that interval, so only 23 elapsed hours pass:

```text
23 × 3,600 = 82,800 seconds
```

By contrast, adding 24 elapsed hours to the first time reaches 13:00 local time
on 28 March. When clocks go back, the corresponding calendar day can last 25
elapsed hours. The scripts show the calendar adjustment and elapsed-duration
calculation separately.

An alarm time in the skipped spring hour does not exist. During the repeated
autumn hour, the same local time can refer to two different instants. The tools
reject these cases instead of silently guessing. You can convert the intended
instant to UTC and pass it with `TZ=UTC`.

Use your system time zone or set one for a single command:

```bash
TZ=Europe/Copenhagen ssh-lifetime --key "$HOME/.ssh/id_rsa" --time 18:30
TZ=Atlantic/Faroe ssh-lifetime --key "$HOME/.ssh/id_rsa" --time 18:30
```

`--help` explains every option. The user-requested `-h` is hours, so help is
`--help`, not `-h`.

## 8. Verification and limitations

The arithmetic, input validation, daylight-saving cases, single-key selection,
preview behavior, and success/failure paths were checked using simulated GPG
and SSH agents. The execution environment used to prepare these files could not
create Unix sockets, so real `gpg-agent` and `ssh-agent` end-to-end testing was
not possible there. Try the preview first and verify any real change with
`ssh-add -l` or the GPG key-listing command above. After a successful GPG change,
the wrapper checks the stored expiry; if verification reports a mismatch, the
key may already have changed and should be inspected before trying again.

Further reading:

- [GnuPG: OpenPGP key management](https://gnupg.org/documentation/manuals/gnupg/OpenPGP-Key-Management.html)
- [GnuPG: agent cache options](https://gnupg.org/documentation/manuals/gnupg/Agent-Options.html)
- [OpenSSH: ssh-add manual](https://man.openbsd.org/ssh-add.1)
- [GitHub: telling Git about your signing key](https://docs.github.com/en/authentication/managing-commit-signature-verification/telling-git-about-your-signing-key)
