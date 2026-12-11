# Chapter JSON format for Class 6, 7 and 8 (and every other class)

This is the format the compiler (`Tools/compile_curriculum.py`) and the app already read for Class 9 and 10. Class 6 to 8 use the same format; only
`gradeLevel` changes. Files in this folder:

| File | What it is |
|---|---|
| `class_6_8_chapter_template.json` | A complete sample chapter (2 concepts, 5 key points, 8 checks, 2 misconceptions, 2 cause links, 1 hand-written phrase rule). It compiles with 0 errors and 0 warnings and passes the lint with nothing to fix. |
| `sample_textbook_text.txt` | The extracted-book text the sample's quotes are checked against (format of `Curriculum/pdf_text/*.txt`). The text is written for this template; it is not from an NCERT book. |
| this file | What every field means and the rules for filling it. |

Copy the template to `LitmusApp/Resources/Chapters/ncert_<Subject>_<class>_ch<N>.json` (for example `ncert_science_7_ch1.json`) and replace the sample
content. The sample files themselves must stay in `docs/templates/` so they are never compiled into the app.

## The shape

```
chapter
├─ schemaVersion 4, schemaRevision 1, framework "NCERT"
├─ gradeLevel "Class 7"            ← the only place the class is written (must be "Class <number>")
├─ subject "Science"               ← "Science" or a social science subject ("Civics", "Geography", "History", "Economics", ...)
├─ book, chapterNumber, chapterName, sourceStatus, pageVerification, review
├─ articulationChecks[]            ← 2 code-graded checks every chapter has (complete sentences, uses a chapter term)
├─ chapterVocabulary[]             ← the chapter's terms; also used to correct misheard speech
└─ topics[]                        ← the headings of the chapter
   └─ concepts[]                   ← one idea the student can explain in a minute or two (this is "a topic" in the app and in the reports)
      ├─ conceptId, label, headingType, sourcePages[]
      ├─ cardText                  ← the textbook passage for this concept; shown on the card AND given to the grader as the source of truth
      ├─ hint, probe, causeChain   ← the short question, the full prompt, and the cause -> effect chain in one line
      ├─ causeLinks[]              ← "connects A to B" checks across key-point checks
      ├─ keyPoints[]               ← the ideas to be explained
      │   └─ id, weight, role, text, followUp, assessment{ requiredEvidence[], passRule, checks[], misconceptionIds[] }
      ├─ acceptedExamples[], extraExamplesOk[]   ← the book's activities, figures and exercises that a student may mention; kept for reference, the grading engine does not score them
      ├─ misconceptions[]          ← the commonest wrong ideas: id, wrong, fix
      └─ verify[]                  ← page + exact quote + which key points it supports
```

## Field rules (the compiler enforces all of these except the class string and the naming convention)

- **`schemaVersion` 4, `schemaRevision` 1**, `review.status` `"pending"` or `"approved"`.
- **Ids are unique in the chapter** and by convention carry a chapter prefix: `chk_` (key-point check), `lnk_` (cause link), `misc_` (misconception), concept `<prefix>_t1_c1`, key point `<prefix>_t1c1_kp1`.
- **Concept:** `sourcePages`, `verify`, `cardText`, `hint`, `probe`, `causeChain`, `keyPoints` may not be empty; at least one key point has `role: "core"`; every misconception must be linked from a key point's `misconceptionIds`; every key point must be supported by at least one `verify` entry.
- **Key point:** `role` is `core` (must be explained), `supporting` (counts towards the weighted score but a missing supporting idea does not block a pass by itself) or `extra`. `weight` is a whole number (2 for core and 1 for supporting in 3,174 of the 3,196 existing key points). `passRule` is `allRequired` (every `isRequired` check yes), `anyOf` or `minCount:N`.
- **Check:** `id`, `criterion`, `isRequired`, `lexical` (`"never"` or `"evidence"`: use `"evidence"` only when the textbook's own phrase may be accepted from the student's words), optional `followUp`, optional `acceptedPhrasings`.
- **A follow-up must not give the answer away:** it may not contain a whole `requiredEvidence` phrase that is not already in the concept's label or probe.
- **Quotes:** each `verify.quote` must appear on the printed page it names in the extracted textbook text (`Curriculum/pdf_text/<book>.txt`, registered in `Curriculum/pdf_sources.json` with `python3 -I Tools/compile_curriculum.py detect-sources`).
- **`acceptedPhrasings`** (optional, on a key-point check only): a hand-written rule needs at least 3 anchor groups with at least 2 phrases each, and a reviewer `note` when the key point has a misconception. Normally leave it out: `Tools/derive_phrasings.py` writes rules for the checks that can safely have one.

## How to write the content so it grades well (what the Class 9 and 10 data taught)

These are not compiler rules; `python3 -I Tools/lint_chapter.py FILE.json` checks them and the sample passes it.

1. **The `cardText` must say everything the checks need.** The grader tells the model that the card is the source of truth. In the Class 9 and 10 data 16% of the evidence phrases were not in the card, and the book's own card text failed the checks for many topics. Every `requiredEvidence` phrase must be word for word in the `cardText`, and the card should contain the key points' sentences. (The lint reports a missing phrase as an ERROR.)
2. **One idea per check, one sentence for the criterion** (30 words at most, two parts at most). A check that lists four things can only pass when all four are said, and no single sentence of a student answer holds all four, so it can neither get a phrase rule nor be judged reliably.
3. **Do not put figures or example names into a required criterion** unless the number or the example is the idea. Say what the example shows. Mark a detail the student may add as a non-required check (`"isRequired": false`), as the sample's `chk_sample_starch` does, or list the book's example in `acceptedExamples`.
4. **Write the criterion in the textbook's own words** where you can, so the same words can be found in the card and in the evidence list.
5. **Core key points: 2 or 3 per concept, each with a follow-up question** that asks for the idea without naming the answer.
6. **Give every concept a misconception** (the wrong idea students really hold) with the correct idea as `fix`, and link it to the key point it contradicts.
7. **Keep concepts small:** a card of 120 words or fewer is typical; the lint warns above 200 because the model's context is limited.
8. **Younger classes:** use the words children use in the criterion's plain wording and keep sentences short; the evidence phrases still come from the book.

## Make the file, step by step

1. Put the book's extracted text in `Curriculum/pdf_text/<name>.txt` (format: `===== PDF_PAGE n LABEL x =====` lines). On a Mac, `Tools/extract_pdf_text.swift` makes it from the NCERT PDF (`xcrun swiftc -O Tools/extract_pdf_text.swift -o /tmp/extract_pdf_text`, then `/tmp/extract_pdf_text fees101.pdf > Curriculum/pdf_text/fees101.txt`); open the result and check that the pages have text. Register it with `python3 -I Tools/compile_curriculum.py detect-sources` once the chapter file exists.
2. Fill in the chapter from the template. A compact way to write many concepts is `Tools/chapters/dsl.py` (see `Tools/chapters/geo4.py`), which checks every quote as it builds the file.
3. `python3 -I Tools/lint_chapter.py LitmusApp/Resources/Chapters/<file>.json` until there are no errors.
4. `python3 -I Tools/compile_curriculum.py` (writes nothing if it finds an error).
5. Rules: `python3 -I Tools/derive_phrasings.py candidates OUT.json`, the gate (`GATE_IN=OUT.json GATE_OUT=GATE.json Tools/model_experiments/run.sh gate`), `apply`.
6. Card-text test on the real model (every topic's own card text must pass) and a separate held-out answer set for the class: see `docs/ADDING_CLASSES_6_TO_8.md`.
7. The app changes that a new class needs (chapter list, grade pickers, grading role line) are in `docs/ADDING_CLASSES_6_TO_8.md`.
