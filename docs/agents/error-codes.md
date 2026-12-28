# Error and warning codes

Every problem `validate_spec` (or `autolispc validate`) reports carries one of
these codes. Match on the code and the `path`; the `message` and `hint` may be
reworded between releases, the codes may not. Within one `specVersion` a code
is never renamed or removed and its meaning never narrows; new codes may be
added (`docs/design/0006-compatibility.md`).

Warnings do not block the build; errors do.

| Code | Kind | Meaning |
| --- | --- | --- |
| `json.syntax` | error | The file is not valid JSON |
| `schema.type` | error | A value has the wrong JSON type |
| `schema.required` | error | A required field is missing |
| `schema.enum` | error | A value is not one of the allowed words |
| `schema.unknown_field` | error | A field the schema does not define |
| `spec.version` | error | This tool does not read that specVersion |
| `angle.unit` | error | An angle without {"deg": ...} or {"rad": ...} |
| `name.invalid` | error | A command, layer or block name AutoCAD rejects |
| `tolerance.form` | error | A dimension tolerance mixing its kinds |
| `value.not_finite` | error | NaN or infinity |
| `value.not_positive` | error | Must be greater than 0 |
| `value.negative` | error | Must be 0 or more |
| `value.out_of_range` | error | Outside the allowed range |
| `value.empty` | error | An empty string where text is needed |
| `value.scale` | error | Not a scale like "1:2" |
| `value.fit` | error | Not a fit class like "h7" |
| `geom.degenerate` | error | Coinciding points, zero length |
| `geom.too_few_vertices` | error | Too few points for the entity |
| `geom.out_of_range` | error | Sizes that cannot fit together |
| `ref.unknown_layer` | error | A layer used but not declared |
| `ref.unknown_block` | error | An insert of an undefined block |
| `ref.duplicate_layer` | error | A layer declared twice |
| `ref.duplicate_block` | error | A block defined twice |
| `ref.unknown_view` | error | A view named (`projectedFrom`, `detail.of`) but not defined |
| `ref.duplicate_view` | error | A view name used twice |
| `block.unsupported_entity` | error | An entity a block cannot hold |
| `part.invalid` | error | A combination a part does not have |
| `part.size` | error | A part's size is missing or given twice |
| `part.out_of_range` | error | A size outside the part's JIS table |
| `part.needs_sheet` | error | A part used without a sheet |
| `jis.text_height` | warning | Text height off the JIS series |
| `jis.scale_not_recommended` | warning | Not a recommended scale |
| `jis.outside_frame` | warning | The drawing leaves the border |
| `jis.no_layer` | warning | An entity with no layer |
| `jis.layer_use` | warning | An entity on the wrong standard layer |
| `jis.gtol_datum` | warning | A datum where the tolerance takes none, or none where it needs one |
| `jis.overlaps_title` | warning | The drawing runs into the title block, or the notes and revision table the sheet writes |
| `jis.view_projection` | warning | A view is not placed, or not lined up, as the sheet's projection method puts it |
| `jis.view_section` | warning | A section view with hidden lines or no hatching, or a partial section with no break line |
| `dim.unattached` | warning | A dimension not tied to drawn geometry |
