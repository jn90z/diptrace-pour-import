# Geometric Evidence Net Assignment

Algorithm version 1.0.0 — named December 2, 2026.

Project maintainer: jn90z. Copyright notice and licensing: see [LICENSE](LICENSE) (MIT). This descriptive technical name is not a claim of trademark registration, patent protection, exclusive ownership of the method, or proven novelty. Development involved human direction, practical PCB testing and AI-assisted implementation. The repository history records implementation changes; the date above is the naming date, not a claimed first invention date.

The Geometric Evidence Net Assignment algorithm is an independently developed component of this project. It is not an official DipTrace algorithm, feature or technology. References to DipTrace describe interoperability with DipTrace PCB Layout XML.

## Interface

`Invoke-GeometricEvidenceNetAssignment($pour,$evidence,$routes)` in `Merge-DipTracePours.ps1` returns Id, Name, Details, Location, PadDetails, RouteDetails, Competing and Reason. It uses precomputed destination pad/route evidence. No additional script dependency is required.

## Geometry and decision methodology

For component position (x,y), local pad position (u,v), and rotation a in radians, the transformed pad center is (x + u cos(a) - v sin(a), y + u sin(a) + v cos(a)). Bounding boxes reject irrelevant candidates before strict polygon containment tests. Trace centerline segments are clipped to the polygon; contained length times width estimates strip area. Pad depth is the minimum Euclidean distance to a polygon edge.

## How automatic net assignment works

Auto Net Assignment is enabled by default in the GUI, optional in the CLI, and analyzes newly imported top-layer pours only. Existing pours are not reassigned.

### Evidence collection

The importer reconstructs destination footprint pad centers from component positions, rotations and pad offsets. It groups centers strictly inside each polygon by destination net, excluding points on the boundary. It also measures routed trace and same-net ratline centerline containment, counts internal endpoints and estimates trace strip area from contained length multiplied by width.

### Decision order

The first applicable rule wins:

| Step | Decision |
|---|---|
| 1 | Assign a net with at least two enclosed pad centers and a 2:1 lead over the next candidate, or no competitor. |
| 2 | Otherwise, assign the unique enclosed-pad candidate supported by a ratline with both endpoints inside the polygon. |
| 3 | Otherwise, assign a single enclosed-pad candidate if it is the only overlapping route net and has positive contained trace length. |
| 4 | Otherwise, when exactly one pad center is enclosed, assign its net if its positive contained trace length and estimated strip area both strictly exceed every competing route net. |
| 5 | Otherwise, for exactly two candidates with one enclosed pad each, assign the deeper pad only if its nearest-edge distance is at least 1.8 times the other and its advantage is at least 5% of the smaller polygon bounding-box dimension. |
| 6 | Otherwise, leave the pour unassigned. |

Step 1 requires review if another net has an enclosed pad. Steps 2–5 always require review. Crossing traces or larger estimated copper area alone do not determine the winner. No net names or component designators are hardcoded.

These are conservative heuristics, not proof of electrical or thermal intent. The designer must review ambiguous assignments and may override them in DipTrace.

### Review and diagnostics

- **HIGH:** unresolved net assignment.
- **REVIEW:** competing pad evidence or a fallback assignment.
- Verbose logging includes all analyzed pours, pad references and internal IDs, coordinates, bounds, boundary depths, trace and ratline measurements, and decision reasons.

Internal pad IDs may differ from displayed pin numbers. Trace strip area is an estimate, not exact copper surface intersection.


## Pseudocode

```text
collect enclosed pad centers grouped by destination net
measure overlapping route evidence and pad boundary depths
if strong pad dominance: assign
else if unique internal ratline supports enclosed candidate: assign and review
else if single pad candidate has unique routed net: assign and review
else if exactly one enclosed pad dominates competing routes in length and area: assign and review
else if two single-pad candidates satisfy depth thresholds: assign deeper and review
else: leave unassigned and require review
```

## Validation history

Reported production-style tests: 60, 81 and 240 imported pours assigned on three designs after successive algorithm improvements; the 81-pour case included a designer override for thermal intent. The final two terminal assignments in the 240-pour case were confirmed by the project maintainer. These observations are not a statistical accuracy guarantee. See the README for limitations and performance context. No customer design files are included.

## Attribution and rights

The earlier DXF-to-pour conversion technique is credited to the [DipTrace forum workaround](https://diptrace.com/forum/viewtopic.php?t=13968). The net inference implementation is documented separately here. The MIT license remains unchanged; preserve its required notices when redistributing substantial portions. No legal clearance or patentability opinion is implied.

## Development: v1.1.0-dev coverage fallback

After the strong-center rule, estimate pad coverage with a deterministic 16×16 local sample grid for rectangular (including approximate rounded corners), ellipse and obround pads, rotated with the footprint and pad angle. Unsupported custom or offset stacks retain center evidence. A unique net with two pads at least 40% covered, at least one 70% covered, and a direct existing pad-to-pad trace plus contained trace length may be selected with mandatory review. This is approximate, not exact intersection or a full routed connectivity graph. Other pour outlines are never evidence. Thresholds are provisional pending regression testing.

### Ratline-aware coverage fallback

The coverage fallback accepts a same-net ratline or direct trace connecting two qualifying pad identities, with positive centerline containment for that connection. A unique qualifying ratline net takes precedence over trace-only candidates. Multiple qualifying ratline nets remain unresolved; absent ratlines, multiple qualifying trace nets remain unresolved. Strong-center assignments remain unchanged. Crossing routes and neighboring pours alone cannot satisfy this fallback. Coverage thresholds remain 40% for both pads and 70% for at least one. All fallback assignments require review.

## v2.0 weighted engine

The v1.2.0 application exports weighted decisions and logs the legacy decision for comparison. All candidate nets are evaluated before selection. Weights: ratline endpoint connectivity 35, qualifying pad coverage 25, center count 20, direct trace connectivity 10, routed containment 7, boundary depth 3. Coverage sums (pads >=40%) and center counts are normalized by the maximum candidate sum/count with a floor of one; trace length and strip area use their respective maxima and equal shares; mean depth uses maximum candidate depth. Connectivity is binary, using the existing 40/70% endpoint rule or internal ratlines with two enclosed centers. A candidate must have two centers, qualifying connectivity, or one center with routed copper. Minimum score 20 and lead 5 points over all candidates; review if score below 45, lead below 15, competing candidates or legacy disagreement. Scores are not probabilities. These thresholds are retained for v2.0. No neighboring pour evidence. Both engines run during testing, so runtime may increase. Unsupported pad surfaces remain center-only. Final-build circular and offset-board regression tests remain outstanding.

## Performance development branch

Both decision engines consume one per-pour evidence snapshot. The point-in-polygon inner loop uses embedded C# when available, with the original PowerShell fallback and unchanged boundary tolerance. Only the most recent polygon coordinate array is cached. Resource telemetry reports process peak working set, current private memory, handles and GC counts at successful export. Weights, sampling resolution and thresholds are unchanged. Subsequent phases add pad sample precomputation and spatial indexing.

### Weighted regression correction

After scoring all candidates, a validated boundary-depth constraint may select the deeper eligible net when exactly two nets each have one enclosed pad, no candidate has qualifying ratline or direct trace connectivity, depth ratio is at least 1.8 and depth advantage is at least 5% of minimum polygon span. Always flag this decision for review. Raw scores remain unchanged. Incidental route-only competitors no longer trigger review by their mere presence; score, margin, pad evidence and legacy disagreement checks remain. CL555A and CL725B regression retests required.

### Phase 2 geometry acceleration

Compiled coverage, boundary depth and segment clipping use the same sampling grid, formulas and tolerances as the PowerShell fallback. Sample coordinates are lazily cached once per eligible pad (at most 512 doubles per pad), and the polygon cache remains single-entry. No scoring or review logic changes. Spatial indexing and diagnostic allocation improvements are deferred pending numerical regression tests.

### Phase 3 spatial bounds index

Build a sorted X-minimum bounding-box index once per board for pad circumscribed bounds and route centerline bounds. Query inclusive polygon bounds before exact tests, preserving original record order. Reuse the pad index in alignment preflight. When compiled geometry is unavailable, use the original full collections. No changes to scoring, sampling, priorities or review rules. This is a conservative broad-phase filter, not a full R-tree; worst-case scanning remains linear. Windows regression on two linear boards passed; circular and offset-board final-build testing remains outstanding.

Release validation: 300/300 imported pours assigned across two linear boards, zero legacy/weighted disagreements. This is not a substitute for electrical DRC.
