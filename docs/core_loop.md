# Core Loop

## Sandbox loop

1. Load a scenario or benchmark episode.
2. Review squads, objectives, tags, and default doctrines.
3. Let doctrine or a scripted baseline handle the opening behavior.
4. Observe movement, contacts, suppression, garrisoning, and combat outcomes.
5. Manually intervene with tactical commands when necessary.
6. Review events, decision traces, replay snapshots, and current score explanation.
7. Adjust doctrine rules, baseline operations, or episode weights and repeat.

## Benchmark loop

1. Load an `EpisodeSpec`.
2. Run a `command` or `doctrine` baseline.
3. Evaluate the resulting `EpisodeResult`.
4. Export a result bundle.
5. Reload the bundle in the viewer and compare score drivers.

## Prototype goals

- Validate that automated doctrine is more interesting than full-time micro.
- Make AI behavior legible through event logs and decision traces.
- Keep the tactical layer small enough to iterate quickly.
- Make short tactical episodes reproducible enough to serve as benchmark tasks.
