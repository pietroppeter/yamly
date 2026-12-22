# Decisions

Why yammy is the way it is, one short entry each, newest last. An entry is *proposed* until Pietro
accepts it; a change of mind is a new entry that says which one it replaces. Add an entry in the
pull request that makes the change. Entries 1 to 8 were accepted on 2026-12-22.

### 1. The name is yammy · accepted (2026-12-21)
yamly becomes yammy: package, modules (`yammy`, `yammy/parse`, `yammy/dump`) and repository.
*Why:* issue #1, *yaml without hell* deserves its own name; not yet on Nimble, so nobody installs it by name.

### 2. A dialect, not all of YAML · accepted (2026-12-21)
The dialect of [DIALECT.md](DIALECT.md), typed by your Nim type. Anchors, aliases, tags, directives,
complex keys, multiple documents and tabs are errors; booleans are only `true` and `false`.
*Why:* that is the part people write by hand, without the YAML-from-hell surprises; NimYAML covers the rest.

### 3. Duplicate keys are always an error · accepted (2026-12-21)
Also keys in different styles that set the same field, and table keys equal once parsed (`1`, `01`).
*Why:* "last wins" hides mistakes; YAML itself says keys are unique.

### 4. Unknown keys: skipped, or an error with `strict = true` · accepted (2026-12-21)
Lenient by default, as jsony; strict mode suggests the closest field. Per call, not per type.
*Why:* shared files (front matter) carry keys other tools read; your own config wants typos caught.

### 5. Errors are data · accepted (2026-12-21)
`YamlIssue` (`msg`, 1-based `line` and `column` at the token, `offset`, `path`, `snippet`), carried by
`YamlError` and returned by `validate` and the `err` overloads, which never raise. Text form:
`line 7, column 15, at cakes[0].slices: Invalid integer: otto`, then the line and a caret.
*Why:* editors, web pages and Nimony need fields, not a message to parse.

### 6. No front matter is not an error · accepted (2026-12-21)
Front matter is a first line `---` up to the next `---` or `...`, parsed in place (positions are the
file's). Without it, `splitFrontMatter` gives the default value and the whole file as body.
A comment on a `---` line does not count (`--- # about`, Pietro, 2026-12-22).
*Why:* plain Markdown files need no special case; `splitFrontMatter` tells you if it was there.

### 7. Nimony from the same code · accepted (2026-12-21)
One compatibility module (`yammy/nimony.nim`) under `when defined(nimony)`; Nim-only features gated;
`tests/tboth.nim` on a pinned Nimony in CI.
*Why:* small enough for one codebase; what is missing belongs in Nimony itself, not in a fork.

### 8. Docs are nimib pages built by CI · accepted (2026-12-22)
`docs/*.nim` in candy style, built into `docs/_site/` and deployed to GitHub Pages from master; no
committed HTML; the API page from `nim jsondoc`; docs dependencies pinned in `docs/deps.sh`.
*Why:* examples that run can't go stale (tabelline's setup, smaller).

### 9. Several documents, with their own calls · accepted (2026-12-22)
`fromYamlDocs` and `yamlDocs` read a stream of documents separated by `---`, each into the same
type (an object variant for different kinds); empty documents are skipped. `fromYaml` still refuses
a second document, pointing to `fromYamlDocs`. Replaces the "multiple documents" part of 2.
*Why:* streams (Kubernetes-style manifests, logs) are common; a stray `---` in a single-document file
is still caught.

### 10. Everything on Nimony too · accepted (2026-12-22)
Every type and hook works on Nimony, from the same code; only `OrderedSet` stays Nim-only (not in
Nimony's std yet). Untyped values are `JsonNode` on Nim and Nimony's `JsonTree` there. Object
variants use no macro on Nimony: it lets you assign the discriminator. Extends 7.
*Why:* Pietro asked for "full featured Nimony"; gating features made two libraries to explain.

### 11. The YAML test suite and real files guard the dialect · accepted (2026-12-22)
CI runs the official YAML test suite and ~490 real files (GitHub workflows, Kubernetes,
docker-compose, linguist's `languages.yml`), pinned. yammy may refuse valid YAML, but only for
a rule of the dialect; it may never give a value other than the suite's JSON (or NimYAML's, for
the real files), accept invalid YAML, or crash.
*Why:* a subset is only safe if what it reads, it reads right; the suite found 7 wrong values
and 23 kinds of invalid YAML yammy used to accept.

### 12. What yammy can't keep is an error · proposed (2026-12-22)
A field of an object variant before its discriminator, control characters, invalid UTF-8, merge keys
in any form, `_` outside digits and numbers too big for a float are errors, in lenient mode too. The
depth limit is 200. CI adds random documents compared with npm's `yaml`, and a check for anything
slower than linear.
*Why:* an adversarial review found values lost without a word, and a crash on Nimony from a field
before its discriminator.
