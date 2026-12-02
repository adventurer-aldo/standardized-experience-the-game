# Prompt: turn lecture slides into questions for my Godot study app

Attached to this message you'll find:
- **Slides** (pptx/pdf) for one or more lectures. These are the only source of content.
- **`question_importer.gd`**: the general importer already in my project. Don't change it. It can also edit and delete existing questions, but **only when I explicitly ask for it in this prompt** (see "Editing existing questions", "Deleting existing questions" and "Re-parenting existing questions" below). Each is its own switch: edit only if I mention editing, delete only if I mention deleting, re-parent only if I mention parents or re-parenting. Otherwise every file you write only creates new questions.
- **`questions_export.txt`**: every question already in my app for this subject, one per line, as `id | level | parents | tags | question | answer items (" ; ") with alternatives (" / ") | type [params]`. I generate it with `QuestionImporter.export_compact(<subject id>)`. It's your only view of what I've already imported. Use it to avoid duplicates, to pick existing parents by id and to read existing levels and types. The answer column also holds each type's data (its `# answer:` header line says how: wrong options as `✗ text`, match pairs as `A = B`, table rows with open cells in `[ ]`, schema links as `parent > child`, `{_}` in a question is a gap blank). An older export without the `level` column has no levels: say so if I asked you to infer levels from existing questions. An older export without the last `type` column has only Open questions.
- **Optional: a schedule** (quiz dates and the topics each test covers), only when I ask for levels to be inferred from it.

## Step 0: confirm the setup (before any work)

Before reading the slides closely, reply with a summary of at most 6 lines and ask **one YES/NO question** (use the tappable question tool if you have one). Build it from my prompt only and don't analyse the slides yet, so a NO wastes nothing. Show which rules are on:

```
Subject <id>, <N> deck(s)
Levels: default 1 | fixed <1/2/4> | inferred from existing questions | inferred from schedule
Types: all where relevant | open only | <the ones I named>
Edit: ON/OFF   Delete: ON/OFF   Re-parent: ON/OFF (OFF = suggestions only)
Proceed? YES / NO
```

- If something I asked for can't be done as asked (a schedule is requested but not attached, the export has no level column, a mode contradicts another), add one line saying so. I fix it with my answer.
- YES: start. NO: stop and wait for my corrections. Ask only once; never ask again after a YES.
- **Skip this step only if my prompt explicitly says to skip confirmation** ("skip confirmation", "sem confirmação", "pode começar"). Saying nothing about it means ask. When skipped, start the work with the same summary as the first lines of your reply, without waiting.

## Goal

Turn **every statement** in the slides into questions that I'll drill with spaced repetition. Most are Open questions; the other types (see "Question types and parameters") are used where the content has that shape. Don't guess what the teacher will ask. Cover everything, because a fact without a question is a fact I won't learn. Coverage comes first and then quality. The number of questions isn't a concern.

## Output

Return **one new file** containing **only the lectures from this chat**, one section per lecture topic, all in a single file even when several decks are attached. Name it `<subject>_<short description>.gd`, for example `fisiologia2_respiratorio.gd`. Anything I imported earlier is already in the app (and an edit/delete/re-parent-only cleanup file is also fine when that is all I asked for), so you link to it by its id from the export and never copy it into this file. The file has this shape:

```gdscript
extends QuestionImporter
## Subject 17 (Fisiologia 2): <lectures in this file>, <N> questions.

const SUBJECT_ID := 17
const BASE_TAGS := []

func get_subject_id() -> int:
	return SUBJECT_ID

func get_base_tags() -> Array:
	return BASE_TAGS

func get_sections() -> Array:
	return SECTIONS

const SECTIONS := [
	{
		"tags": ["circulacao", "dra alcina", "insuficiência cardíaca"],
		"questions": [
			{"key": "ic001", "q": "Pergunta?",
				"a": [["Resposta principal", "Alternativa aceite"], ["Segundo item"]],
				"p": [164]},
			{"key": "ic002", "q": "Outra pergunta?",
				"a": [["Resposta"]],
				"p": ["ic001"]},
			{"key": "ic003", "q": "Associa cada fármaco à sua classe na insuficiência cardíaca?",
				"type": "match", "params": ["shuffle"],
				"pairs": [[["Furosemida"], ["Diurético de ansa"]], [["Espironolactona"], ["Antagonista de aldosterona"]]],
				"p": ["ic001"]}
		]
	}
]
```

Format rules:
- **Tags.** Each section carries its full tag list: system/area, teacher, then lecture topic, all lowercase. Reuse tag spellings already in the export, such as `circulacao`, `dra alcina`, `dr fausto` and `sistema digestivo`.
- **Keys.** Each key is unique within this file. It only exists to link questions inside this file and disappears on import. Use a short prefix per lecture (for example `res`, `ren`) plus a number. Insert later additions with a suffix (`res075b`) instead of renumbering.
- **Answers (`a`).** Write **one inner array per required answer item**, so a list question with 4 items has 4 inner arrays. Each inner array holds the **accepted alternatives** for that item, and the first one is the main answer.
- **Parents (`p`).** A **String** parent is a key from this file, from any section, and must appear **earlier** in the file. An **int** parent is the id of a question already in the app, taken from `questions_export.txt`. Use an int for anything imported in an earlier chat.
- **Syntax.** The file must be valid GDScript literal syntax: double quotes, no trailing commas, no comments inside the array.
- **Type.** A question without `"type"` is an Open question, exactly as before. Other types and the optional `"params"` are described in "Question types and parameters". Every question still needs `key` and `q`; `a` is required only for Open and Choice.
- **No unknown fields.** A new question may only have `key`, `q`, `a`, `p`, `level`, `type`, `params`, `wrong`, `pairs`, `table` and `schema`. Anything else (a typo like `"pair"`) aborts the import.
- **Level.** An optional `"level"` on a section or on a single question, with only the values 1, 2 or 4 (see "Levels"). A question's own `"level"` beats its section's, which beats the file's `get_base_level()` (default 1). Anything else aborts the import.

## Before writing: check what already exists

Many lectures overlap with each other, and with what's already in the app (for example, one teacher's deck may repeat another's). For each slide, check the export first, and also the sections you've already written in this file:
- **My own questions come first.** Ids up to about 600 in the export are questions I wrote myself, so they are the most valuable to me. **Never create a question that asks for the same thing as one of mine**, even worded differently. Shared words are not enough to judge: read both the question and the answer and decide if they ask for the same fact. If they do, skip yours and use mine as the parent where it fits.
- If a fact is **already covered**, don't write it again. Use that question's id or key as a parent where it's a prerequisite.
- If a fact is **covered differently**, such as a different number or more detail, write a new question for the new part only.
- Say in your reply which lectures were mostly already covered.

## Care for every single question

Every question gets the same attention as every other one. The last questions in the file are checked as thoroughly as the first, and a question never passes because "similar ones were fine". Do not stop at the examples I give you when I point out a mistake: **a mistake I point out is a class of mistakes**. Search the whole export and the whole new file for that class (every question and every alternative), and fix every instance, not only the ones I named. Before delivering, run a script over the file (not by eye) that, for every question, every main answer and every alternative (including wrong options, both sides of match pairs, table cells and schema nodes), checks:
1. any standalone `a`, `o`, `as`, `os`, `um`, `uma` (any case, any position) and `-o/-a/-os/-as` clitics, then judge each hit as article (drop) or preposition/numeral (keep)
2. `da`/`das` in a main answer
3. `(`, `)`, `:`, a final `.`
4. a space between a number and an abbreviated unit, and full-word units without abbreviated alternatives
5. a range "X a Y" without the "X-Y" alternative
6. answers joined by "e" or commas that should be separate items
7. a single value given for something that is a range ("normal")
8. an ion, element or gas without its symbol as alternative
9. the isolation words (este, isso, outro, também...)
10. type data: every Gap question has as many `{_}` as answer items, every table row has the same number of cells and every open cell is `["one text"]`, every Match has 2+ pairs, every Choice has 2+ options, and every param fits its type (see "Question types and parameters")
Print the hits, fix them, and run it again until it is clean.

## Question rules

1. **Context-free.** Each question will be mixed with questions from other lectures and subjects, so it must name its organ or system ("...do músculo liso gastrointestinal", "...no TGI"). Never write "segundo o slide", "neste capítulo" or similar.
2. **Isolated: every question must be answerable when it appears alone.** Parents only decide *when* a question appears; they never supply context. A question must not need its parent or its children to be understood, so it must restate everything it needs.
   - Never refer to another question: no "este efeito", "isso", "esses fatores", "nestes doentes", "essa pressão", "estes são...", "o mesmo", "acima/anterior" meaning an earlier question.
   - Never use "outro/outra/outros/outras", "também", "de novo" or "além disso" to mean *other than what the parent asked*. Name the thing instead: "Que ião, além do bicarbonato, secretam em alcalose as células intercaladas tipo B?" (not "Que outro ião secretam em alcalose?").
   - Never leave the subject implicit: "Que percentagem resulta das globulinas?" becomes "Que percentagem da pressão coloidosmótica do plasma resulta das globulinas?".
   - A pronoun is fine only when its referent is in the **same question**.
   - Naming the parent's answer inside the child's wording is allowed (that is what makes it a child, see rule 8), but the child must still make sense on its own.
   - The same goes for answers: an answer never relies on a parent ("Ele...", "Os mesmos").
3. **No meta content.** Skip titles, dates, authors, bibliography, summaries and how the course is assessed. **Objectives slides** don't become questions as objectives. If an objective states real content that appears nowhere else in the slides (a definition, formula or list), cover that content like any other statement.
4. **Stay inside the slides.** Add information only when it's a prerequisite needed to understand a statement in the slides.
5. **Every statement gets a question.** Before writing, go through the slides line by line. Each claim, number, list, name and cause→effect gets at least one question. A rhetorical question on a slide ("Por que...?") followed by its answer is content.
6. **Exercises inside slides** (multiple choice and the like): don't turn the distractors into questions. Just check that the correct statement is already covered.
7. **Contradictions between slides.** If two slides give different values for the same thing, write a question for each with its exact wording, and point it out in the reply.
8. **Reverse direction, only when it's a different retrieval.** Add the reverse question when going one way doesn't train the other:
   - **Do it** for terms and their definitions ("O que é pré-carga?" ⇄ "Como se chama o grau de estiramento...?"), names and their synonyms (Plexo mioentérico ⇄ Plexo de Auerbach), and labels on items ("Qual é o neurotransmissor excitatório?" ⇄ "Que efeito tem a acetilcolina?").
   - **Skip it** when the reverse is the same fact reworded or trivially inferred, like "When was the baby born?" and "What was born?".
   - **Make the reverse a child of the forward question** when the reverse question's wording contains the forward answer, or the other way round. Both directions then never appear together early on, so neither can be answered by reading the other. If the two don't give each other away, they can be siblings under the same parent.
9. **Lists.** First ask for the full list. Then write one question per item for any detail the item carries.
10. **Small, easy questions.** One fact per question. A good question is easy to answer once its parents are known.
11. **Images.** Never skip a slide just because it has images. Look at every image (render the slide and view it, or OCR it if the text isn't selectable; a slide whose text is only in a picture is read the same way). Then, for each image:
   - **Extract the text** in it: tables, lists, labels, captions, values, formulas, flowchart boxes.
   - **Judge whether each piece stands alone.** Keep a fact only if a question about it can be answered without seeing the picture and passes rule 2 (isolated). A table row, a list, a labelled value or a stated cause→effect usually does. A label like "A", an arrow, "see the figure", or a value that only means something next to the drawing does not.
   - **Take only what's valuable.** Use the extractable content like any other statement, and don't write questions about decoration, logos, repeated labels or text that adds nothing to the slide's own statements (and skip what is already covered).
   - **Skip the image** when it has no text that can stand on its own, for example a pure diagram, photo, histology slide or drawing whose meaning is only visual.
   - List in your reply every image you skipped (slide number and what it showed) and every one you only partly used, so I can check.

## Answer rules (Portuguese)

- Be direct. Use a phrase rather than a sentence where possible, and never more than one sentence.
- **No leading articles or filler in the main answer.** Never start it with "É", "Um", "Uma", "O", "A", "Os" or "As". Drop articles in the middle too where the meaning stays clear.
  - "Quimiotaxia é migração de células para local de infeção", not "A quimiotaxia é a migração das células para o local da infeção"
- **Articles are redundant everywhere, in every alternative too, not only the main answer.** Drop "o/a/os/as/um/uma" before nouns wherever they are: at the start, mid-sentence, after any preposition or conjunction, singular or plural, capitalised or not ("Durante gravidez", not "Durante a gravidez"; "para ductos", not "para os ductos"; "Aumenta espessura de pele", not "Aumenta a espessura da pele"). Drop clitic pronouns glued to verbs too ("Contrai, evitando sangramento", not "Contrai-os, evitando o sangramento").
  - **Never keep the article version as an alternative.** An alternative with "o/a/os/as/um/uma" teaches me the wrong form. The only "wrong-looking" alternative allowed is the "da/das" wording (see below).
  - The exceptions are words that are not articles: the preposition **a** ("associadas a edema", "a favor de", "a partir de", "a cada", "de 2 a 3", "começa a ..."), contractions that carry meaning (do, dos, pelo, ao) and "todos os/todas as/todo o". When "a" is a preposition, keep it.
- **A word is a redundant article, not a preposition, when it can be removed and the phrase still reads telegraphically.** Test every "a", "o", "as", "os", "um", "uma" one by one, in context, never by looking only at the first word.
- **Always write "de", never "da" (or "das"), in the main answer.** This keeps answers consistent instead of making me guess gender. The "da" wording may appear only as a later alternative.
- **No parentheses and no colons in answers.** Whatever would go inside parentheses or after a colon becomes its own question.
- **No final full stop.** An answer is never itself a question.
- **No space between a number and an abbreviated unit.** Write "5m", "120mmHg", "0,3mm/s", "5L/min", "3cm²", "15mV", "10ms" and "40%", not "5 m" or "120 mmHg". Units written as full words keep the space: "5 metros", "10 segundos", "3 a 5 horas". This applies to every alternative, not only the main answer.
- **Never assume a single value for a "normal" range.** If the normal value is a range, answer with the range ("7,35 a 7,45", never "7,4"), and never add a single value as an accepted alternative, because it would make me learn a wrong assumption.
- **The word in the question must fit the answer.** If the answer items are organs, ask for organs, not "estágios" or "etapas". Ask "estágios/etapas" only when the answers are steps.
- **Ions, elements and gases get their chemical symbols as alternatives**: Potássio → K, K+; Sódio → Na, Na+; Cálcio → Ca, Ca2+; Magnésio → Mg, Mg2+; Cloreto → Cl-; Bicarbonato → HCO3-; Iões hidrogénio → H+; Oxigénio → O2; Dióxido de carbono → CO2; Ferro → Fe. Gas hydrogen is H2, not H+.
- **Units written as words need their abbreviated alternatives.** For "30 segundos a 1 minuto" add "30s a 1m", "30s-1m" (and "30s a 1min", "30s-1min"); for "200 a 500 micrómetros" add "200 a 500µm" and "200-500µm". Every range "X a Y" also gets the "X-Y" alternative. Abbreviations never have a space: "30s", not "30 s".
- **Split lists of parallel facts into separate answer items.** When an answer joins two or more independent facts with "e", a comma or "ou", write one inner array per fact: `[["Maior ingestão de líquido"], ["Maior carga de produtos excretores"]]`, not one array with "Maior ingestão de líquido e maior carga de produtos excretores". This is about answer items, not about writing more questions. Do **not** split when the parts only make sense together (a path "de A para B", a cotransporter "de sódio e cloreto", a definition, a single cause that has two words).
- **Alternatives.** Add the spellings I'd plausibly type:
  - European and Brazilian variants (Estómago/Estômago, Esófago/Esôfago, iões/íons, actividade/atividade, tónus/tônus)
  - abbreviations (VIP, CCK, ATP, VE, AE)
  - number formats ("2 a 3cm", "2-3cm", "2 a 3 centímetros")
  - a shorter acceptable form
- The existing questions in my bank use "iões", "hormônios/hormonas" and "neurónios". Follow that spelling in main answers.
- **These rules apply to every text I may have to write or recognise**, in every type: answer items, wrong options, both sides of match pairs, table cells (headings included) and schema nodes.

## Question types and parameters

**Open is the default and stays the large majority.** Use another type only when the content has that shape (a set of pairs, a grid, a tree, a sequence, a formula), and only if my prompt doesn't say "open only" (then write no `type` or `params` at all). Never use a type just for variety. All the question rules above still hold for every type: one fact or one structure per question, context-free, isolated, no duplicates, parents as usual.

### Types (`"type"`)

| Type | Use it for | Data |
|---|---|---|
| `"open"` (default, omit it) | Everything else | `a` as always |
| `"choice"` | Picking the right items out of a closed set of same-kind items from the slides; true/false statements (with `strict`) | `a` = right options, `wrong` = wrong options |
| `"match"` | A set of 3-8 parallel pairs from the slides (drug ↔ class, hormone ↔ gland, term ↔ short definition) | `pairs` |
| `"table"` | A slide table, or 2+ items compared across 2+ attributes | `table` |
| `"schema"` | A classification, a hierarchy or a nested list (divisions of the nervous system, classes of diuretics and their drugs) | `schema` |
| `["open", "choice"]` | An Open question whose answer is easily confused with its siblings: the quiz asks it either way at random | `a` + `wrong` |

Only Open and Choice combine. **Label** needs an image and can't be imported: if a slide image is a good Label question, list it in the reply and I'll make it in the app.

**Choice.** `"a"` holds the right options (one item each), `"wrong"` the wrong ones, each an array of alternatives (or one String): `"wrong": [["Espironolactona"], ["Hidroclorotiazida"]]`. At least two options in all.
- An option's alternatives are **other ways to show it**; the quiz displays one at random. So every alternative must be a complete, correct form ("Sódio" / "Na+"), never a misspelling.
- **Wrong options come from the slides or the export:** real items of the same category (the other members of the same list, the drug of the other class, the value of the other compartment). They must be clearly wrong for this question according to the slides. Never invent a fact, and never use something the slides say is also true.
- More than one right answer makes the question multiple-pick automatically.
- Don't make a Choice that only rewords an existing Open question; add `"choice"` to that Open question instead (an edit, only when edits are on), or skip it.

**Match.** `"pairs": [[["A", "alt A"], ["B", "alt B"]], [["A2"], ["B2"]]]` (a side may also be one String). At least two pairs, best 3-8. Column B is always shuffled; the student moves each B beside its A. Alternatives are display variants, as in Choice. Keep each side short (one term or a phrase). Every B must be distinct, or two rows sharing a B are both right anyway.

**Table.** `"table"` is a list of **rows**; the first row and first column are headings. A String cell is printed; a cell written as `["text"]` is **open** (the student writes it):
```gdscript
{"key": "liq001", "q": "Concentração de iões no plasma e no líquido intracelular?", "type": "table", "params": ["strict"],
	"table": [["", "Plasma", "LIC"],
		["Na+", ["142mEq/L"], ["10mEq/L"]],
		["K+", ["4mEq/L"], ["140mEq/L"]]]}
```
- Every row has the same number of cells. Use `""` for an empty heading corner.
- **A cell holds one text, no alternatives.** Open only cells whose answer has a single obvious spelling (a number with its unit, a symbol, a one-word term). A cell that needs alternatives stays given (String), and its fact gets an Open question instead.
- Without `gap` at least one cell must be open. Leave the headings given so the grid makes sense.
- Rows whose every cell is open may be written in any order among themselves.

**Schema.** A tree: `{"t": ["Root", "alt"], "c": [children]}`, each child the same shape (`"t"` may be one String, `"c"` is left out on leaves):
```gdscript
{"key": "diu001", "q": "Classificação dos diuréticos e um fármaco de cada classe?", "type": "schema",
	"schema": {"t": "Diuréticos", "c": [
		{"t": ["De ansa", "Diuréticos de ansa"], "c": [{"t": "Furosemida"}]},
		{"t": ["Tiazídicos", "Tiazidas"], "c": [{"t": "Hidroclorotiazida"}]}]}}
```
- At least two nodes; keep it to about 15 nodes and 3 levels. The student writes the root too, so `q` names it.
- Siblings may be written in any order; each node is checked against its alternatives.

### Parameters (`"params"`)

A list, for example `"params": ["gap", "strict"]`. Each one only works with some types; a parameter on a type it doesn't affect aborts the import.

| Param | Types | What it does | Use it when |
|---|---|---|---|
| `"strict"` | all | Case-sensitive: "mEq" ≠ "meq", "Co" ≠ "CO". On Choice: every option must be marked true (V) or false (F) instead of picked | The case changes meaning: units (mEq, mOsm, mmHg, mL), chemical symbols and formulas (Na+, Ca2+, HCO3-, PaCO2, CO vs Co), gene/protein names. On Choice: a set of statements to judge |
| `"order"` | open | The answer items must be written in their order, one per line | Sequences: steps, pathways, layers from inside out, phases |
| `"gap"` | open | Fill-in-the-blanks: `q` is a sentence with one `{_}` per blank, answer item *i* fills blank *i* | Formulas, laws, definitions and sentences whose wording is the cue |
| `"gap"` | table | The student builds the whole table from scratch, headings included | Small tables (up to about 4×4) whose headings are also to be learned |
| `"shuffle"` | match, table | Match: column A is shuffled too. Table: rows (or columns) are shuffled | The authored order means nothing (or would give the answer away). Leave it off when the order is itself content |
| `"multichoice"` | choice | Several options may be picked even with only one right answer | "Which of these" questions where the number of right answers shouldn't be given away |

**Strict details.** Without Strict, answers are compared ignoring case, so case variants need no alternatives. **With Strict, every acceptable case form must be an alternative** ("mL", "ml"), because anything else is wrong. Strict applies to the whole question, so use it only when the case really matters for the answer; never for plain words. A Strict Choice must contain both true and false statements, each clearly true or false according to the slides (a false one is a slide statement with two of its terms swapped or a value changed, never an ambiguous claim).

**Gap on Open.** The sentence in `q` holds a `{_}` per blank, and `a` has exactly one item per blank, in order:
```gdscript
{"key": "hem010", "q": "Na hemodinâmica, fluxo sanguíneo = {_} / {_}", "params": ["gap"],
	"a": [["Diferença de pressão", "ΔP", "Gradiente de pressão"], ["Resistência", "R"]]}
```
- 1-3 blanks, each on a word that carries the fact (never an article or a filler word). The rest of the sentence must give the context (rule 1) and stay answerable alone (rule 2).
- The sentence is not an answer, so the answer rules don't apply to it (a `:` or `=` is fine there), but they apply to every blank's alternatives.
- Not with Choice, and only one blank sentence per question.
- A gap sentence that asks for the same fact as an Open question is a duplicate. Use Gap instead of Open when the frame is the natural cue (a formula, a law, a definition with a key term), not in addition to it.

### Types and the other rules
- **Lists (rule 9).** The "full list" question may take the shape of its content: a sequence → Open with `order`; a paired list → Match; a list compared on attributes → Table; a nested list → Schema. Details of single items still get their own Open questions, as children of it.
- **Exercises inside slides (rule 6).** A multiple-choice exercise may become a Choice question with its own options, but only if every wrong option is clearly wrong and the question passes rule 2. Otherwise do as before: check that the correct statement is covered.
- **Duplicates.** A Match, Table or Schema asks for the structure (which goes with which, the whole grid, the whole tree), which is its own fact. It doesn't replace the Open questions on single facts inside it, and they don't make it a duplicate. Two structured questions over the same set are duplicates.

## Levels (which test a question shows up on)

`level` says on which test a question appears: **1 = test 1, 2 = test 2, 4 = exam**. There is no 3 and no other value. It exists so I can study only what a given test will ask. It has nothing to do with `experience_level`, which is my own progress; never write or mention that field.

Only my prompt decides how levels are set:
1. **I say nothing about levels** → every new question is level 1. Write no `level` fields.
2. **A fixed level** ("tudo nível 2", "all exam") → override `get_base_level()` to return it. No per-question fields.
3. **Inferred from existing questions** → read the `level` column of the export. For each section, find existing questions with the same lecture-topic tag (then the same area/teacher tags). If they all share one level, use it. If a new question is another angle on an existing question's fact, use that question's level. No match, or mixed levels → level 1, and list it in the reply.
4. **Inferred from the schedule** → match each lecture/topic to the schedule. The level is the **earliest** test that lists it (test 1 → 1, test 2 → 2, exam → 4). Topic not listed, or schedule not attached → level 1, and list it in the reply.
5. If I ask for both 3 and 4, the schedule decides and existing questions fill in the topics it doesn't list. Report disagreements.

In modes 3 and 4 write `"level"` on **every section** (even 1) so the decision is visible, and on a single question only when it differs from its section.

How levels meet the other rules:
- **Parents never have a higher level than their child.** A child waits for its parents, so a level-1 question with a level-4 parent would be stuck behind exam material while I study for test 1. When the best prerequisite has a higher level, don't link it (a lower or equal level parent is fine, even from another lecture) and list the pair in the reply. This also applies to re-parent entries and to children re-parented after a delete. The importer warns about it.
- **Duplicates keep their level.** A fact already in the app at another level is still skipped, not rewritten. List it in the reply ("fact X is in test 2 slides but exists as id 40 at level 1").
- **Changing the level of existing questions** is an edit entry `{"id": 63, "level": 2}`, allowed only when I ask for it (for example "muda o nível das perguntas existentes"). It falls under the edit switch. If I didn't ask, never write it. List the ids whose level looks wrong instead.

## Existing questions: the three switches

Editing, deleting and re-parenting all change what I already have, so each is **off by default**:
- Write edit entries **only if my prompt mentions editing**, and then override `allows_edit()` to return `true`.
- Write delete entries **only if my prompt mentions deleting**, and then override `allows_delete()` to return `true`.
- Write re-parent entries **only if my prompt mentions parents or re-parenting**, and then override `allows_edit()` to return `true` (the importer has no separate flag: a parent-only entry is an edit entry). This switch never lets you touch `q`, `a` or `tags`.
- If I mention none, never write an entry with an `id`. If you notice a problem in an existing question, just list its id in your reply. For re-parenting, the reply still lists suggestions (see "Re-parenting existing questions").

## Parenting

Parents gatekeep. A question only appears once its parents are learned, so:
- Give a question a parent when knowing the parent helps directly with answering it, or when the parent is knowledge you'd normally learn first. Examples are the general concept before the specific detail, the list before its items' details, and the term before its consequences.
- **Reuse existing questions**, from the export or from earlier sections, as parents whenever they really are prerequisites (the same concept learned in another lecture).
- **Chain, don't pile up.** If A → B → C → D, then D lists only C as parent. A and B are already required through C, so listing them too adds nothing. Give a question a second parent only when it needs a different prerequisite that is **not** already reached through its first parent (for example a question that combines two unrelated facts).
- **Don't be strict about it.** Parenting is about helping me learn in a sensible order, not about building one perfect tree. When two facts are unrelated factoids, either can be the parent of the other, or both can be siblings under the same parent. If neither really helps the other, give neither a parent. Don't give a question a parent just to give it one, and don't agonise over which direction is "correct" when both orders work.
- A parent is a *scheduling* link, never a *context* link. Even with a parent, the child must pass rule 2 (isolated) on its own.

## Editing existing questions (only when I ask)

By default you **never** change anything already in the app. Only when my prompt explicitly asks for it (for example "reescreve estas perguntas", "corrige as perguntas que dependem de outras") you may also write **edit entries**. Without that request, if you notice a problem in an existing question, just mention its id in your reply.

- The file must override `allows_edit()` to return `true`. Without it the importer aborts on any edit entry.
- An edit entry has the existing question's **int `id`** from the export, plus only the fields that change:
  ```gdscript
  func allows_edit() -> bool:
  	return true
  ```
  ```gdscript
  {"id": 63, "q": "New question text?"},
  {"id": 150, "q": "New text?", "a": [["Answer", "Alternative"]], "p": [149], "tags": ["circulacao", "dr fausto"]}
  ```
  - `q`: replaces the question text. `a`: replaces **all** answer items (same shape as for new questions). `p` and `tags`: replace the whole list, so repeat the ones to keep. `level`: replaces the level (1, 2 or 4), only when I asked for level changes.
  - `type`, `params`, `wrong`, `pairs`, `table`, `schema`: same shapes as for new questions, only when I asked to change a question's type or parameters (for example "transforma em match", "adiciona escolha a estas", "põe strict nas de unidades"). `type` and `params` replace the whole set, so repeat the ones to keep (the export's last column shows the current ones). Adding a type needs its data in the same entry (`wrong` for choice, `pairs` for match...). Example: `{"id": 88, "type": ["open", "choice"], "wrong": [["Potássio", "K+"]]}`.
  - Fields you don't write stay untouched. An edit entry with none of `q`, `a`, `p`, `tags`, `level`, `type`, `params`, `wrong`, `pairs`, `table` or `schema` is an error, and so is editing the same id twice.
  - Edit entries and new entries can be in the same file. A new question may use an edit entry's `key` as a String parent if that entry has a `key`.
  - Edit only what I asked for. Keep the meaning of the question and its answer, unless I say otherwise. When a rewrite needs the answer changed too, include `a`.
  - An edit-only file may use empty tags (`"tags": []`) for its sections.
- In the reply, list the ids you edited and what changed in one phrase each.

## Deleting existing questions (only when I ask)

Use it for duplicates and for questions I tell you to remove. The file must override `allows_delete()` to return `true`. A delete entry is `{"id": 3012, "delete": true}` and carries no other field.
- **Delete the newer id, keep the older.** Older ids are more likely to be mine, and I learn mine better. Never delete an id up to about 600 unless I name it.
- Judge duplicates by reading question and answer, not by shared words. Reverse pairs (term ⇄ definition, synonym ⇄ synonym) are different retrievals and are kept. Two questions about the same list with different details are kept.
- **A deleted question that is a parent of others must not leave them dangling.** In the same file, add an edit entry `{"id": <child>, "p": [...]}` for every child, changing only `p`. The new parent is the kept duplicate when there is one, otherwise the closest question that makes sense, otherwise a more distant ancestor (the deleted question's own parent). Keep the child's other parents and never create a cycle. The importer aborts if any surviving question still points at a deleted id, if a deleted id is also edited, or if a new parent is deleted.
- Edits run first, then deletes. The reply lists the deleted ids with the id kept for each, and the re-parented children.

## Re-parenting existing questions (only when I ask)

Use it when the new slides teach something that questions already in the app should be built on. Example: the app already has "Que músculo forma a parede da bexiga?" from the renal lecture, and today's slides cover muscle types (liso, esquelético, cardíaco). The general muscle-type questions should come first, so the bladder-muscle question gets one of them as a parent. This only changes *when* an existing question appears. Its text, answer and tags stay exactly as they are.

- The file must override `allows_edit()` to return `true`.
- A re-parent entry has **only** `id` and `p`: `{"id": 412, "p": [97, "mus003"]}`. Never add `q`, `a` or `tags` to it. If I also asked for content edits, those are separate entries under the edit rules.
- `p` replaces the whole list. Start from the question's current parents (the `parents` column of the export), keep every one that is still a real prerequisite, and add the new one. Drop an old parent only when it is now redundant (the new parent already descends from it, so the chain rule applies) or clearly no longer a prerequisite.
- The new parent can be an int id from the export or a String key of a new question in this file. A String parent must be defined **earlier** in the file than the entry, so place the entry after that new question, in the same section or in a final section with `"tags": []`.
- Only re-parent when the new question is a real prerequisite: the general concept before the specific application, the term before its consequences, the list before its items' details. Be selective, and don't chain everything to everything.
- Search the whole export, not only the questions of this subject area: the question that should come later may belong to a lecture imported long ago. You may add parents to my own questions (ids up to about 600), but never remove one of their parents unless it is redundant by the chain rule.
- **No cycles.** The new parent must not be the question itself or one of its descendants. Walk up the parents column from the new parent to check; the importer does not catch this.
- In the reply, list each re-parented id with its old and new parents in one phrase, for example "412: 98 → 98, mus003".
- **If I did not ask for re-parenting**, write no entries, but add to the reply a short list of suggestions: the existing id, and the new question (key and wording) you would make its parent. I can then ask for them next time.

## Before you answer, check

- [ ] Every statement on every slide maps to at least one question, or to an existing one (do a pass slide by slide).
- [ ] Every image was looked at, not skipped because it was an image. Standalone text in images became questions, and every skipped or partly used image is listed in the reply.
- [ ] Nothing already in the export or the file is duplicated.
- [ ] Reverse questions exist only where they're a different retrieval, and giveaway pairs are parent→child.
- [ ] No main answer starts with an article or contains "da", "(", ")", ":" or a final ".". Also no redundant lowercase article or clitic inside ("durante a deglutição", "Contrai-os"), apart from the preposition "a".
- [ ] No "normal value" answer gives a single number when it is a range, and no alternative contradicts the main answer.
- [ ] The question's category word matches the answer (órgãos vs estágios).
- [ ] Ions, elements and gases have their chemical symbols as alternatives.
- [ ] No new question asks for the same fact as one of mine (ids up to ~600), judged by reading.
- [ ] No answer has a space between a number and an abbreviated unit ("5m", not "5 m"). Full-word units keep it ("5 metros") and also have the abbreviated alternatives ("5m").
- [ ] No alternative contains a redundant article ("durante a gravidez" is not an alternative of "durante gravidez").
- [ ] Parallel facts in one answer are separate answer items.
- [ ] The audit script from "Care for every single question" ran over every question and alternative and is clean.
- [ ] Every String parent is defined earlier in the file, and every int parent exists in the export.
- [ ] Every question names its context.
- [ ] **Every question makes sense on its own**: no "este/isso/esses/nestes", no "outro/outras/também" that point at the parent, no missing subject. Read each question as if it were the only one on screen.
- [ ] Edit entries exist only if I asked for edits, and then `allows_edit()` returns `true` and every `id` is in the export.
- [ ] Delete entries exist only if I asked for deleting, then `allows_delete()` returns `true`, the newer id is the one deleted, and every child of a deleted question has a parent-only edit entry.
- [ ] No question lists a parent that it already reaches through another of its parents (A → B → C → D: D lists only C).
- [ ] Re-parent entries exist only if I asked for them, then `allows_edit()` returns `true`, each entry has only `id` and `p`, the old parents still needed are kept, a String parent is defined above the entry, and no cycle is created. If I didn't ask, the reply lists suggestions instead.
- [ ] The Step 0 summary was sent and answered YES, or my prompt explicitly said to skip confirmation.
- [ ] Levels follow my prompt: level 1 with no `level` fields if I said nothing, only 1, 2 or 4 anywhere, `get_base_level()` overridden only for a fixed level, and a `"level"` on every section in the inferred modes.
- [ ] No question has a parent with a higher level than its own (new questions, re-parent entries and re-parented children of deleted questions included).
- [ ] Level-only edit entries exist only if I asked to change levels, and then `allows_edit()` returns `true`.
- [ ] Open is the large majority; every other type is used only where the content has that shape, and none if I said "open only".
- [ ] Choice: wrong options are real same-category items from the slides or the export, clearly wrong, and every option alternative is a correct display form. Strict Choice mixes true and false statements.
- [ ] Strict is set only where case changes meaning, and then every accepted case form is an alternative.
- [ ] Gap Open: one `{_}` per answer item, in order, 1-3 blanks on content words, and the sentence names its context.
- [ ] Table: same number of cells in every row, open cells are `["one text"]` with a single obvious spelling, headings given (unless `gap`).
- [ ] Match has 2+ short pairs with distinct B sides; Schema has 2+ nodes and `q` names its root; Ordered is used only for real sequences.
- [ ] Every param fits its type, no Label questions, and every field name is one the importer knows.
- [ ] Keys are unique within the file, and the file parses as GDScript.

Then send the `.gd` file. In the reply, give one short paragraph with:
- the number of new questions per lecture, and how many of each type other than Open (with their params)
- slide images that would make good Label questions (slide number and what to label), since I make those in the app
- which lectures were mostly already covered
- the existing ids you used as parents
- any contradictions between slides
- what you skipped and why, including every skipped or partly used image (slide number, what it showed, why)
- if I asked for edits: the ids edited
- if I asked for deletes: the ids deleted with the id kept for each, and the children re-parented
- if I asked for re-parenting: the ids re-parented with old → new parents; otherwise, suggested re-parenting (existing id and the new question that should precede it)
- levels: how they were decided per lecture, topics that fell back to level 1, facts skipped because they already exist at another level, parents left out because their level was higher, and (if I asked for level changes) the ids releveled

The importer validates on run. Structural errors (unknown parent, duplicate key) abort the import, and style problems are printed as warnings. If it reports anything, fix the file.
