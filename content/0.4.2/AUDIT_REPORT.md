# Arcane Extraction 0.4.1 corrective audit

**Verdict. Design-level validation passed. Accepted 0.3 implementation verification and gameplay edits remain blocked at G0.**

## Preservation and package integrity

- The original 0.4 ZIP and its embedded 0.3 ZIP were read directly. Their manifests and ZIP CRCs were verified. The revised ZIP was then independently extracted and checked.
- All 67 founder decisions and the embedded 0.3 ZIP are byte-identical to the original 0.4 delivery. Original 0.4 SHA-256 `e22488bd71d19b6c68ad8eea0847f8385ee9da58636df9418a437a11132d6919`. Embedded 0.3 SHA-256 `edc97d93343239dedc6bc95442b68251ff204a80fb255131b3cfd7dfe44a6b1d`.
- Original primary IDs and identifying labels were preserved across all nine original catalogs. The archive retains four regions and four neighborhoods, 40 districts, 630 containers (135 / 150 / 165 / 180), 28 gates, 16 local pools and items, 32 enemies, eight permanent bosses, 14 events and 28 variants, and 20 secrets. The additions describe original quest, event and service behavior.
- The 0.5 art boundary and the ten staged work packages remain in force. The expanded validator and package docs are design deliverables. The repository was not modified.

## Quest and progression checks

- 220 IDs and titles preserved. Counts are 80 side, 40 main, 30 contracts, 20 merchant, 15 Watch, 15 Hollow Hand, 12 hidden and eight tutorial. Checked 259 receipt predicates, including named distinct and ordered targets. The prerequisite graph is acyclic. Givers, dialogues, design anchors, declared encounters, five authorized branch pairs, hidden reveal conditions, offer scopes and reward claim references pass.
- MAIN.038's predicate uses any of four eligible regions and first post-Ascension success. MAIN.039 explicitly requires MAIN.036 and MAIN.038 plus rank X. The free kit precedes the first tutorial expedition. Dummy proof pays through a single onboarding completion claim.
- Quest-only encounter bindings extend the existing enemy archetypes to five already-authored quest targets. Six previously unbound defeat objectives now have encounter IDs, including the existing Horizon Sentinel reference.
- Twenty character-scoped secret claim groups pass. A quest and associated secret that award the same item share one item claim while retaining separate completion and progression. Distinct associated rewards remain in scope.

## NPC, map, encounter and migration checks

- 101 typed schedules across nine profession profiles, with named residents and service roles, ordered phases, registered route ends, district connectivity, shelter routes and public/restricted intake providers. All 1,241 anchor records are logical IDs pending Studio and runtime bindings.
- Four event encounter specifications cover both variations of EV11 and EV14. Phase chain, control count, terminal receipt, participation, unique settlement scope, failed attempt handling and permanent recovery gates pass. Moonspire's Hollow King echo remains provisional.
- All eight temporary gates have unique signals linked to their named variant and a permanent fallback. Standing eligibility, lane clearance and the active server instance are explicit. The original Old Oak Shrine cadence is an unresolved baseline reconciliation.
- Twelve historical quest entries, 58 reserved target slots and five historical gates pass coverage checks. The fishing alias is present. Accepted source identities for the reserved containers, Harbor Boat and Sewer Outfall remain pending. Pending entries do not activate migration.

## Tests run and evidence limits

- `python -B -X utf8 validate.py --self-test` returned exit code 0 on the revised archive's clean extraction. The base and revision checks passed. All 17 deliberately defective fixtures were rejected. See `VALIDATION_REPORT.txt` for exact output.
- Independent ZIP CRC, manifest coverage and digest checks, original/revision catalog identity checks, and byte comparison of the founder decision file and embedded 0.3 succeeded.
- Studio, Luau registry compilation, production save migrations, service/provider implementation, two-client testing, device and performance runs, and closed playtests were outside this static audit and remain pending. Compatibility with the accepted 0.3 implementation is unverified. See the [unresolved dependency register](UNRESOLVED_DEPENDENCIES.md) for blocking evidence, newly surfaced contradictions and accountable work packages.
