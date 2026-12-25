# radicle-seed-prune

[![Sponsor maninak on Liberapay](https://img.shields.io/badge/Liberapay-Donate-F6C915?logo=liberapay&logoColor=black)](https://liberapay.com/maninak/donate)

[![version](https://img.shields.io/github/v/release/maninak/radicle-seed-prune?sort=semver&label=version&color=44CC11)](https://github.com/maninak/radicle-seed-prune/releases/latest)
[![license: Apache 2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](./LICENSE)
[![shell](https://img.shields.io/badge/shell-bash-121011.svg?logo=gnu-bash&logoColor=white)](./rad-prune)
[![Seeds on Radicle](https://stats.radicle.at/repos/rad:zxvTkxzouwrYFwycnsctrMT3iM2E.svg)](https://stats.radicle.at/repos/rad:zxvTkxzouwrYFwycnsctrMT3iM2E)
[![zulip: #radicle-seed-prune](https://img.shields.io/badge/Zulip-%23radicle--seed--prune-6492FE?logo=zulip&logoColor=white)](https://radicle.zulipchat.com/#narrow/channel/624837-radicle-seed-prune)
[![radicle.tools artifact](https://img.shields.io/badge/radicle.tools-artifact-ff1aff?labelColor=15161c)](https://radicle.tools)

**Automatically detect and prune lower-value repos, spam and abuse from a [Radicle](https://radicle.dev) node's storage.**

It does two jobs:

- **Reclaims disk**: prunes stale giants, long-abandoned repos and disposable ones.
- **Moderates content**: prunes mass-generated spam and media dumps, and names peers who push their own files into repos they are not a delegate of.

Tuned against and running in production for seed.radicle.at seeding the whole public Radicle network. Read the plan before you apply anything.

## Install

```sh
src=$(mktemp -d) &&
rad clone rad:zxvTkxzouwrYFwycnsctrMT3iM2E "$src" &&
git -C "$src" fetch -q rad://zxvTkxzouwrYFwycnsctrMT3iM2E/z6MkvAFBkdph6yXSZDkkVqf9FfCcvkG29JD4KbwwnGphDRLV 'refs/tags/*:refs/tags/*' &&
tag=$(git -C "$src" tag --sort=-v:refname | head -1) &&
git -C "$src" checkout -q "$tag" &&
sudo install -m 755 "$src/rad-prune" /usr/local/bin/rad-prune
```

This installs the latest release, signed by the repo's delegate. Run the same lines again to upgrade.

Alternatively, fetch it over HTTPS and trust GitHub for the transfer:

```sh
curl -fLO https://github.com/maninak/radicle-seed-prune/releases/latest/download/rad-prune &&
sudo install -m 755 rad-prune /usr/local/bin/rad-prune &&
rm rad-prune
```

### Requirements

- `bash`, `git`, `jq`, `rad`, `awk`, `sed`, `grep`, `find`, `flock`, glibc's `iconv` and coreutils on `PATH`.
- OpenSSL 3 for the media (F) and malware (H) rules, and `gzip` for the media rule (F). `openssl version` shows which OpenSSL you have. Debian 12, Ubuntu 22.04 and later ship 3.
- Optional: `sqlite3` 3.37 or later, to stop a node whose default seeding policy is `allow` announcing repos that were pruned ([more](#safety-and-recovery)), to let the size (B) and stale (C) rules prune under any other default policy, and to lift the block on a repo pruned for inactivity once one of its delegates updates it again ([more](#blocks-the-tool-lifts-on-its-own)).
- Optional: `btrfs-progs`, to read a btrfs quota on storage ([more](#disk-pressure)).

Run it as the user that owns the Radicle home you want pruned, or set `RAD_HOME` to that home.

### NixOS

A NixOS module with a daily timer, using the `rad` of `services.radicle`. Each run is a dry run until you set `apply` or `recommended`, and `journalctl -u rad-prune` shows the plan.

```nix
# A release tag. Change it to upgrade
inputs.rad-prune.url = "github:maninak/radicle-seed-prune/v0.11.0";

# In your nixosSystem's modules:
rad-prune.nixosModules.default
{
  services.radicle.prune.enable = true;
  # Once a few plans look right and block nothing you want to keep:
  # services.radicle.prune.recommended = true;
}
```

Settings go in `services.radicle.prune.environment`, for example `RULES = "BC";`. Without NixOS, `nix run github:maninak/radicle-seed-prune/v0.11.0` runs it with the `rad` on your `PATH`.

## Usage

`rad prune` and `rad-prune` run the same script.

```sh
rad prune                    # preview: print the plan, change nothing
rad prune --apply            # apply, asks [y/N] first when run in a terminal
rad prune --apply --yes      # answer the confirmation with y (scripts, cron)
rad prune --apply --force    # apply even past a runaway cap, or a rule planning far more than usual
rad prune --apply --restart-node  # ...and restart the node afterwards
rad prune --block-peers      # block the peers the rules name, one [y/N] each; alone, prunes nothing
rad prune quarantine ...     # list, restore, delete, purge quarantined repos
rad prune check-mine         # which of your own public repos a seed would prune, and why
rad prune --version
```

`--apply` prints the plan and asks `[y/N]` in a terminal, but just applies when there is nobody to ask (cron, a pipe). `--yes` answers every prompt, including the per-peer block prompt.

Every [setting](#configuration) is an environment variable:

```sh
RAD_HOME=/var/lib/radicle rad prune          # a seed home that isn't yours
RAD=/nix/store/.../bin/rad rad-prune         # a specific rad binary
sudo -u <node-user> env RAD_HOME=/var/lib/radicle rad-prune   # as the user the node runs as
```

`--help` prints the `RULES`, `RAD_HOME`, `STORAGE` and `AUDIT_DIR` a run with those settings would use.

### Example output

A dry run against a seed of 12,292 repos:

![A dry run of rad-prune, in colour](docs/example-run.svg)

*The same output as text: [example-run.txt](docs/example-run.txt)*

`AGE(d)` is the age the matching rule measured ([how](#how-age-is-measured)). `NEAR` names the threshold a row met by less than `NEAR_PCT` (20%). Review those rows before `--apply`, and add any repo you want to keep to `keep.txt`.

The plan goes to stdout and everything else to stderr. `NO_COLOR=1` turns colour off, and `FORCE_COLOR=1` turns it on in a pipe or a file.

### Exit codes

| Code | Meaning |
| ---- | ------- |
| `0`  | Success, including a dry run, an `--apply` you declined, and a `check-mine` that flagged nothing |
| `1`  | Something went wrong. The run says what |
| `2`  | Bad argument, or a setting with a bad value |
| `3`  | The plan tripped a runaway cap, so nothing was pruned. Read it, then re-run with `--force` |
| `4`  | A rule planned far more repos than usual, so the run skipped them and pruned the rest. Read the plan, then `--force` ([more](#safety-and-recovery)) |
| `5`  | Refused to run. The run says why ([more](#safety-and-recovery)) |
| `6`  | `check-mine` found a repo of yours that a seed running rad-prune would prune, or would list as possible malware |

## Checking your own repos

`rad prune check-mine` judges every public repo you are a delegate of, however new. It lists those a seed running rad-prune would prune or list as possible malware, why, and what to change. It changes nothing.

![rad prune check-mine, in colour](docs/example-check-mine.svg)

*The same output as text: [example-check-mine.txt](docs/example-check-mine.txt)*

## What gets pruned

A repo is pruned when a [rule](#rules) matches it, the [deny list](#deny-list) names it or one of its delegates, or it has [copies of denied files](#copies-of-denied-files). Pinned, private and your own repos, and repos in `keep.txt`, are never pruned, and the rules also pass over the other [exclusions](#exclusions-never-touched-by-a-rule).

### Exclusions (never touched by a rule)

| Exclusion       | Source                                                |
| --------------- | ----------------------------------------------------- |
| Pinned repos    | `config.web.pinned.repositories`                      |
| Private repos   | `rad ls --private`, or a private identity document    |
| Your own repos  | `rad ls`, or this node's signed refs in the repo      |
| Kept repos      | `$AUDIT_DIR/keep.txt`, one repo id per line ([more](#quarantine)) |
| Freshly written | storage dir modified within `FRESH_GUARD_DAYS`        |
| Unknown age     | no readable refs, or refs git cannot date             |
| Unreadable      | hit an error when reading the repo                    |

### Deny list

List repos and identities to prune on sight in `$AUDIT_DIR/deny.txt`, one per line. `#` starts a comment.

```
rad:z<rid>          # a repo: pruned and blocked, even before it arrives
did:key:z6Mk<nid>   # an identity: blocked, and every repo it is a delegate of is pruned
```

`--apply` prunes and blocks everything listed, whatever its age, size or seed count. A repo that is also in the quarantine is blocked but not pruned while both copies exist. An identity that is a delegate of a pinned, private, kept or your own repo is not blocked. Denied repos do not count toward the [runaway caps or the per-rule limit](#safety-and-recovery), but a run the caps stop neither prunes nor blocks any of them.

Removing a line does not undo its blocks. Run `rad unseed <rid>` or `rad unfollow <nid>`.

#### Copies of denied files

To prune repos that contain copies of files from a leak or media dump you pruned, list the files in `$AUDIT_DIR/deny-files.tsv`. While the pruned repo is in the quarantine, this command lists its media files:

```sh
rad prune quarantine files <rid> >> ~/.radicle/prune-audit/deny-files.tsv
```

Each row is `<object id> <bytes or -> <source> [date]`, separated by spaces or tabs. `#` starts a comment, and rows whose source is in `keep.txt` are ignored.

A repo counts as a copy when listed images, video, audio or archives make up at least 5 MiB, and at least half the bytes, of its delegates' branches and tags, history included. Copies are pruned at any age or seed count as `denied-copy`, and no identity is blocked for one. Copies count toward the caps and the per-rule limit.

List only the pruned repo's own files, and use a shared list only from someone you trust, because a row counts against every repo whose delegates' branches or tags contain that file. A file that a repo here had before the repos it is listed from counts against no repo, and the run names the file and that repo. If that repo is a copy after all, add it to `deny.txt`. If the files are its own, drop their rows.

### Rules

`RULES` selects rules by letter, for example `RULES=BC`. When it is not set, every rule runs. The table below shows what each rule that prunes asks for. The parasite-peer rule (G) only names peers, those who use repos they are not a delegate of as file hosting ([more](#rule-g-parasite-peers)). The malware rule (H) names identities and single repos that look like a malware operation, and prunes only with `MALWARE_PRUNE=1` ([more](#rule-h-malware-operations)).

The size (B) and stale (C) rules prune only under [disk pressure](#disk-pressure), and the output header marks them `idle` until then. Unless the node's default seeding policy is `allow`, they also skip every repo with a seeding policy of its own, which `rad seed` and `rad clone` set. Leaving a rule out of `RULES` does not spare the repos it would have matched, since another rule can still prune them.

A **profile**, a repo that has a user's name and picture, is skipped by the junk-name (A), stale (C) and media (F) rules while it is small, and by the spam-batch rule (D) if its name is also only digits or hex. The size (B) and malware (H) rules and the deny list judge every profile like any repo.

Besides what a repo looks like, most rules ask that it is old enough and that enough other nodes still have it. Defaults shown.

| Rule               | The repo looks like                                                                                    | Minimum age               | Other seeds              |
| ------------------ | ------------------------------------------------------------------------------------------------------ | ------------------------- | ------------------------ |
| **A, junk-name**   | a disposable *word* in the name (`test`, `tmp`, `old`, `demo`), unless its history starts more than 14 days before `rad init` | `JUNK_STALE_DAYS`, 30d    | ≥ `JUNK_MIN_SEEDS`, 1    |
| **A, junk-id**     | the name is *nothing but* a random hex id (`0a1b2c3d4e5f`)                                             | `JUNK_STALE_DAYS`, 30d    | ≥ `JUNK_ID_MIN_SEEDS`, 0 |
| **B, size**        | a giant: over `ABS_SIZE_FLOOR_MB` (500M) *and* in the top `REL_PCTL`% by size (P95)                    | `OUTLIER_STALE_DAYS`, 90d | ≥ `MIN_OTHER_SEEDS`, 3   |
| **C, stale**       | whatever the other rules missed                               | `STALE_YEARS_DAYS`, 730d  | ≥ `MIN_OTHER_SEEDS`, 3   |
| **D, spam-batch**  | one of a batch stamped out from one template ([more](#rule-d-spam-batches))                            | `SPAM_STALE_DAYS`, 7d     | ≥ `SPAM_MIN_SEEDS`, 0    |
| **F, media-dump**  | video, images or audio with no project around them ([more](#rule-f-media-dumps))                       | `MEDIA_STALE_DAYS`, 7d    | ≥ `MEDIA_MIN_SEEDS`, 0   |
| **F, media-ratio** | a great deal of images, video or audio beside one short file ([more](#rule-f-media-dumps))             | `MEDIA_STALE_DAYS`, 7d    | ≥ `MEDIA_MIN_SEEDS`, 0   |
| **F, media-batch** | the same media files, published across many repos ([more](#rule-f-media-dumps))                        | `MEDIA_STALE_DAYS`, 7d    | ≥ `MEDIA_MIN_SEEDS`, 0   |
| **H, malware-op**  | a delegate is an identity named as a malware operation, with `MALWARE_PRUNE=1` ([more](#rule-h-malware-operations)) | none                      | none                     |

#### How age is measured

The junk-name (A), size (B) and stale (C) rules measure **last activity**: the newest signed change by any peer, be it a commit, an issue, a comment or a reaction.

The spam-batch (D) and media (F) rules measure **creation**: the older of the repo's oldest ref date and the day this seed first saw it.

#### Verdicts that may delete the last copy we know of

By default, `junk-id`, `spam-batch`, `media-dump`, `media-ratio` and `media-batch` prune a repo even when no other node seeds it. To keep the last copy, set `JUNK_ID_MIN_SEEDS=1 SPAM_MIN_SEEDS=1 MEDIA_MIN_SEEDS=1`. `denied`, `denied-copy` and `malware-op` ignore seed counts. A seed count is how many nodes this node has heard announce the repo, which is no proof a copy exists.

#### Names that count as disposable

`test`, `tmp`, `temp`, `scratch`, `playground`, `sandbox`, `demo`, `dummy`, `wip`, `trash`, `junk`, `old`, `throwaway` and `helloworld`, as whole words delimited by `-`, `_`, `.` or the ends of the name, and `foo`, `bar` and `baz` as an entire name. A random hex id is a whole name of `JUNK_ID_MIN_LEN` (8) or more hex characters with both a letter and a digit.

### Disk pressure

The thresholds above are the relaxed values. As the disk fills, they tighten and the tool prunes more. They are at their loosest with 20% or 20 GB free, whichever is more (the relaxed threshold, `PRESSURE_RELAX_PCT`, `PRESSURE_RELAX_GB`), and at their tightest with 10% or 2 GB free, whichever is less (the critical threshold, `PRESSURE_CRIT_PCT`, `PRESSURE_CRIT_GB`). On a disk under 250 GiB, the 20 GB default shrinks in proportion, so there 20% decides. In between, each threshold moves in a straight line:

| knob                 | relaxed (0%)    | aggressive (100%)  |
| -------------------- | --------------- | ------------------ |
| `STALE_YEARS_DAYS`   | 730             | 60                 |
| `OUTLIER_STALE_DAYS` | 90              | 14                 |
| `JUNK_STALE_DAYS`    | 30              | 7                  |
| `SPAM_STALE_DAYS`    | 7               | 1                  |
| `ABS_SIZE_FLOOR_MB`  | 500             | 50                 |
| `REL_PCTL`           | 95              | 50                 |
| `MIN_OTHER_SEEDS`    | 3               | 1                  |

The output header prints the live pressure and the effective thresholds. Quarantine copies the run will purge count as free.

Under pressure, the size (B) and stale (C) rules prune their biggest repos first and stop once free space would be `PRUNE_TARGET_MARGIN_PCT` (5% of the disk) above the relaxed threshold.

A btrfs quota on storage's subvolume counts as the disk (needs `btrfs-progs` and Linux 6.1 or later). For any other cap `df` does not show, such as a user quota, set `STORAGE_LIMIT_GB`.

## Safety and recovery

- **Dry run by default.** Nothing is pruned, and nothing on the deny list is blocked, without `--apply`. A peer or identity a rule named is blocked only under `--block-peers`.
- **Runaway caps** (`MAX_PRUNE_COUNT`, `MAX_PRUNE_GB`) abort a plan whose rules picked more than either cap. Only `--force` or a `y` at the prompt gets past them, so an unattended run stops even with `--yes`.
- **Per-rule limit.** An unattended run skips the repos of a rule that plans more than `RATCHET_FLOOR` (20) repos and more than `RATCHET_FACTOR` (3) times the median it pruned over its last `RATCHET_RUNS` (8) applied runs. The other rules go ahead, and the run exits 4. Under disk pressure, the size (B) and stale (C) rules still prune their biggest repos up to that limit. `--force` or a `y` at the prompt gets past it.
- **Freshness guard.** A repo whose storage directory was written within `FRESH_GUARD_DAYS` (2) is skipped, since a fetch may still be arriving.
- **A repo that changes while a run scans or waits at the prompt stays.** That is a repo you add to `keep.txt`, one this node pushes to, or, for the junk-name (A), size (B) and stale (C) rules, one a peer pushes to. The size (B) and stale (C) rules also leave one you seed by name, unless the default seeding policy is `allow`.
- **Empty storage stops the run** with exit 5 if the last run left repos there, because the disk is probably not mounted. Once the node has fetched a repo into the empty directory, a run no longer notices the missing disk. If storage is meant to be empty, run `rad prune --force` once, without `--apply`. If the quarantine still has repos, `--apply` keeps stopping until you restore them or delete them with `quarantine delete <rid>...`.
- **Unreadable repos stop the run** with exit 5 when more than `MAX_SCAN_FAIL_PCT` (10%) of the repos in storage cannot be read.

For each selected repo, in this order:

```sh
rad unseed <rid>                              # drop whatever single seeding policy the repo has
rad block  <rid>                              # set an explicit block, so default-allow won't re-fetch it
mv <storage>/<rid> <audit>/quarantine/<rid>   # out of storage, still on disk
```

The node keeps running during a prune. After a large first run, `sudo systemctl restart radicle-node` clears a stale "inventory announce limit" warning. `--restart-node` runs that for you, if the run has the rights to. Each `--apply` run also takes the pruned repos off the list the node announces to its peers.

### Quarantine

A pruned repo moves to `$AUDIT_DIR/quarantine/<rid>` and can be restored for `QUARANTINE_DAYS` (7) days. After that, the next `--apply` run that goes ahead deletes it for good, even if that run prunes nothing itself. At the [critical free-space threshold](#disk-pressure), such a run empties the whole quarantine if that gives storage room. The window goes by this machine's clock, so a wrong clock can end it early. `QUARANTINE=0` deletes outright and keeps nothing.

```sh
rad prune quarantine list             # what is in it, and for how long
rad prune quarantine restore <rid>    # put it back in storage and re-seed it
rad prune quarantine delete <rid>     # or --all: delete now, for good
rad prune quarantine purge            # delete whatever is past its window
rad prune quarantine files <rid>      # its images, video, audio and archives, as deny-files.tsv rows
```

`restore` also clears the block, re-seeds the repo and adds it to `$AUDIT_DIR/keep.txt`, which you can edit yourself.

Only `quarantine delete <rid>` deletes a quarantined repo that is in `keep.txt` or also in storage. A repo in both places is left out of the plan, and each run names it. Keep both copies, since either may be half a repo or lack newer commits.

To keep the quarantine on another disk, make `quarantine` a symlink to a directory on that disk, not a mount point or a link to one, so an `--apply` run stops when the disk is missing.

### Undoing a prune

Within the quarantine window, run `rad prune quarantine restore <rid>`. After that window, the repo is re-fetchable as long as other nodes still have it. `rad seed` on its own leaves it blocked, even though it prints a success line, so run both of these, in this order:

```sh
rad unseed <rid>
rad seed  <rid>
```

To bring back every repo a given run pruned, except denied repos and those already blocked before that run:

```sh
# if the awk part prints nothing, there is none, or the run could not list the node's blocks
awk -F'\t' '/^# (was-blocked|not-pruned): / {split($0, w, " "); skip[w[3]] = 1}
  !/^#/ && $1 !~ /^blocked-/ && $5 !~ /^denied/ {rid["rad:"$1] = 1}
  END {for (r in rid) if (!(r in skip)) print r}' \
  ~/.radicle/prune-audit/prune-20260628T183150Z.log |
  while read -r rid; do rad unseed "$rid" && rad seed "$rid"; done
```

### Blocks the tool lifts on its own

Pruning blocks a repo so the node does not fetch it back. An `--apply` run lifts a block rad-prune made when:

- one of the repo's delegates pushed to it after it was pruned for inactivity (`junk-name`, `junk-id`, `size-outlier`, `stale`). This needs `sqlite3` and a run at least every two weeks, because the node forgets announcements after that by default.
- a later release withdrew the verdict that pruned it, or lists it as a known mistake.
- it is still in the quarantine and you add it to `keep.txt`.

A repo still in the quarantine goes back into storage. A node whose default seeding policy is `allow` fetches a deleted one again by itself.

A run never lifts a block that was there before the prune, or one on a repo the deny list pruned or names, by its id or by a delegate on record. It lifts a block at most once per repo, except that a delegate's push always brings back a repo the size (B) or stale (C) rule pruned, once there is room for it.

At the critical free-space threshold, a run brings no pruned repo back. `last-run/unprune-plan.tsv` lists each block a run plans to lift, and why. The [`UNDO` settings](#configuration) limit the lifting or turn it off.

## Configuration

**Which rules run**

| Variable | Default   | Meaning                                                                                       |
| -------- | --------- | --------------------------------------------------------------------------------------------- |
| `RULES`  | `ABCDFGH` | The rules that run |

`RULES=`, set but empty, means no rules at all.

**Where it runs**

| Variable     | Default                       | Meaning                                                                        |
| ------------ | ----------------------------- | ------------------------------------------------------------------------------ |
| `RAD`        | `rad`                         | The rad binary to call                                                         |
| `RAD_HOME`   | `rad path`, else `~/.radicle` | Radicle home to operate on. `STORAGE`, `CONFIG` and `AUDIT_DIR` derive from it |
| `SERVICE`    | `radicle-node`                | systemd unit used by `--restart-node`                                          |
| `JOBS`       | `cores-1`                     | Parallel workers for the scan                                                  |
| `AUDIT_DIR`  | `$RAD_HOME/prune-audit`       | Where the audit logs, the creation-date ledger and the quarantine are written  |
| `FIRST_SEEN` | `$AUDIT_DIR/first-seen.tsv`   | The creation-date ledger itself                                                |

**What each rule needs to fire**

| Rule | Variable              | Default   | Meaning                                                                 |
| ---- | --------------------- | --------- | ----------------------------------------------------------------------- |
| A    | `JUNK_STALE_DAYS`     | `30`      | Staleness required                                                      |
| A    | `JUNK_MIN_SEEDS`      | `1`       | Other seeds for the *word* branch. Keeps the last copy we know of       |
| A    | `JUNK_ID_MIN_SEEDS`   | `0`       | Other seeds for the *random-id* branch. `0` may prune the last copy     |
| A    | `JUNK_ID_MIN_LEN`     | `8`       | Length at which an all-hex name counts as a random id (`0` disables it) |
| B    | `ABS_SIZE_FLOOR_MB`   | `500`     | Absolute size floor                                                     |
| B    | `REL_PCTL`            | `95`      | Size percentile, across all repos on the seed                           |
| B    | `OUTLIER_STALE_DAYS`  | `90`      | Staleness required                                                      |
| C    | `STALE_YEARS_DAYS`    | `730`     | Staleness required (~2 years)                                           |
| B, C | `MIN_OTHER_SEEDS`     | `3`       | Other seeds required, shared by both rules                              |
| D    | `SPAM_MIN_BATCH`      | `5`       | Repos needed for a batch, with names that read the same                |
| D    | `SPAM_DESC_AGREE_PCT` | `80`      | Share of that batch that must share one description                    |
| D    | `SPAM_REQUIRE_ID`     | `1`       | Demand a random id in at least one name (`0` is looser)                  |
| D    | `SPAM_STALE_DAYS`     | `7`       | Age since creation                                                      |
| D    | `SPAM_MIN_SEEDS`      | `0`       | Other seeds required. `0` may prune the last copy we know of            |
| F    | `MEDIA_MIN_BYTES`     | `262144`  | Media bytes below which a repo is not worth judging                     |
| F    | `MEDIA_TEXT_MAX_BYTES`| `2048`    | Everything that is not media, added up, must stay under this            |
| F    | `MEDIA_STALE_DAYS`    | `7`       | Age since creation                                                      |
| F    | `MEDIA_MIN_SEEDS`     | `0`       | Other seeds required. `0` may prune the last copy we know of            |
| F    | `MEDIA_MIN_BATCH`     | `5`       | Repos with one media file, byte for byte, to call it a media batch      |
| F    | `MEDIA_TEXT_CEIL_BYTES`| `65536`  | `media-batch`'s budget for everything that is not media                 |
| F    | `MEDIA_RATIO_MIN_BYTES`| `6291456` | Images, video and audio `media-ratio` needs (6 MiB). `999999999999` turns it off |
| F    | `MEDIA_MAX_REFS`      | `10000`   | Refs above which a repo goes unjudged      |
| F    | `MEDIA_MAX_OPS`       | `20000`   | Issue and patch ops above which a repo goes unjudged, a patch's own commits included |
| F    | `MEDIA_EXTS`          | images, video, audio, archives | `\|`-separated extensions judged as media. One you add never counts as an archive, so `media-ratio` can prune a repo that contains it |
| G    | `PARASITE_MIN_REPOS`  | `10`      | Non-delegated repos one file of a peer's must reach, byte for byte      |
| G    | `PARASITE_MIN_BYTES`  | `1048576` | Media bytes required across those repos (1 MiB)                         |
| G    | `PARASITE_TEXT_MAX_BYTES` | `16384` | Text budget across the repos where the peer, or another non-delegate, pushed media |
| H    | `MALWARE_STRONG_WORDS` | `hvnc\|stealer\|...` | Lower-case, `\|`-separated words, one of which an identity's repos, or a single repo, must use |
| H    | `MALWARE_WEAK_WORDS`  | `c2\|payload\|...` | Lower-case, `\|`-separated words that count towards the 3 different words the malware rule (H) needs |
| H    | `MALWARE_PRUNE`       | `0`       | `1` prunes the repos of each identity the malware rule (H) names, and lets `--block-peers` block those identities ([more](#rule-h-malware-operations)) |

**Brakes**

| Variable            | Default | Meaning                                                                                                                                                     |
| ------------------- | ------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `FRESH_GUARD_DAYS`  | `2`     | Skip repos written this recently (an in-flight fetch)                                                                                                       |
| `MAX_PRUNE_COUNT`   | `1000`  | Runaway guard: abort over this many repos                                                                                                                   |
| `MAX_PRUNE_GB`      | `80`    | Runaway guard: abort over this many whole GiB                                                                                                               |
| `RATCHET_FACTOR`    | `3`     | Skip a rule that plans over this multiple of its recent median                                                                                              |
| `RATCHET_RUNS`      | `8`     | How many of a rule's recent applied runs its median is taken from. With fewer than 3, nothing is skipped|
| `RATCHET_FLOOR`     | `20`    | A rule planning this many repos or fewer is never skipped                                                                                                   |
| `MAX_SCAN_FAIL_PCT` | `10`    | Abort if more than this share of the repos in storage vanished, could not be read or had no readable refs                                                                                |

**Undo** ([what it does](#blocks-the-tool-lifts-on-its-own))

| Variable         | Default | Meaning                                                                        |
| ---------------- | ------- | ------------------------------------------------------------------------------ |
| `UNDO`           | `1`     | Lift the block on repos rad-prune may have pruned by mistake (`0` turns it off) |
| `UNDO_MAX_COUNT` | `200`   | Most deleted repos unblocked per run                                           |
| `UNDO_MAX_GB`    | `10`    | Most GiB of deleted repos unblocked per run, measured when they were pruned    |

**Quarantine and plan output**

| Variable             | Default | Meaning                                                                    |
| -------------------- | ------- | -------------------------------------------------------------------------- |
| `QUARANTINE`         | `1`     | Quarantine pruned repos instead of deleting (`0` deletes, with no way back) |
| `QUARANTINE_DAYS`    | `7`     | Days a quarantined repo stays recoverable before a later run purges it     |
| `KEEP_FILE`          | `$AUDIT_DIR/keep.txt` | Repos never pruned ([more](#quarantine))                   |
| `CACHE`              | `1`     | Reuse what earlier runs read out of repos that have not changed (`0` reads everything, every run) |
| `CACHE_DIR`          | `$AUDIT_DIR/cache` | Where that is kept                                      |
| `PLAN_COLLAPSE_ROWS` | `20`    | Show this many or more `spam-batch` (or `media-batch`) repos as one line |
| `PLAN_FULL`          | `0`     | `1` lists every plan row and every evidence table entry, untruncated       |
| `LOCK_WAIT`          | `120`   | Seconds an `--apply` or `--block-peers` run with no terminal waits for another run's lock before it aborts with exit 5. `0` aborts at once |
| `NEAR_PCT`           | `20`    | `NEAR` names any threshold a row cleared by less than this share of it. `0` marks nothing |
| `PROGRESS_SECS`      | `60`    | Seconds between progress lines when the output is not a terminal. `0` turns off all progress reporting |

**Disk pressure** ([what it does](#disk-pressure))

| Variable                                   | Default     | Meaning                                          |
| ------------------------------------------ | ----------- | ------------------------------------------------ |
| `DISK_AWARE`                               | `1`         | `0` turns off every check of free space: thresholds stay relaxed, and the size (B) and stale (C) rules prune at any free space |
| `PRESSURE_RELAX_PCT` / `PRESSURE_RELAX_GB` | `20` / `20` | At or above the larger of these free: no pressure. The GB default is smaller on a disk under 250 GiB |
| `PRESSURE_CRIT_PCT` / `PRESSURE_CRIT_GB`   | `10` / `2`  | At or below the smaller of these free: full pressure         |
| `STORAGE_LIMIT_GB`                         | unset       | Treat storage's disk as this many GB, for a quota `df` does not show. Use the quota's hard limit, minus what else counts against it. Storage and its quarantine over it stop the run (exit 2) |
| `PRUNE_TARGET_MARGIN_PCT`                  | `5`         | How far above the relaxed threshold, in percent of the disk, the size (B) and stale (C) rules free space under pressure before they stop |
| `*_AGG`, e.g. `STALE_YEARS_DAYS_AGG`       | per knob    | Full-pressure endpoint for each knob that scales (defaults in the script, next to the knob) |

```sh
# example: only chase the giants, leave everything else
ABS_SIZE_FLOOR_MB=1000 STALE_YEARS_DAYS=99999 rad prune
```

## Run it on a schedule

After a reviewed first run, a daily cron keeps the seed trimmed. Leave out `--force`, so the [runaway caps and the per-rule limit](#safety-and-recovery) stay on. On [NixOS](#nixos), the module's timer does this instead.

Substitute the user your node runs as:

```cron
# /etc/cron.d/rad-prune  daily at 04:17
SHELL=/bin/sh
17 4 * * * radicle HOME=/home/radicle PATH=/usr/local/bin:/usr/bin:/bin /usr/local/bin/rad-prune --apply >> /home/radicle/.radicle/prune-audit/cron.log 2>&1
```

Point `RAD_HOME` at the node's home instead if it does not live at `$HOME/.radicle`.

Adding `--block-peers --yes` also blocks every peer the parasite-peer rule (G) names, with nobody reviewing it, so only do it once you have watched a few runs name nobody. With `MALWARE_PRUNE=1`, it also blocks each identity the malware rule (H) names, in the run that prunes its repos.

## Audit trail

Anything this tool does is written to `$RAD_HOME/prune-audit/` (default `~/.radicle/prune-audit/`). Its logs and tables open with `#` lines saying what they contain, so a script must skip lines starting with `#`.

- **`prune-<UTC-timestamp>.log`**: one per acting run, with every repo it goes on to prune, every block it makes or lifts, and the evidence. `# pruned:` lines name the repos that left storage, `# not-pruned:` those left alone or restored later, and `# prune-failed:` those blocked but not moved out.
- **`last-run/`**: what the last run that got as far as a plan decided, dry or not, untrimmed. `plan.tsv` is the plan, `skipped-rules.tsv` the rules an unattended run would skip, `scan-errors.txt` what could not be read, and `F-media-unjudged.tsv` the repos the media rule (F) could not judge. The rest contain each rule's evidence.
- **`keep.txt`**, **`deny.txt`**, **`deny-files.tsv`**: your lists of what to [keep](#exclusions-never-touched-by-a-rule) and [prune](#deny-list).
- **`history.log`**: one line of totals per applied run. An unattended run reads the logs named here to learn what each rule usually prunes.
- **`first-seen.tsv`**: when this seed first saw each repo, which the spam-batch (D) and media (F) rules read as its creation date.
- **`cache/`**: what earlier runs read out of each repo. Safe to delete while no run is going.

```sh
tail ~/.radicle/prune-audit/history.log              # totals per run, newest last
cat  ~/.radicle/prune-audit/prune-2026*.log          # repos each run planned, with reasons
grep -v '^#' ~/.radicle/prune-audit/last-run/plan.tsv | cut -f5 | sort | uniq -c  # last plan, by reason
```

## Rule D: spam batches

A **spam batch** is a batch of repos one script stamped out from a single template.

The spam-batch rule (D) reads digit runs and random hex ids in names and descriptions as wildcards, so `example-2-3a9f81c2` reads as `example-*-*`. Repos whose names read the same way are a batch when there are at least `SPAM_MIN_BATCH` (5) of them, at least one of their names has a random id (`SPAM_REQUIRE_ID=0` drops this), and at least `SPAM_DESC_AGREE_PCT` (80%) of them share one non-empty description. Only the members with that description are pruned. The member this seed saw before all the others is spared.

## Rule F: media dumps

A **media dump** is a repo of video, images or audio with no project around it. Once a repo is older than `MEDIA_STALE_DAYS` (7d, since creation), the media rule (F) prunes it when it matches one of these verdicts:

- `media-dump`: at least `MEDIA_MIN_BYTES` (256 KiB) of media, under `MEDIA_TEXT_MAX_BYTES` (2048 bytes) of anything else, and no source or build file (a `Makefile`, `Cargo.toml`, `package.json` and the like).
- `media-ratio`: at least `MEDIA_RATIO_MIN_BYTES` (6 MiB) of images, video and audio at the tips of its branches and tags, with no other file there but at most one README, under 0.1% of that size in anything else, no archive, and no source or build file.
- `media-batch`: at least `MEDIA_MIN_BYTES` of media in files that `MEDIA_MIN_BATCH` (5) or more repos here contain byte for byte, and that another repo here had before this one. This repo and each repo counted toward those 5 must have under `MEDIA_TEXT_CEIL_BYTES` (64 KiB) of anything but media, and this repo must have no build file.

The first repo with a file is the one this seed saw first, so if a copy arrived before the original, the original is pruned. Add it to `keep.txt` to spare it. Moving storage with `cp` or `rsync` can change which repo counts as first.

Archives count as media, and a file with an unknown extension is judged by its content. Only the repo's own content counts: its canonical branches and tags, and what its delegates pushed or signed, issue and patch attachments included. `MEDIA_MIN_SEEDS=1` keeps a dump no other node announces and lists it under `# REVIEW`.

## Rule G: parasite peers

A **parasite peer** uses other people's repos as its file hosting. The parasite-peer rule (G) names the **peer**, and prunes nothing.

A peer is named when all of:

1. A single file of the peer's own, matched byte for byte, sits in at least `PARASITE_MIN_REPOS` (10) repos that the peer is not a delegate of and whose own refs do not contain that file.
2. The peer's media in the repos it is not a delegate of adds up to at least `PARASITE_MIN_BYTES` (1 MiB).
3. The peer pushed less than `PARASITE_TEXT_MAX_BYTES` (16 KiB) of anything else into all the repos it is not a delegate of.

A delegate of any repo in storage is never accused, and neither is this node itself.

Blocking a peer needs `--block-peers` ([usage](#usage)). Dropping a blocked peer's refs frees no disk until `git gc` runs, which rad-prune never does.

## Rule H: malware operations

The malware rule (H) names identities and single repos that read like a malware operation. By default it prunes and blocks nothing. It can also name security research, so read each finding before acting on it.

It looks for strong words (`MALWARE_STRONG_WORDS`: `hvnc`, `stealer`, `crypter`, `drainer`, `keylogger`, `ransomware`, `botnet`, `scam`) and weak ones (`MALWARE_WEAK_WORDS`: `c2`, `payload`, `panel`, `loader`, `zombie`, `rat`, `exploit`), as whole words.

- **An identity** is named when at least 2 repos it created use a word in their name or description, those are at least half of the repos it signed as a delegate, and they contain 3 different words, one of them strong.
- **A single repo** is named when a strong word is in its name or description and in a file path or commit subject, and its first commit is at most 7 days older than its `rad init`. The rule never prunes it.

Each finding comes with the `did:key:` or `rad:` line to add to the [deny list](#deny-list) or to `keep.txt`. In `keep.txt`, either line stops the finding being named again, and a `rad:` line also keeps that repo out of every rule and stops the malware rule (H) naming any of its delegates.

`MALWARE_PRUNE=1` prunes every repo a named identity is a delegate of as `malware-op`, whatever its age or seed count. An `--apply` run with `--block-peers` also blocks each named identity. Spared are repos with signed refs from an identity in `keep.txt` or from a delegate of a pinned, kept or your own repo, and a delegate of a spared repo is not blocked.

To undo a verdict, run `rad prune quarantine restore <rid>`. That clears the repo's delegates of the rule, and prints the `rad unfollow <nid>` that lifts a block on one of them.

## Development

`tests/run.sh` runs the script against a temporary fixture, and never touches the real node. See [`CONTRIBUTING.md`](./CONTRIBUTING.md) for how to report a repo the tool got wrong or send a patch, and [`CHANGELOG.md`](./CHANGELOG.md) for release history.

## Support

If this kept your seed clean and saved you a few bucks on your VPS bill:

- 💛 Chip in on [Liberapay](https://liberapay.com/maninak/donate) with a micro-donation, if you can comfortably spare it.
- 🌱 Seed this repo on [Radicle](https://app.radicle.at/nodes/seed.radicle.at/rad:zxvTkxzouwrYFwycnsctrMT3iM2E) and ⭐ star it on [GitHub](https://github.com/maninak/radicle-seed-prune).
- 🗣️ Tell a fellow seed operator, and bring your ideas and the edge cases you hit to [#radicle-seed-prune on Zulip](https://radicle.zulipchat.com/#narrow/channel/624837-radicle-seed-prune).

## License

[Apache License 2.0](./LICENSE). Use it, fork it, vendor it.

Copyright (c) 2026 Konstantinos Maninakis ([maninak.com](https://maninak.com)).

---

[![A radicle.tools artifact (homegrown apps and tools for Radicle)](https://radicle.tools/badge/artifact.svg)](https://radicle.tools)
