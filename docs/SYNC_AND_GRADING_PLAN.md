# Litmus: cross-device progress and grading plan (29 November 2026)

Nothing in this plan is built yet.

## Part 1. Keeping progress across a student's devices

### How progress is saved today
| Data | Where |
|---|---|
| Profiles, name, grade, picture, daily goal | `UserDefaults` |
| Coins, streaks, study minutes, sessions, day log, streak freezes | `UserDefaults`, one set of keys per profile |
| Concept mastery, attempts, answers waiting to be re-checked (with transcripts) | SwiftData, one store per profile |

There is no login and no sync. `Litmus.entitlements` has Family Controls only.

### Login
No separate login is needed for sync. CloudKit's private database belongs to the iCloud account already on the iPad.
Sign in with Apple identifies a person to an app or its server. It does not store or sync progress by itself, so it adds nothing unless Litmus gets its own server.

Limits to accept first:
- Progress follows one Apple Account. A device signed in to another account does not see it.
- On a shared iPad, every Litmus profile syncs under that iPad's account.
- Without iCloud, or offline, the app must keep working from local data.

### Options
| Option | What Apple's documentation says | Fit |
|---|---|---|
| `CKSyncEngine` (iPadOS 17+) | Manages CloudKit sync; the app supplies the records and handles events, and must save the engine's state. Needs the CloudKit and remote-notification entitlements. | **Recommended.** The app decides how two devices' changes are merged. |
| SwiftData automatic iCloud sync | No unique constraints; relationships must be optional; the production schema can only be added to. | `ConceptProgress` and `ProvisionalRecord` use `.unique`, and half the data is not in SwiftData. Merging is not under our control. |
| `NSUbiquitousKeyValueStore` | 1 MB and 1024 keys in total; "don't store personal or sensitive information"; requires App Store distribution. | At most for harmless settings, not progress. |

Sources: developer.apple.com/documentation/cloudkit/cksyncengine-5sie5, .../swiftdata/syncing-model-data-across-a-persons-devices, .../foundation/nsubiquitouskeyvaluestore

### Not losing progress: merge rules
| Data | Rule |
|---|---|
| Coins | Stop syncing a balance. Record each earn and spend with its own ID; the balance is their sum. Two offline devices then neither lose nor double coins. The current balance becomes one opening entry. Decide what happens if two offline devices spend the same coins. |
| Sessions, day log, active days, frozen days | Combine both sides, removing duplicates by ID or day |
| Streaks and weekly rows | Work them out again from the combined days |
| Mastery | "Ever mastered" stays true if either side has it; current status comes from the newest attempt; attempts are combined by `attemptId` |
| Profile settings | Newest change wins, per field |
| Transcripts (`ProvisionalRecord`) | Do not sync. They hold the student's own words. |

**A problem to solve first:** every device's first profile uses the storage key `""` but has its own random ID. Two devices set up separately would show two profiles, or mix them if matched by storage key. On first sync, ask: "Is this the same learner?" Never merge by name alone.

Deleting a profile or resetting the app must also sync, or deleted data returns from the other device. The app must say clearly whether Reset removes the iCloud copy too. An iCloud account change must not mix two people's data.

### Order of work
1. Put all progress behind one local store with stable IDs; migrate from `UserDefaults`, keeping the old keys as a backup. Test the migration.
2. Add the coin ledger and the merge rules as plain code with tests (two offline devices, delete against edit, running twice).
3. Add `CKSyncEngine` with the private database.
4. Update the Privacy screen ("saved on this iPad only" will no longer be true) and the App Store privacy details.
5. Test on two real devices, then promote the CloudKit schema to production.

Needs from you: the iCloud capability requires an active Apple Developer account with admin permissions (not checked for this team), and two real devices.

## Part 2. Letting students pass in their own words

### Where it stands
- On the hold-out set (concepts not used for tuning), the shipped setup got 25 of 40 as labelled, with 0 false passes. About 5 of 20 correct answers passed.
- On the tuned development set: 31 to 32 of 53 correct answers passed, 0 false passes.
- All of these answers were written by the developer, not students. Nothing has been run on a physical iPad.
- Scored screening (0/1/2) stays off: it still allowed one false pass.
- `NLEmbedding` stays off: its distances did not separate right from wrong statements.

### The data asks for too much
Heuristic audit of all 63 chapters (961 concepts, 2404 required checks on core key points):
- Median length of a requirement: 24 words. 1084 are 25 words or longer.
- 690 are both that long and a list of several items; they affect 467 concepts.
- Only 2 checks have accepted phrasings.
- All 961 concepts are marked `pending` review.

In saved development, stress and hold-out runs, on answers that **should** pass, long list requirements went uncredited in **12 of 55 cases (22%)**, against **14 of 164 (9%)** for other requirements. These runs used scored screening with the guard (not the shipped setting), the sample is small, and this shows a link, not a proven cause.

Some requirements also look stricter than the card text. In `sci10_ch1_t1_c1`, the card says "any of these observations helps us decide", but the core check `chk_sci10c1_cr_signs` names all four. The content owner should decide what a student must say.

### Plan: fix what is demanded, keep the guards
1. **Set the rule before editing:** a required check is one idea a good student would have to say. Examples, names, dates and extra list items become optional, or "any N of these" (the data format already has an `nOf` pass rule). Years stay required where the year is the point.
2. **Freeze a new unseen test set first**, written from the textbook by someone who has not seen the new rules, including wrong, reversed, list-only and wrong-topic answers.
3. **Pilot one chapter.** Split from the textbook, not from failed answers. Do not add phrasings to make particular test answers pass.
4. **Measure with the shipped setting:** required result is 0 false passes, 0 wrong-topic passes, 0 keyword-list passes. Then compare how many correct answers pass. Run each set more than once, because results vary.
5. Only if the pilot helps, continue chapter by chapter with the content owner's approval.

Apple frameworks stay as they are: Foundation Models on the device decides yes or no with quotes; `NLTokenizer` and `NLTagger` support the guards; code decides the outcome. Private Cloud Compute is not proposed: it would send answers off the device. Apple's Foundation Models documentation also lists an evaluation framework that is worth checking for the test runs (not yet examined).

### From the Generative AI guideline
The guideline asks apps to say where AI is used and that it can be wrong, to let people retry, and to offer voluntary feedback. Retry exists. Still to add: a plain "this check can be wrong" line on results, and an optional "I think this is wrong" button saved on the device.
