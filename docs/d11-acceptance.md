# D11 acceptance evidence

Tracking issue: #20. This preparation does not complete D11.

Record the exact commit, CI run URL, Godot version, OS, CPU/GPU, driver,
renderer, resolution and browser version for each measured run. A skipped,
cancelled or superseded run is not acceptance evidence.

| Scenario | Existing evidence source | Final status |
|---|---|---|
| VT-02 five views and selector | run_all.gd, browser smoke | Pending latest-head run |
| VT-12 near-wall first person | d05_first_person_suite.gd, native captures | Pending visual review |
| VT-15 full demo | d09_reference_suite.gd, native/Web smoke | Pending integrated playthrough |
| VT-17 fixed combat ticks at 30/60/120 FPS | d05_suite.gd; explicit cross-rate comparison required | Pending |
| VT-18 clean import | make check, make blank-addon | Pending latest-head run |
| VT-23 attack/reload view switching | d06_movement_view_suite.gd, d06_gun_suite.gd | Pending latest-head run |
| Adversarial step physics and held-action focus recovery | d03_suite.gd; audit missing cases | Pending |
| Extension and imported rig replacement | d04_suite.gd, movement/combat suites | Pending contract audit |
| Persistent world and NPCs | d07_suite.gd, d08_connections_suite.gd, level02_sector_suite.gd | Pending integrated run |
| LEVEL-03 through LEVEL-07 | Level-specific suites and manual traversal | Deferred |
| Windows/macOS native and tagged artifacts | Release matrix | Deferred |

## Reproducible payload measurement

Run `make build` with matching pinned Godot export templates. The existing
export checker validates required files and emits
`build/logs/export-size.json` and an ACTION5_EXPORT_SIZE log record.
The gzip level-6 estimate sums individually compressed exported files,
including optional files. It is not measured initial network traffic.
The 50 MB target and 100 MB review threshold are decimal bytes.
Exceeding either is reported, not silently treated as a performance pass.

## Runtime performance acceptance

Use a release export, Compatibility renderer, fixed 60 Hz physics,
native 1920x1080 and browser 1280x720. Record actual viewport dimensions,
VSync/frame cap, actor count and active tracer count. Warm up before
sampling; record duration, frame-time median/p95, FPS and memory, separately
for idle arena, combat and multi-actor encounter. Repeat on the same
hardware and configuration before comparing revisions. Headless physics
timings are not rendered FPS. Native 60 FPS and Web 30 FPS remain
provisional targets; no runtime measurements are claimed by this change.

## Handoff

Run make check and request Full E2E on the latest PR commit. Attach logs
and record failed or unverified rows explicitly. Do not close #20 until
the remaining levels, manual acceptance, performance measurements and
tagged export matrix are verified. No addon boundary or runtime API
changes are introduced here.
