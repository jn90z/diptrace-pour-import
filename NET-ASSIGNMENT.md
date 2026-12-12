# Geometric Evidence Net Assignment

GENA was named on December 2, 2026. The current classifier is GENA v2.0.

Project maintainer: jn90z. Copyright notice and licensing: see [LICENSE](LICENSE) (MIT). This descriptive technical name is not a claim of trademark registration, patent protection, exclusive ownership of the method, or proven novelty. Development involved human direction, practical PCB testing and AI-assisted implementation. The repository history records implementation changes; the date above is the naming date, not a claimed first invention date.

The Geometric Evidence Net Assignment algorithm is an independently developed component of this project. It is not an official DipTrace algorithm, feature or technology. References to DipTrace describe interoperability with DipTrace PCB Layout XML.

## Current workflow

Auto Net Assignment is on by default in the GUI and CLI. GENA evaluates Top and Bottom pours using pad centers, pad coverage, traces and ratlines from the same copper layer. Through pads can contribute to both faces. A trace must stay on the pour's layer between its endpoint pads to earn direct connectivity credit.

- **Import new pours** carries over a native pour's source net when the unique name and placed component-pad membership match the destination. GENA evaluates remaining outer-layer pours against the destination PCB.
- **Update existing pours** keeps valid nets by default and evaluates missing or invalid assignments. **Replace existing nets** also evaluates assigned pours and applies clear decisions. Competing and unresolved decisions retain the stored assignment.

## Interface

`Get-PourNetDecision` collects the destination evidence for a pour and returns the weighted decision. The legacy classifier consumes the same evidence for comparison in the log. The result contains the net ID and name, the decision reason, evidence details and a review flag.

## Geometry and decision methodology

For component position (x,y), local pad position (u,v), and rotation a in radians, the transformed pad center is (x + u cos(a) - v sin(a), y + u sin(a) + v cos(a)). Bottom-side components reflect local X before rotation. Bounding boxes reject irrelevant candidates before strict polygon containment tests. Trace centerline segments are clipped to the polygon and contained length times width estimates strip area. Pad depth is the minimum Euclidean distance to a polygon edge.

### Evidence collection

The importer reconstructs destination footprint pad centers from component positions, rotations and pad offsets. It groups centers strictly inside each polygon by destination net, excluding points on the boundary. It also measures routed trace and same-net ratline centerline containment, counts internal endpoints and estimates trace strip area from contained length multiplied by width.

### Legacy decision order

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


## Legacy pseudocode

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

Synthetic regression tests exercise the decision rules; these are not a statistical accuracy guarantee.

## Attribution and rights

The earlier DXF-to-pour conversion technique is credited to the [DipTrace forum workaround](https://diptrace.com/forum/viewtopic.php?t=13968). The net inference implementation is documented separately here. The MIT license remains unchanged; preserve its required notices when redistributing substantial portions. No legal clearance or patentability opinion is implied.

## Coverage fallback (legacy classifier history)

After the strong-center rule, estimate pad coverage with a deterministic 16×16 local sample grid for rectangular (including approximate rounded corners), ellipse and obround pads, rotated with the footprint and pad angle. Unsupported custom or offset stacks retain center evidence. A unique net with two pads at least 40% covered, at least one 70% covered, and a direct existing pad-to-pad trace plus contained trace length may be selected with mandatory review. This is approximate, not exact intersection or a full routed connectivity graph. Other pour outlines are never evidence. These describe the historical fallback; the weighted classifier below is authoritative.

### Ratline-aware coverage fallback

The coverage fallback accepts a same-net ratline or direct trace connecting two qualifying pad identities, with positive centerline containment for that connection. A unique qualifying ratline net takes precedence over trace-only candidates. Multiple qualifying ratline nets remain unresolved; absent ratlines, multiple qualifying trace nets remain unresolved. Strong-center assignments remain unchanged. Crossing routes and neighboring pours alone cannot satisfy this fallback. Coverage thresholds remain 40% for both pads and 70% for at least one. All fallback assignments require review.

## v2.0 weighted engine

GENA scores all candidate nets on a 100-point scale. Ratline connectivity contributes up to 35 points, qualifying pad coverage 25, enclosed pad count 20, direct trace connectivity 10, routed containment 7 and boundary depth 3.

Coverage sums use pads with at least 40% coverage. Coverage and center counts are normalized by the largest candidate value with a floor of one. Contained trace length and estimated strip area have equal shares and use their respective maxima. Mean pad depth uses the maximum candidate depth. Connectivity is binary and uses the 40/70% pad coverage rule or an internal ratline with two enclosed centers.

To qualify, a candidate needs two enclosed pad centers, qualifying connectivity or one enclosed center with routed copper. The highest-ranked candidate normally needs at least 20 points and a lead of 5 points. A score below 45, a lead below 15, meaningful competing evidence or disagreement with the legacy classifier triggers review. The boundary-depth exception below can select a qualifying candidate and always triggers review.

### Optional pad preferences

An import preference applies to a particular displayed pad number and note on matching parts, values and footprints. For an already qualified candidate, an enclosed pad center earns the selected bonus of 10 or 20 points. A pad whose center falls outside can contribute a fraction of the bonus when GENA measures at least 15% copper coverage. The net receives its largest eligible bonus once.

A selected pad can also qualify a net when at least 25% of the pad overlaps and an attached pad-to-pad trace runs inside the polygon on its layer. In that case the full selected bonus contributes toward the 20-point minimum. The adjusted winner still needs a 5-point lead. When a qualifying preference bonus applies, weighted ranking takes precedence over the legacy depth exception. Winning preferences are logged and flagged for review.

## Performance architecture

Both decision engines consume one per-pour evidence snapshot. The point-in-polygon inner loop uses embedded C# when available, with the original PowerShell fallback and unchanged boundary tolerance. Only the most recent polygon coordinate array is cached. Resource telemetry reports process peak working set, current private memory, handles and GC counts at successful export. Weights, sampling resolution and thresholds are unchanged. Pad sample precomputation and spatial indexing are described below.

### Weighted regression correction

After scoring all candidates, a validated boundary-depth constraint may select the deeper eligible net when exactly two nets each have one enclosed pad, no candidate has qualifying ratline or direct trace connectivity, depth ratio is at least 1.8 and depth advantage is at least 5% of minimum polygon span. Always flag this decision for review. Raw scores remain unchanged. Incidental route-only competitors no longer trigger review by their mere presence; score, margin, pad evidence and legacy disagreement checks remain.

### Compiled geometry acceleration

Compiled coverage, boundary depth and segment clipping use the same sampling grid, formulas and tolerances as the PowerShell fallback. Sample coordinates are lazily cached once per eligible pad (at most 512 doubles per pad), and the polygon cache remains single-entry. No scoring or review logic changes. Spatial indexing is described in the next section.

### Spatial bounds index

Build a sorted X-minimum bounding-box index once per board for pad circumscribed bounds and route centerline bounds. Query inclusive polygon bounds before exact tests, preserving original record order. Reuse the pad index in alignment preflight. When compiled geometry is unavailable, use the original full collections. No changes to scoring, sampling, priorities or review rules. This is a conservative broad-phase filter, not a full R-tree; worst-case scanning remains linear. Historical Windows regression on two linear boards passed. This is not a current release acceptance claim.

Historical validation recorded 300/300 imported pours assigned across two linear boards, with zero legacy/weighted disagreements. Assignment counts and classifier agreement are not proof of electrical correctness. For current release acceptance, follow [production validation](docs/PRODUCTION-VALIDATION.md).

## Diagnostic performance and regression coverage

The audit branch buffers GUI display messages in ordered color runs while retaining the engine's detailed disk log. Engine reporting telemetry separates disk writes, explicit flushes and host writes; these durations overlap processing phases. The geometry unit tests compile the canonical shared DXF source and the integration tests exercise the shipping CLI. These infrastructure changes do not alter GENA scoring or qualification thresholds. Real-board performance and intended net correctness must be checked separately.
