## Structured problems with a drawing spec. A validator collects every
## `Diagnostic` it finds instead of stopping at the first, so an agent can fix
## them all in one pass. `path` is a JSON path like `entities[3].radius`
## (empty for the document root); `code` is a stable dotted identifier an
## agent or a test can match on; `hint` says how to fix it.

import std/json

type
  DiagCode* = enum
    ## Every code a spec problem can carry. An agent matches on these, so
    ## within one `specVersion` a code is never renamed or removed, and its
    ## meaning never narrows (docs/design/0006-compatibility.md). Add new
    ## codes at the end of their group; `tests/tcodes.nim` pins the list.
    jsonSyntax = "json.syntax"                 ## the file is not valid JSON
    schemaType = "schema.type"                 ## a value has the wrong JSON type
    schemaRequired = "schema.required"         ## a required field is missing
    schemaEnum = "schema.enum"                 ## a value is not one of the allowed words
    schemaUnknownField = "schema.unknown_field" ## a field the schema does not define
    specUnsupported = "spec.version"             ## this tool does not read that specVersion
    angleUnit = "angle.unit"                   ## an angle without {"deg": ...} or {"rad": ...}
    nameInvalid = "name.invalid"               ## a command, layer or block name AutoCAD rejects
    toleranceForm = "tolerance.form"           ## a dimension tolerance mixing its kinds
    valueNotFinite = "value.not_finite"        ## NaN or infinity
    valueNotPositive = "value.not_positive"    ## must be greater than 0
    valueNegative = "value.negative"           ## must be 0 or more
    valueOutOfRange = "value.out_of_range"     ## outside the allowed range
    valueEmpty = "value.empty"                 ## an empty string where text is needed
    valueScale = "value.scale"                 ## not a scale like "1:2"
    valueFit = "value.fit"                     ## not a fit class like "h7"
    geomDegenerate = "geom.degenerate"         ## coinciding points, zero length
    geomTooFewVertices = "geom.too_few_vertices" ## too few points for the entity
    geomOutOfRange = "geom.out_of_range"       ## sizes that cannot fit together
    refUnknownLayer = "ref.unknown_layer"      ## a layer used but not declared
    refUnknownBlock = "ref.unknown_block"      ## an insert of an undefined block
    refDuplicateLayer = "ref.duplicate_layer"  ## a layer declared twice
    refDuplicateBlock = "ref.duplicate_block"  ## a block defined twice
    refUnknownView = "ref.unknown_view"        ## a view named but not defined
    refDuplicateView = "ref.duplicate_view"    ## a view name used twice
    blockUnsupportedEntity = "block.unsupported_entity" ## an entity a block cannot hold
    partInvalid = "part.invalid"               ## a combination a part does not have
    partSize = "part.size"                     ## a part's size is missing or given twice
    partOutOfRange = "part.out_of_range"       ## a size outside the part's JIS table
    partNeedsSheet = "part.needs_sheet"        ## a part used without a sheet
    jisTextHeight = "jis.text_height"          ## warning: text height off the JIS series
    jisScaleNotRecommended = "jis.scale_not_recommended" ## warning: not a recommended scale
    jisOutsideFrame = "jis.outside_frame"      ## warning: the drawing leaves the border
    jisNoLayer = "jis.no_layer"                ## warning: an entity with no layer
    jisLayerUse = "jis.layer_use"              ## warning: an entity on the wrong standard layer
    jisGtolDatum = "jis.gtol_datum"            ## warning: a datum where the tolerance takes none, or none where it needs one
    jisOverlapsTitle = "jis.overlaps_title"    ## warning: the drawing runs into the title block or the notes above it
    jisViewProjection = "jis.view_projection"  ## warning: a view not placed or lined up as the projection method puts it
    jisViewSection = "jis.view_section"        ## warning: a section view with hidden lines, no hatching or no break line
    dimUnattached = "dim.unattached"           ## warning: a dimension not tied to drawn geometry

type
  Severity* = enum sevError = "error", sevWarning = "warning"
  Diagnostic* = object
    severity*: Severity
    path*: string
    code*: DiagCode
    message*: string
    hint*: string

proc hasErrors*(ds: openArray[Diagnostic]): bool =
  for d in ds:
    if d.severity == sevError: return true
  false

proc `%`*(d: Diagnostic): JsonNode =
  result = %*{"severity": $d.severity, "path": d.path, "code": $d.code,
              "message": d.message}
  if d.hint.len > 0: result["hint"] = %d.hint

proc report*(ds: openArray[Diagnostic]): JsonNode =
  ## `{"ok": bool, "errors": [...], "warnings": [...]}`, the shape the CLI prints.
  var errors = newJArray()
  var warnings = newJArray()
  for d in ds:
    if d.severity == sevError: errors.add %d else: warnings.add %d
  %*{"ok": not hasErrors(ds), "errors": errors, "warnings": warnings}
