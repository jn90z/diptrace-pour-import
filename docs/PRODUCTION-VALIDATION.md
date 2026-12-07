# Production validation (development branch)

Use Windows PowerShell 5.1 and DipTrace 5.3. Keep all production XML, logs, board identifiers and results local. Do not commit them or attach them to public issues.

Download the development branch ZIP from GitHub and extract separately from the stable release. Record the exact commit. Run the three synthetic regression scripts in tests before production testing.

## Repeatable benchmark

Export a complete destination PCB XML and a separate DXF-derived source XML. Use identical input files and settings for stable and development runs. Save each output to a new filename outside the repository. Example (replace paths):

```powershell
.\Merge-DipTracePours.ps1 -TargetPath 'C:\Private\board.dipxml' -SourcePath 'C:\Private\shapes.dipxml' -OutputPath 'C:\Private\dev-run1.dipxml' -AutoAssignNet -SequentialPriority -PriorityStart 100 -Verbose
```

Use the same alignment, units, priority direction and pour settings on both versions. Run three times per version with unique output filenames and fresh PowerShell processes. Record median elapsed time, peakWorkingMB, privateMB (end-of-run, not peak), net detection ms, prepared, merged, duplicates, invalid, assigned, unresolved, review and legacy disagreement counts. Keep verbose logging identical across runs. AnalyzeOnly does not include export or final resource telemetry; use complete merges for benchmarking.

## Validation matrix

- Small linear board, known net assignments.
- Dense linear board, competing adjacent nets.
- Misaligned source with explicit Origins alignment.
- Circular board with ambiguous thermal-pad intent.
- Large circular board with unresolved candidates.
- Unrouted board with ratlines; routed board with traces.
- Actual exported offset, polygon and compound pads where available.

For every run, hash both input files before and after. Require identical hashes and successful built-in preservation verification. Open the new XML in DipTrace, inspect new pours, repour, run DRC and connectivity checks. Compare existing placements, routing, nets and pours with the original. Review every flagged and unresolved pour and check unflagged assignments against intended connectivity; agreement with legacy is not ground truth. Record wrong assignments separately from unresolved ones.

Do not approve for manufacturing solely on importer success. Stop on XML import failure, changed existing objects, unexpected net assignment or new unexplained DRC errors. Preserve the original .dip file and use a separate output .dip filename.

## Acceptance

No input modification or existing-object changes; no unexplained DRC/connectivity regression; all intended assignments verified or manually resolved. Compare performance only after correctness checks. Synthetic tests do not prove full serializer compatibility. D-shaped pads, mirrored components and full multilayer inference remain outside validated scope. Exact arc and rounded-corner conventions require real export validation.

Official PCB XML reference: https://diptrace.com/support/tutorials/xml_specs_PCB_html/

## Local benchmark command

Use separate stable and development checkouts. Run from the development checkout in Windows PowerShell:

```powershell
.\tests\Measure-PourImporter.ps1 -StableEngine 'C:\PourImporter\stable\Merge-DipTracePours.ps1' -DevelopmentEngine '.\Merge-DipTracePours.ps1' -TargetPath 'C:\Private\target.dipxml' -SourcePath 'C:\Private\source.dipxml' -ResultsDirectory 'C:\Private\Benchmarks' -Runs 3 -MergeOptions @('-AutoAssignNet','-SequentialPriority','-SourceMode','Shapes')
```

Adjust options to match the board, including alignment and priority ordering. The benchmark creates a unique subdirectory containing runs.csv, summary.csv, output boards and console/engine logs. It stops on failed runs or changed input hashes. Timing includes process startup and console capture. Memory and assignment statistics must currently be read from engine logs.

Keep results outside public repositories. Synthetic tests do not establish real-world serializer compatibility or electrical correctness. Review assignments, existing geometry and DRC in DipTrace before production approval.


## v1.3.0 release-candidate benchmark reporting

The development benchmark now writes numeric initialization stages, peak working set,
end-of-run private memory, assignment and planned pour-state counts into `runs.csv`.
`summary.csv` includes medians for each available metric. Empty fields on the
v1.2.1 baseline mean that the old engine did not emit that metric, **not zero**.
Do not compare missing values as measured improvements.

For a production retest, compare the two engines with three or more runs of each,
fresh output filenames, identical options and inputs. Inspect the per-output
engine log and console log for warnings, changed decisions and review flags.
Require `PreservationVerified=True` for every successful benchmark row.
Do not treat identical output hashes or a passing XML fingerprint as a
substitute for visual examination, net confirmation and DipTrace DRC.

Record local release sign-off for every representative board:

| Test item | Result | Reviewer / evidence kept locally |
|---|---|---|
| Branch commit SHA and passing Windows CI | Pending | |
| Input SHA-256 unchanged | Pending | |
| New pour counts, poured/unpoured and duplicate handling | Pending | |
| Existing board objects and pours unchanged | Pending | |
| Correct intended net for every newly assigned pour | Pending | |
| Offset/rotation/arc geometries and units checked | Pending | |
| GUI startup, progress, Analyze Only and failure recovery | Pending | |
| DipTrace 5.3 opens output and repours successfully | Pending | |
| DRC and connectivity differences reviewed | Pending | |
| Performance and memory comparison documented | Pending | |

Mark all rows with actual evidence before merging `feature/xml-specification-compliance`
into `main`. Do not publish v1.3.0 solely because automated tests pass.
