# Changelog

All notable changes to this project are documented here. The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- **Small profiles are no longer pruned for a junk name, their age or their picture** ([details](./README.md#rules)). A profile is a repo whose identity document has the payload `dev.radicle.actor`, which holds a user's name and picture. The junk-name (A), stale (C) and media (F) rules skip one of up to 50 MiB on disk, the media rule (F) only while it holds at most 4 MiB of its delegates' media, and the spam-batch rule (D) skips one whose name is only digits or hex. A run prints how many were skipped.

### Fixed

- **A quarantine on another disk no longer leaves half a repo in storage or in the quarantine** when a restore or a prune runs out of disk or is killed. Restoring again used to leave that half in storage and report success, and the whole copy was deleted once its window passed. `quarantine list` shows what a run that was cut short left on disk, and the next `--apply` run clears it up if `flock` is installed. A repo that gets a push while it is copied to the other disk stays in storage. When the push comes at the end of the copying, both copies stay, and each run names them. Only a push between the last check and the deletion right after it can still be lost.
- **A storage directory that is a symlink is scanned.** It used to read as empty, so every run said there was nothing to prune. If yours is a symlink, the next scheduled run will prune for the first time, so do a dry run right after upgrading.
- **A run stops when storage is empty but the last run left repos there**, as when the disk is not mounted. It used to say there was nothing to prune and delete quarantined repos past their window. If storage is meant to be empty, run `rad prune --force` once, without `--apply`.
- **A repo you add to `keep.txt`, or that gets a push, while a run scans or waits at the prompt now stays in storage.** For a peer's push that holds for the junk-name (A), size (B) and stale (C) rules. The run names each repo it leaves.
- **A repo already in the quarantine is no longer replaced when it is pruned again.** The quarantined copy used to be deleted first, even if the move then failed or storage held only half the repo. Now no rule and no deny list prunes such a repo, and each run names it, until you delete one copy. If the deny list names it, it is blocked.
- **A quarantined copy is no longer deleted when its window ends or the disk is critical while storage holds the repo too**, because it may be the only whole one. `quarantine delete --all` leaves it too, and `quarantine delete <rid>` deletes it. `quarantine list`, `purge` and `delete --all` name it.
- **`quarantine purge`, `quarantine delete --all` and `--apply` delete nothing and exit 5 when storage shows no repo but the quarantine holds some**, as when the disk is not mounted, because storage may hold some of those too. `quarantine restore` puts nothing back then either, unless the last run left storage empty. `quarantine delete <rid>` still works.
- **A block left by a run that was killed is lifted once the repo is kept, pinned, private or your own, or its verdict is withdrawn.** It used to be taken for somebody else's, so the repo stayed blocked for good, even once kept. A block you made yourself stays, unless you made it after a run was killed just before it made its own.
- **A run no longer deletes a quarantined repo it has just failed to bring back, or left for a later run.** The repo gets a new window instead, and a run that cannot read the block list, an audit log, `deny.txt` or `node.db` purges none past their window. At the critical free-space threshold, both are purged all the same, unless deleting them gives storage no room.
- **A repo keeps its whole quarantine window when a run is killed right after moving it there.** The next run could delete it at once.
- **A run that can read `run.lock` but not write it takes the lock, and one that cannot open an existing `run.lock` stops with exit 5.** Both used to go on without the lock, for example when root had made the file.
- **`quarantine restore`, `delete` and `purge` exit 1 when they could not do all they were asked.** They used to exit 0. `--apply` also exits 1 when it could not delete a quarantined repo that was due, and `quarantine purge` exits 5 when it cannot read `keep.txt`. Running `restore` again now finishes one that failed after the repo was back in storage. For a repo both in storage and in the quarantine, `restore` changes nothing and says to keep both, because a restore cut short by 0.10.1 or older can leave half a repo in storage.
- **The README's command that brings back a whole run's repos leaves out denied repos and those blocked before that run.** It used to unblock and seed them too.
- **Issues, patches and repos written by Radicle 1.11 are read correctly.** Their text did not count for the media rule (F), so a real repo with much media could be pruned as a dump. The malware rule (H) could not tell who created such a repo, so it can now name identities it used to miss.
- **The parasite-peer rule (G) no longer risks naming a delegate** when repos are read in parallel. A long result could be cut by another repo's, which could lose the line that clears the delegate, and `--block-peers` could then block it. It also names nobody in a run that could not read some repo's delegates, for example because a process was killed. The repo dates and delegates, the search for copies of denied files and the list of unreadable repos had the same fault.

## [0.10.1] - 2026-12-19

### Fixed

- **A btrfs quota on storage is now read when storage's subvolume is not mounted on its own**, instead of a warning that its filesystem is not found. Thanks to justarandomgeek for the report.

## [0.10.0] - 2026-12-17

### Added

- **`STORAGE_LIMIT_GB` sets the disk size for a quota `df` does not show**, such as a user quota ([details](./README.md#disk-pressure)).

### Changed

- **At the critical free-space threshold, a run empties the quarantine only if that gives storage room.** A quarantine on another disk, or outside a full quota on storage, keeps its copies.

### Fixed

- **A btrfs quota on storage now counts as the disk** ([details](./README.md#disk-pressure)). The size (B) and stale (C) rules used to stay idle while the quota filled. Needs `btrfs-progs` and Linux 6.1 or later. Thanks to justarandomgeek for the report.
- **On btrfs, quarantine copies due for deletion count as free space when storage is its own subvolume without a quota**, so a run no longer prunes for space the quarantine is about to free.
- **The node no longer keeps announcing pruned repos to its peers** ([details](./README.md#safety-and-recovery)). A node whose default seeding policy is `allow` used to list them for good, and on a big seed crowded out repos it has. The next `--apply` also clears those that earlier releases left behind. Needs `sqlite3`.
- **After the automatic undo brings repos back from the quarantine, the run says to restart the node**, which announces them only once it restarts.
- **A run no longer says repos are "left for a later run" when the size (B) and stale (C) rules pruned none.**
- **A dry run with other settings, made while a scheduled `--apply` runs, can no longer leave its verdicts in the scan cache for a later run to prune on.** One run at a time uses the scan cache. Another run meanwhile reads every repo, without waiting.
- **A repo can no longer dodge the junk-name (A), spam-batch (D) and malware (H) rules with a line break and its own id in its description.** Such a repo is now named from its identity document.

### Removed

- **`--apply` no longer lifts the blocks 0.8.0 set out to lift.** Those are repos that releases before 0.8.0 pruned with the size (B) and stale (C) rules or as media over 512 KiB (F), and 65 projects radicle.at pruned with the junk-name rule (A). A seed that has not lifted them all yet, such as one upgrading straight from 0.7.x or one under disk pressure, keeps the rest blocked. `rad unseed <rid>`, then `rad seed <rid>`, brings one back.

## [0.9.1] - 2026-12-10

### Changed

- **The NixOS module moved to `services.radicle.prune`**, beside nixpkgs' own `services.radicle.{ci,httpd,node}` ([details](./README.md#nixos)). `services.rad-prune` still works, with a deprecation warning to move, and goes away in a release after 2027-03-10. Thanks to Lorenz Leutgeb for the suggestion.

## [0.9.0] - 2026-12-10

### Added

- **A Nix flake**, with the package and a NixOS module that runs rad-prune daily, using the host's `rad` ([details](./README.md#nixos)). Each run is a dry run until `apply` or `recommended` is set. `recommended = true` applies, blocks the peers and identities the rules name, and prunes every repo of an identity the malware rule (H) names, which can be a security researcher's. Thanks to John Hamelink, whose NixOS packaging of 0.8.0 prompted this.

### Changed

- **Under disk pressure, the size (B) and stale (C) rules stop once they have freed enough** ([details](./README.md#disk-pressure)). They prune their biggest repos first, until free space would be `PRUNE_TARGET_MARGIN_PCT` (5% of the disk) above the point where pressure starts, and leave the rest for a later run. They used to prune every repo that qualified, which could free far more space than needed.
- **A repo pruned for size (B) or staleness (C) is unblocked whenever one of its delegates pushes to it, however often it was pruned before**, once there is room for it ([details](./README.md#blocks-the-tool-lifts-on-its-own)). It used to stay blocked for good after the first lift. All other rules still lift a block at most once.
- **A repo of a README and a small screenshot or avatar is no longer pruned as a media dump** ([details](./README.md#rule-f-media-dumps)). The media rule (F) now judges only repos holding at least 256 KiB of media, up from 64 KiB. `--apply` lifts the media blocks an earlier release made on repos under 512 KiB, unless an earlier `--apply` already lifted that repo once (`rad unblock <rid>` lifts it by hand), and the rule prunes again any that is still a dump.
- **The README's cron recipe now runs daily, not weekly** ([details](./README.md#run-it-on-a-schedule)). A weekly run can fall days behind a seed whose disk fills fast.
- **The output header marks the size (B) and stale (C) rules `idle` while there is no disk pressure.** It used to say `waiting`.

### Fixed

- **Under disk pressure, the size (B) and stale (C) rules no longer stay held back while the disk fills** ([details](./README.md#safety-and-recovery)). When either plans far more repos than in its past runs, an unattended run now prunes the biggest of them, up to the number it may prune without being held, and that number can rise over the next runs. A held rule used to stay held on every run.
- **A seed on a small disk no longer prunes for space while it still has plenty** ([details](./README.md#disk-pressure)). On a 30 GB disk, pruning for space now starts when free space falls under 6 GB. It used to start under 20 GB free, two thirds of the disk. The warning that something else is filling the disk now fires once over 1 GB goes missing on a 30 GB disk. It used to take 10 GB.
- **Lifting the blocks of repos an earlier release pruned for size (B) or staleness (C) no longer brings disk pressure straight back** ([details](./README.md#blocks-the-tool-lifts-on-its-own)). `--apply` now stops lifting them once free space would fall to `PRUNE_TARGET_MARGIN_PCT` (5% of the disk) above the point where pressure starts. It used to lift them right down to it, so the same repos were soon pruned again.
- **A pruned repo whose block went missing is blocked again**, so the node stops fetching it. On a slow node a block could go missing right after the prune. The next `--apply` puts it back and logs a `# reblocked:` line.
- **A scheduled `--apply` or `--block-peers` run is no longer lost when another tool briefly holds the lock.** A run with no terminal now waits up to two minutes for it (`LOCK_WAIT`) before it aborts with exit 5. A run from a terminal still aborts at once.
- **`quarantine list` takes seconds on a quarantine of thousands of repos.** It used to take over a minute. When it cannot read the repos in the quarantine, it now exits 1 with `# ERROR cannot read the N repos` instead of printing an empty list.
- **The output header shows pressure under 1% with one decimal place**, so a small pressure no longer reads as 0% while the size (B) and stale (C) rules are pruning.
- **No more `tac: write error: Broken pipe` in the cron log** of a run that planned nothing.

## [0.8.0] - 2026-10-05

### Upgrading

Replace the script. Then do a dry run with the settings your cron job uses, which names anything missing. The media rule (F) now needs `gzip` and OpenSSL 3, and the malware rule (H) needs OpenSSL 3.

If you set `RULES` yourself, take out `E` and add `H`. The link-farm rule (E) is gone, and the malware rule (H) is new ([details](./README.md#rule-h-malware-operations)).

An `--apply` run may now lift the block on some repos an earlier release pruned, including a repo you had blocked by hand before it was pruned, because those releases did not record your block. A dry run lists the blocks the next `--apply` run would lift in `last-run/unprune-plan.tsv`. To keep a repo blocked, add its repo id to `deny.txt`. To keep every block as it is, set `UNDO=0`.

A script that reads the files in the audit directory must now skip lines starting with `#` ([details](./README.md#audit-trail)), and one that reads repo ids from an audit log must also skip the new `blocked-denied` and `blocked-malware` rows. Four files in `last-run/` are renamed, and `spam-domains.tsv` is gone:

| Before | Now |
|---|---|
| `spam-batches.tsv` | `D-spam-batch-templates.tsv` |
| `media-review.tsv` | `F-media-kept-few-seeds.tsv` |
| `media-unjudged.tsv` | `F-media-unjudged.tsv` |
| `parasite-peers.tsv` | `G-parasite-peers.tsv` |

### Added

- **`--apply` lifts the block on repos that rad-prune may have pruned by mistake.** These are repos whose verdict a later release withdrew, repos pruned for inactivity that one of their delegates pushed to again after the prune (needs `sqlite3`), known mistakes the script lists, and quarantined repos you add to `keep.txt` ([details](./README.md#blocks-the-tool-lifts-on-its-own)). A repo still in the quarantine goes back into storage.
- **You can name repos, identities and files to prune on sight.** `--apply` prunes and blocks each repo `deny.txt` lists and every repo a listed identity is a delegate of, and blocks the identity too ([details](./README.md#deny-list)). It also prunes a repo when at least 5 MiB of the files listed in `deny-files.tsv` make up half or more of what its delegates committed ([details](./README.md#copies-of-denied-files)). Pinned, private and your own repos, and repos in `keep.txt`, are spared.
- **Identities and repos that look like a malware operation are listed for you to review** ([details](./README.md#rule-h-malware-operations)). The malware rule (H) prunes and blocks nothing by default. With `MALWARE_PRUNE=1` it prunes every repo of an identity that created at least 2 matching repos, and an `--apply` run with `--block-peers` also blocks that identity. One matching repo on its own is listed for manual review but not pruned.
- **`rad prune check-mine` says which of your own public repos a seed running rad-prune would prune, and why.** It changes nothing, and exits `6` when a seed would prune at least one of them, or list one as possible malware ([details](./README.md#checking-your-own-repos)).
- **A run warns when something other than storage and the quarantine took more than 10 GB of free space.** It compares free space with the last `history.log` line, if that line is at most 8 days old.

### Changed

- **The size (B) and stale (C) rules prune only under disk pressure.** While free space is at or above the relaxed free-space threshold (`PRESSURE_RELAX_*`), the run's header marks them `waiting` ([details](./README.md#disk-pressure)). While they wait, `--apply` lifts the block on some repos they pruned before this release. Repos pile up during the wait, so the first unattended run under pressure may hold these rules back and exit `4`.
- **When one rule plans far more repos than usual, an unattended run holds back only that rule.** The other repos in the plan are pruned, and the run exits `4` ([details](./README.md#safety-and-recovery)). It used to prune nothing and exit `3`.
- **The media rule (F) catches more media dumps and spares more real projects.** It now prunes a repo with 6 MiB or more of images, video and audio, at most one README and almost nothing else, as `media-ratio`. A build file (such as a `Makefile` or `package.json`) now spares a repo, and a source file spares it from `media-dump` and `media-ratio` ([details](./README.md#rule-f-media-dumps)).
- **The output is redesigned, and in colour on a terminal.** `NO_COLOR=1` turns colour off.
- **`rad prune quarantine list` shows why each repo was pruned, and its name.**

### Removed

- **The link-farm rule (E) is removed.** `--apply` lifts the block on some repos it pruned ([details](./README.md#blocks-the-tool-lifts-on-its-own)). An `E` in `RULES` is ignored with a warning.

### Fixed

- **Your own and private repos can no longer be pruned when `rad ls` misses them or fails.** The run now checks each repo on disk too, and stops with exit `5` when `rad ls` fails.
- **A repo listed in `keep.txt` is no longer pruned or deleted from the quarantine.** A byte-order mark, a missing final line break or a relative `AUDIT_DIR` could make a run ignore the file, and a run deleted listed repos from the quarantine like any other. A `keep.txt` that cannot be read now stops the run with exit `5`.
- **A run stops instead of guessing when it cannot read what it needs.** That covers `config.json`, the disk's size, and a setting with a value it cannot mean, such as `2.5` or `2y`, which used to turn a check off without a word. A run that cannot write storage, the quarantine or the audit directory stops before it changes anything.
- **A stopped run no longer deletes expired repos from the quarantine.** A run stopped by the runaway caps or by an `n` at the prompt used to delete them first.
- **Fewer real projects are pruned by mistake.** The junk-name rule (A) spares an older project brought to Radicle with a word like `demo` or `test` in its name, and the spam-batch rule (D) no longer mistakes a repo's head commit for its description when this node holds the repo but does not seed it. `--apply` lifts the block on such repos that earlier releases are known to have pruned.
- **A weekly cron deletes a quarantined repo after 7 days (`QUARANTINE_DAYS`), not 14.**
- **A run that fails at something exits `1`.** That covers a repo it could not remove, a block it could not make or lift, and any unexpected error. It used to exit `0`, or pass on the failed command's code.
- **Fewer runs have to read every repo from scratch.** A run by hand and a run from cron no longer drop each other's cache, and changing a limit such as `MAX_PRUNE_*` no longer clears it.
- **rad-prune keeps working once `rad` drops `rad self --nid`.** rad 1.10 deprecates the flag.

### Security

- **A stranger can no longer get an older repo pruned as spam by later pushing a few repos shaped like it.** The spam-batch rule (D) now spares the member of a batch this seed saw before every other member.
- **A pusher can no longer shield a repo from the rules, or stop every run, with commit dates.** A ref dated 0 (1 January 1970), or more than a week ahead of this seed's clock, no longer counts.
- **A stranger can no longer get a repo pruned as a media dump by opening a patch or issue on it.** The media rule (F) now counts only the issues, patches and comments the delegates signed.
- **A line break in a repo's description can no longer get another repo pruned.** `rad ls` printed it as is, so the text after it read as another repo's row.
- **Control characters and invisible Unicode in a repo's name or description no longer reach the terminal.** An escape sequence or a right-to-left override there could change what the plan showed.

## [0.7.0] - 2026-09-10

### Upgrading

Replace the script. Nothing else has to change.

### Changed

- **The license is Apache 2.0 from this release on.** Use it, fork it, vendor it, run it commercially.
- **A run says where it writes.** The output header names the audit directory next to the home it read, so the plan, the per-run log and the quarantine can be found without waiting for the run to end.
- **A prune that quarantined something says how to get the disk back.** Quarantined repos still occupy disk, so the closing lines name the command that deletes them now, and say that it empties what earlier runs left in there too.
- **The repos the media rule could not judge are named, not just counted.** Any run that gets as far as a plan writes them to `last-run/media-unjudged.tsv`, beside the other evidence files, so the warning's count is something you can go and look at.

### Fixed

- **`--apply` reports its progress too.** 0.6.0 gave every scanning phase a progress line but left the pruning stage silent, so a large plan announced how many repos it was about to take and then said nothing for minutes, which reads like a hang. It now shows repos pruned, the share of the plan done and the time left while it unseeds, blocks and removes each one.
- **A run that could not read a single repo date no longer reports an empty plan.** Every rule needs a repo's age, so a run that could not read any dates skips every repo, and it used to print `prune 0 repos` and exit cleanly over a seed it had in fact read nothing from. It now stops and breaks down what it could not read. `MAX_SCAN_FAIL_PCT` (default=10%) is the failsafe that sets how much of a storage may be unreadable before that happens.
- **A phase no longer reports repos it never read.** It closes with `activity: 0 of 12000 repos` where it used to close with its own total whatever it had actually read.
- **The per-repo workers no longer need `bash` on `PATH`.** They run under the same shell as the script. On a `PATH` without `bash`, which is easy to build by hand for a NixOS or systemd wrapper, every worker used to die while each phase reported repos nothing had read.
- **A command missing from `PATH` is named before the run reads anything.** `rad`, `git`, `jq`, `awk` and the coreutils the rules call are all checked up front. A missing `git` used to fail once per repo, quietly, and the run then blamed storage it could not read.
- **`quarantine restore` stops when a command it needs is missing.** It is checked against the shorter list of commands the quarantine verbs actually use. A missing `dirname` used to put the repo back on disk, warn that it could not write the keep file, and carry on, leaving the next run free to prune it again.

## [0.6.0] - 2026-08-22

### Upgrading

The script is called `rad-prune` now, not `radicle-seed-prune`, so the download URL and the file it lands in have both changed. Nothing else has to change: put it anywhere on `PATH` and `rad prune` runs it. A cron job that names the old path keeps working as long as you leave that file where it is. If you install the new name instead, edit the cron job you already have rather than adding the README's new one beside it, or the job runs twice.

### Added

- **A run says how far it has progressed.** Each phase that walks repos keeps a line in the terminal with the repos read so far, the share of the phase done and the time left, and closes with what that phase cost. Until now a run on a large seed printed nothing for minutes at a stretch, so there was no telling a slow walk from a hung one. Where the output is a log or a pipe rather than a terminal, the same reading is printed as an ordinary line every 60 seconds; that cadence is `PROGRESS_SECS`, and `PROGRESS_SECS=0` turns off progress reporting entirely.

### Changed

- **`rad prune` runs it.** The script is called `rad-prune`, and `rad` runs anything on `PATH` named that way as one of its own subcommands, so the whole tool can be typed as though heartwood shipped it.

## [0.5.1] - 2026-08-13

### Changed

- **Rule F may now take the last copy this seed knows of.** `MEDIA_MIN_SEEDS` defaults to `0`, not `1`: a media dump no other node announces is pruned rather than kept and listed under `# review:`. The old floor made "make sure nobody else seeds it" the way to keep a dump. `MEDIA_MIN_SEEDS=1` restores it, review list included; pruning still quarantines for 7 days first.

## [0.5.0] - 2026-08-13

Adds content moderation next to disk reclaim: rule E (link farms), rule F (media dumps) and rule G (parasite peers). Pruned repos are quarantined for 7 days instead of deleted, the plan folds repetitive rows, an unattended run measures its plan against its own history, and `RULES` is one switch over all rules.

### Upgrading

Replace the script. Nothing else has to change.

Rules E, F and G are new and on by default, so read one dry run before you apply this release. Three names changed, and each matters only if you had reached for it:

| If you | Use instead |
| ------------------------------------------------------ | ------------------------------------- |
| set `SPAM_MIN_FAMILY`                                    | `SPAM_MIN_BATCH`                      |
| set `LINK_SCAN=0`, `MEDIA_SCAN=0` or `PARASITE_SCAN=0`   | a `RULES` without `E`, `F` or `G`     |
| grep plans or audit logs for `spam-family`               | `spam-batch`                          |

### Added

- **Rule E, link farms.** Prunes repos published to carry links rather than code: a domain counts as spam when many repos link to it but almost none from their own code, and a repo is pruned when its own delegates link it to `LINK_MIN_SCORE` such domains. Both counts are recomputed from storage every run, so there is no blocklist to maintain, and like `spam-batch` it defaults to a seed floor of `0` (`LINK_MIN_SEEDS=1` restores a floor).

- **Rule F, media dumps.** Prunes repos that are video, images or audio with almost no text, judged by file content rather than file names, and a second verdict, `media-batch`, catches the same media published across many repos ([details](./README.md#rule-f-media-dumps)). It keeps the last copy we know of by default, and it adds about 4 minutes to an uncached dry run on an 11k-repo seed.

- **Rule G, parasite peers.** Names peers whose identical file sits in many repos they do not own, and prunes nothing ([details](./README.md#rule-g-parasite-peers)). Blocking takes two opt-ins: the plan prints the `rad block` line for each named peer, `--block-peers` raises a prompt per peer, and `--block-peers --yes` answers those prompts in an unattended run (with neither a terminal nor `--yes` it blocks nobody and prints the commands).

- **Pruned repos are quarantined, not deleted.** A pruned repo is unseeded, blocked, then moved to `$AUDIT_DIR/quarantine/<rid>`, and is deleted for real `QUARANTINE_DAYS` (7) after it arrived there. `QUARANTINE=0` restores outright deletion.

- **Quarantine subcommands and a keep list.** Four verbs manage what past runs pruned:

  - `quarantine list` shows what is held, how long it has been held, and when each entry goes;
  - `quarantine restore <rid>...` puts the repo back in storage, clears the block, re-seeds it, and adds it to the keep list;
  - `quarantine delete <rid>...` (or `--all`) removes one entry now, without waiting for the window;
  - `quarantine purge` removes everything already past its window.

  The keep list is `$AUDIT_DIR/keep.txt`, one repo id per line and editable by hand, and a repo on it is excluded from every rule.

- **The plan says when the disk actually comes back.** With the quarantine on, the plan says `prune N repos, X GiB out of storage but still on disk for 7d, until a later --apply run deletes them` rather than `reclaim X GiB`, matching the completion line. `QUARANTINE=0` puts the reclaim wording back.

- **An unattended run refuses a plan far bigger than its own past runs.** It aborts when the plan is more than `RATCHET_FACTOR` (3) times the median of the last `RATCHET_RUNS` (8) applied runs, read from the history log; fewer than three past runs is not treated as a baseline. `--force` or an interactive confirmation gets past it.

- **A creation-date ledger, `$RAD_HOME/prune-audit/first-seen.tsv`.** The tool records when it first saw each repo, on every run including dry ones, and rules D, E and F age a repo by the older of that and its oldest ref date, so pushed dates alone cannot keep a repo forever young. Without the ledger it runs on ref dates alone, and says so.

- **Repeat runs reuse what they read last time.** Rules E, F and G keep what they read out of each repo in `$AUDIT_DIR/cache` and reuse it for any repo whose refs and size are both unchanged, which is nearly all of them week to week. On an 11,200-repo seed that took a run from about 10 minutes to about 3. The cache is dropped whole when the script changes, or when any setting it reads changes value; `CACHE=0` turns it off.

- **The plan reports what the run left alone**: a `# skipped:` line counting the repos that were unreadable, written too recently, or had no readable refs.

- **`--help` is a real help screen.** It lists the options, the quarantine verbs and the paths the run resolved, instead of dumping the script's several-hundred-line header comment. `quarantine --help` answers too, and an unknown verb names itself and exits `2`.

- **A `NEAR` column marks the rows that only just qualified.** It names any threshold a repo cleared by less than `NEAR_PCT` (20%), so a reviewer can see which verdicts rest on a hair rather than reading every row as equally certain. The summary under the plan counts them, and the audit log gains a matching final column.

### Changed

- **`spam-family` is now `spam-batch`**, and `SPAM_MIN_FAMILY` is now `SPAM_MIN_BATCH`. Same rule, plainer name.

- **Rule D measures age from a repo's creation, not its last activity.** Spam that comments on its own repos no longer resets the clock; rules A, B and C still measure last activity.

- **The plan's `AGE(d)` column shows the age the matching rule measured**: days since last activity for rules A to C, days since creation for D, E and F. Each per-run audit log gains a final `age_from_unix` column; the existing columns keep their positions.

- **Repetitive plan rows fold into summary lines.** Corpus verdicts (`spam-batch`, `link-farm`, `media-batch`) fold to one line per group once the group reaches `PLAN_COLLAPSE_ROWS` (20), while verdicts on a single repo are always listed in full; `PLAN_FULL=1` lists everything, including the evidence tables above the plan, which otherwise show only their top few entries.

- **Every run writes what it decided, untrimmed, to `$AUDIT_DIR/last-run/`.** The terminal folds repetitive rows and cuts each evidence table to its top few, so the full plan, the rule D templates, the rule E domains, the dumps rule F kept, the peers rule G accused and everything unreadable now go to six files, on dry runs as much as on applying ones. The run prints where they are, each file opens with a line naming the run that wrote it, and the next run replaces the set whole.

- **`RULES=ABCDEFG`, one switch for every rule.** A letter absent from `RULES` disables that rule, and a repo it would have claimed falls through to the next rule; `RULES=`, set but empty, means no rules at all. This replaces the per-rule switches `LINK_SCAN`, `MEDIA_SCAN` and `PARASITE_SCAN`, which are gone.

- **`du` now runs across all workers** instead of serially over the whole storage tree.

- **`history.log` spells the quarantine column `quarantine=on|off`** rather than `quarantined=0|1`.

### Fixed

- **Restoring a repo now clears its block on every rad version.** `quarantine restore` and the documented manual undo used `rad unblock`, which older heartwood does not have, so on those nodes the repo came back on disk and stayed blocked. Both now use `rad unseed`, which deletes the policy row whatever it holds.

- **A seed with thousands of spam batches or spam domains no longer dies while printing its own summary.** The `sort | head -5` pipelines that print the top five tripped the error trap via `SIGPIPE` under `pipefail`; the truncation now happens in the `awk` that formats the line.

- **Numbers no longer follow the operator's locale.** The script now runs under `LC_ALL=C`: under a comma locale mawk printed one internal value as `2,52e+10`, which the next awk parsed as `2`, silently zeroing the disk-pressure maths.

- **Rule E's canonical pass is filtered and capped like its other pass.** It used to spend the repo's read budget on commit and tree bytes and count links in commit messages the other pass never sees, so the two passes disagreed about what a repo's own code links to.

## [0.4.0] - 2026-08-11

Adds rule D (mass-generated spam repos), splits rule A by how strong its evidence is, lets the two conclusive spam verdicts take the last copy we know of, and fixes a parsing bug that could file a repo under the wrong RID.

### Upgrading

Replace the script. Nothing else has to change.

Rule D is on and adds a `spam-family` block to the plan (`SPAM_MIN_FAMILY=999999` turns it off), and `junk-id` and `spam-family` now default to a seed floor of `0`, meaning they can take the last copy this seed knows of (`JUNK_ID_MIN_SEEDS=1 SPAM_MIN_SEEDS=1` restores the old floor). Read one dry run before you apply this release.

### Added

- **Rule D, spam families.** Prunes bulk-generated repos on corpus evidence: names and descriptions are skeletonised, and a repo is pruned only when its name skeleton carries a random-id slot, at least `SPAM_MIN_FAMILY` repos share that skeleton, and at least `SPAM_DESC_AGREE_PCT`% of them agree on one description skeleton ([details](./README.md#rule-d-spam-batches)). On a real 11,684-repo seed it flags 974 repos in 10 template families and nothing else, in about 0.4s.

- **Two verdicts may now delete the last copy we know of.** `junk-id` and `spam-family` default to a seed count floor of `0`; every other rule keeps its previous floor, and `JUNK_ID_MIN_SEEDS=1 SPAM_MIN_SEEDS=1` restores the old behaviour everywhere.

- **Rule A is now two verdicts, `junk-name` and `junk-id`**, with separate seed floors (`JUNK_MIN_SEEDS` stays 1, the new `JUNK_ID_MIN_SEEDS` defaults to 0). The plan says which one fired.

- **Rule A treats a name that is nothing but a random hex id as disposable** (`0a1b2c3d4e5f`; both letters and digits required, so `12345678` and `facade` are left alone). `JUNK_ID_MIN_LEN=0` disables it.

### Fixed

- **The launch directory can no longer manufacture scan errors.** Started from a directory the running user cannot read, every `find` counted a `Failed to restore initial working directory` error; the script now resolves its paths against the caller's directory and anchors itself at `/`.

- **A repo whose description quotes an RID is no longer filed under the quoted RID.** The `rad ls` parser took the *last* `rad:z...` token on a row; it now takes the first, walks the trailing columns instead of counting fields, and keeps names containing spaces intact.

## [0.3.0] - 2026-08-03

Reliability release: every way the tool could report a confident answer it had not earned is now closed. No pruning rule changed.

### Upgrading

Replace the script. Nothing else has to change.

A dry run can now exit `5`, where it previously only exited `0` or `1`. It means the tool refused to guess and touched nothing.

### Fixed

- **`RAD_HOME` now reaches `rad`.** It was resolved but never exported, so every `rad` call queried the *default* home, left the other-seed count at zero for every repo, and the plan could only ever come out empty.

- **One unreadable repo no longer kills the run.** A live node can delete a storage directory mid-scan, which used to end the whole run; every walk now tolerates it, scan errors are counted and reported, and the affected repos are dropped from the plan.

- **Storage the tool cannot read is an abort, not an empty plan.** Run as the wrong user, it used to finish with `# PLAN: prune 0 repos` and exit `0`; it now stops with exit `1` and names the directory.

- **Failures now say where they happened**: line number, failing command, exit status.

- **A failed deletion is no longer reported as reclaimed disk.** Under `--apply`, each failed `rm` is named and the run warns when fewer repos were deleted than planned; the audit log still lists the plan, not the outcome.

### Added

- **`MAX_SCAN_FAIL_PCT`** (default `10`): abort when more than this share of storage could not be read, instead of reporting a small, plausible-looking plan.

### Changed

- **A blind run aborts (exit 5) instead of reporting "prune 0 repos".** The preflight (node reachable, NID resolvable, routing table non-empty) now runs on dry runs too, not only under `--apply`.

- **Environment variables are documented** in `--help` and the README: `RAD`, `RAD_HOME`, and every threshold. There are no tuning flags; `RAD_HOME` is the variable heartwood itself reads.

- **`--help` prints the full header** rather than a hardcoded line range that drifted out of date.

## [0.2.0] - 2026-07-01

### Added
- `--apply` now scans once, prints the plan, and prompts `[y/N]` before deleting when run in a terminal (it just applies non-interactively, e.g. under cron). A yes at the prompt also skips the runaway caps.
- `--yes` (`-y`) to skip the confirmation prompt.
- `--version` flag, and the version is now shown in the run header.
- `JOBS` environment variable to control the number of parallel workers.
- A test suite under `tests/` (`bash tests/run.sh`): a hermetic fixture (temp Radicle home, a `rad` stub, real bare git repos) that never touches the real node.

### Changed
- Big scan speedup, measured **~22x faster** on a ~7,900-repo seed (5m38s -> ~15s): one batched `du`, one `find` for mtimes, a parallelized `git` activity pass, and bash maps in the classify loop.
- Default parallelism is `cores - 1`, leaving a core for the running node; override with `JOBS`.
- Renamed `--restart` to `--restart-node`.

## [0.1.0] - 2026-06-28

### Added
- Initial release. Reclaim disk on a Radicle (heartwood) seed by pruning low-value repos.
- Dry-run by default; `--apply` to execute (`unseed` + `block` + delete storage, in that order).
- Selection rules: **A** junk-named & abandoned, **B** stale size outlier, **C** long-abandoned, each gated on a minimum other-seed count.
- Exclusions: pinned, private, and own repos, plus freshly-written and unknown-age repos.
- Activity signal reads the newest `creatordate` across all refs, so commits, issues, patches, comments, and reactions all count.
- Disk-pressure adaptivity: thresholds self-tighten as free disk falls, with hard floors that never scale.
- Runaway caps, an apply-time preflight, and a per-run audit trail (`prune-<ts>.log` + `history.log`) under `$RAD_HOME/prune-audit/`.
- `--restart` to flush the node inventory after a large run; a weekly `cron.d` recipe.
- PolyForm Noncommercial 1.0.0 license.
