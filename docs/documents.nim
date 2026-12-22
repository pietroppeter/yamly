## Several documents: a YAML stream, read one document at a time.
import nimib
import yammy
import site, blocks, toc

initPage("documents", "Several documents")

nbText: """
# Several <em>documents</em>
"""

nbLede: """
One YAML file can hold a *stream* of documents, separated by `---` lines: Kubernetes manifests,
logs, a menu of desserts. `fromYamlDocs` reads them all, the iterator `yamlDocs` one at a time.
"""

nbTocHere

nbText: """
## A stream

`---` starts a document (the first one can leave it out) and `...` can end one. Each document is
read into the same type:
"""

nbCode:
  import yammy, std/strutils

  type
    Course = enum dessert, gelato
    Dish = object
      name: string
      course: Course
      price: float

  let menu = """
  # the menu of the day
  name: Tiramisù
  course: dessert
  price: 6.5
  ---
  name: Pistachio
  course: gelato
  price: 3
  ---
  ---                 # an empty document: skipped
  name: Panna cotta
  course: dessert
  price: 7
  ...
  """.dedent

  for dish in yamlDocs(menu, Dish):
    echo dish.name, ": ", dish.price

  echo fromYamlDocs(menu, Dish).len

nbText: """
## Different kinds in one stream

When the documents are of different kinds, as in a Kubernetes manifest, an object variant
reads each into its own shape. Its discriminator (`kind` here) must come first in each document:
"""

nbCode:
  type
    ItemKind = enum cake, cone
    Item = object
      name: string
      case kind: ItemKind
      of cake: slices: int
      of cone: scoops: int

  let order = """
  kind: cake
  name: Panettone
  slices: 8
  ---
  kind: cone
  name: Hazelnut
  scoops: 2
  """.dedent

  for item in yamlDocs(order, Item):
    echo item

nbText: """
## Errors

Lines and columns are those of the whole stream, and the never-raising overload works as for one
document:
"""

nbCode:
  var issue = YamlIssue()
  discard fromYamlDocs("name: Biscotti\ncourse: dessert\n---\nname: Cannoli\ncourse: pizza\n", Dish, issue)
  echo issue

nbText: """
`fromYaml`, which reads one document, still refuses a second one, so a stray `---` in a config file
is caught:
"""

nbCode:
  try:
    discard "name: Biscotti\n---\nname: Cannoli".fromYaml(Dish)
  except YamlError as e:
    echo e.msg

nbText: """
## The rules

- `---` at the start of a line starts a document; the first document can leave it out.
- `...` at the start of a line ends a document; after it, the next document may start without `---`.
- Documents with nothing in them are skipped.
- Each document is read on its own: a key may appear once per document, not once per stream.
- `fromYamlDocs(s, T, err)` never raises: on error the result is empty and `err` has the issue.
"""

finishPage
