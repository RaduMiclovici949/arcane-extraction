# Local Studio previews

Open any generated `.rbxlx` with **File > Open from File**. Explore geometry in Edit mode. Press **Play** for the Main menu, inventory interactions, map selection, tracked objective, HUD, settings and Developer tabs. Choose **Explore the preview** to walk. Choose **Open preview menu** to return. Try **Settings > Simulate narrow layout** to check touch layout without changing devices. All values and local actions are synthetic.

From the 0.4 worktree in this setup:

```powershell
$toolchain = (Resolve-Path '../../shared-toolchain').Path
$output = Join-Path $env:TEMP 'Arcane-Extraction-04-Studio'
python -B -X utf8 content/0.4.2/studio_preview/build.py $output --lune (Join-Path $toolchain 'lune.exe') --rojo "$env:USERPROFILE\.rojoinojo.exe"
& (Join-Path $toolchain 'lune.exe') run content/0.4.2/studio_preview/verify.luau $output
```

Eight place files materialize the district grids and hub facilities as fixed geometry. Roads, placeholder rooms, markers and local steps are editable in Studio. Coordinates are preview coordinates derived from grid plans. Authored district IDs, socket IDs, actor IDs, anchor IDs and gates are recorded on instances. Outstanding legacy mappings and final collision, route and accessibility proof remain separate. The 13 Tavern NPCs are outside these eight places.

## Developer panel and asset replacement

Developer is a Studio-only interface. Each category lists the missing authorized runtime adapter. The places contain no gameplay server, remotes, profile loading, mutable grants, or production persistence. Integrate each action through its runtime owner and an isolated test profile before enabling it.

The visual registry declares stable component IDs, expected classes and spell attachment names. Keep district and gameplay ownership anchors separate from visuals. Register an approved replacement under the same visual key, validate class and allowed descendants, attach through the content owner's presentation path, and compare anchor transforms and gameplay collision before enabling. The clone helper strips collision, touch and query from presentation parts and rejects unsupported descendants. Keep the old visual available for rollback. The fixture includes NPC/equipment references and spell origin/impact examples. Final asset IDs and art are unassigned.

## 0.4.5 stabilization

Run `python -B content/0.4.2/studio_preview/stabilization.py` for three descriptive profiles, local interaction scripts and the existing authored acceptance cases. Fixture levels and ranks are intended inputs for an authorized initializer. The preview cannot set a real profile. Multiplayer scenarios are retained as not run and deferred to 0.6. Existing acceptance requirements still apply.

For each run record the build SHA, place, fixture, input device, setup, steps, expected/observed result and first failing evidence. For regressions include the last known passing SHA, one minimal reproduction, affected authored IDs, and before/after result on the correction SHA. Record local preview passes separately from accepted runtime tests.
