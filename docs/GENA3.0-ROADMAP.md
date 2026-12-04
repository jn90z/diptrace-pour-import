# GENA 3.0 — Statistical learning roadmap

Status: proposal, December 2026. No production algorithm changes authorized by this plan.

## Objective

Improve net inference reliability through reproducible statistical learning while retaining deterministic geometric evidence, explainability, conservative abstention and offline Windows execution. GENA v2.0 remains the production baseline. A high heuristic score is not a probability.

## Phase 1 — Freeze baseline and collect evidence

Record the exact engine version, configuration, geometry implementation and source revision for each run. Add opt-in local JSONL evidence export, with a versioned schema. Export one pour record and one record per candidate, including rejected candidates and pours with no candidates.

- Anonymous design-family, board revision, run, pour and local candidate identifiers.
- Raw enclosed-center counts, pad coverage fractions, supported/unsupported geometry indicators, qualifying pad counts, direct endpoint connectivity, internal ratline counts, contained trace lengths and estimated strip areas, mean depths and polygon dimensions.
- Normalized six evidence factors, v2 score, rank, margin, eligibility, override, legacy decision, final assignment and review reasons.
- Alignment mode, candidate count, geometry fallback status and missing-evidence indicators.

Keep unsupported measurements distinct from measured zeros. Do not export proprietary coordinates, board names, component names, customer data or source PCB XML by default. Keep datasets local and out of Git; use synthetic fixtures for public tests. No telemetry or automatic upload.

Acceptance: deterministic exports, schema tests, candidate completeness, unchanged v2 assignments and acceptable measured overhead.

## Phase 2 — Establish ground truth

Create a local review workflow that associates each pour with the designer-confirmed intended net, intentional no-net, intended net absent from candidates, or unknown/ambiguous intent. Record verification provenance and correction reason. Do not treat v2 predictions, legacy agreement, successful XML export or DRC alone as ground truth. Exclude unknown labels from supervised training, but report their frequency.

Track candidate-generation recall separately: a ranking model cannot recover a correct net absent from its candidate set. Include deliberately difficult geometries, unsupported pads, sparse routing, circular layouts, offsets and intentionally unassigned pours. Preserve repeated circuit and revision relationships for grouped validation.

Acceptance: reviewed labels, documented provenance, consistent identifier mapping and representative independent design families.

## Phase 3 — Statistical exploration and model training

Use an offline Python development environment with pinned dependencies, fixed seeds and reproducible configuration. No Python dependency for the distributed importer.

1. Establish v2 score/margin and deterministic rule baselines.
2. Analyze feature distributions, missingness, correlations and class imbalance. Coverage and centers, and route-related features, are potentially correlated.
3. Fit regularized logistic regression as a transparent baseline. A candidate-wise binary model estimates correctness but does not enforce mutually exclusive candidates.
4. Prefer evaluating a grouped conditional multinomial logistic model with an explicit NONE alternative. For pour p and candidate n, define z(p,n)=beta dot x(p,n). Define a separate NONE logit using pour-level features such as candidate count and absolute evidence quality. Then:

   P(n|p) = exp(z(p,n)) / [exp(z(p,NONE)) + sum over candidates k of exp(z(p,k))].

   Use stable log-sum-exp evaluation. Candidate features include raw and normalized evidence, missingness and selected physically justified interactions. Pour-level features shared equally across candidate logits cancel in softmax unless modeled through the NONE alternative or interactions.
5. Compare a simple nonlinear tree model only if independent validation justifies added complexity. Do not assume more complex models improve reliability.

Train by pour-level likelihood for grouped models; account for repeated circuit families and avoid letting large boards dominate evaluation. Treat intentional no-net and missing-correct-candidate as distinct label reasons even if both map to NONE for ranking. Unknown intent is not NONE.

Acceptance: reproducible coefficients, documented feature transforms, interpretable effects and comparison with frozen v2 on held-out design families.

## Phase 4 — Validation and probability calibration

Split by independent design family, not individual pours; related revisions and repeated circuits must remain in the same partition. Use grouped cross-validation for model selection, a separate calibration partition or out-of-fold predictions, and an untouched final test set. If independent families are insufficient, collect more data rather than claiming generalization.

Evaluate temperature scaling for grouped softmax, and sigmoid/isotonic calibration for binary models where sample size supports it. Do not fit calibration or thresholds on final test labels. Report reliability plots, multiclass Brier score and log loss. Probability estimates are conditional on the model, candidate set and validation distribution, not guarantees.

Report:
- Candidate recall: true net present / labeled pours requiring a net.
- Assignment coverage: automatically assigned / evaluated pours.
- Assignment accuracy: correct / automatically assigned.
- False assignment rate: incorrect automatic assignments / automatically assigned; also report incorrect / all evaluated pours.
- Review recall: incorrect proposed assignments flagged / incorrect proposed assignments.
- Unnecessary review rate: correct proposed assignments flagged / correct proposed assignments.
- Risk–coverage curve, NONE detection, calibration, runtime and memory.
- Per-design results and design-family bootstrap uncertainty intervals where sufficient independent families exist.

Compare at matched coverage and matched error risk. Set acceptable risk and minimum coverage targets with the maintainer before final testing. Zero observed errors is not proof of zero risk.

## Phase 5 — Hybrid decision policy

Retain geometry extraction and explicit deterministic constraints. Initially preserve v2 eligibility and depth override in production. Evaluate proposed eligibility changes and overrides independently; a post-model override is not automatically covered by the model probability.

Use calibrated probability, competing-candidate separation, NONE probability and evidence quality to propose assign, review or abstain. Select thresholds from validation against an agreed false-assignment risk budget, not arbitrary confidence percentages. Missing or out-of-distribution evidence should trigger conservative review or abstention. Do not silently fall back to the next candidate after a failed safety constraint.

Distinguish model probability from final policy reliability. Log raw model ranking, probability, constraint decisions, overrides and final selection. Compare v2 and v3 in shadow mode without changing exported nets or pour states. Designer approval and DipTrace electrical verification remain mandatory for ambiguous cases.

## Phase 6 — Deployment

Export a versioned model artifact containing feature schema, coefficients, preprocessing, calibration parameters, thresholds, training provenance and checksum. Implement deterministic inference in PowerShell or embedded C# using numerically stable arithmetic. Verify parity with offline reference fixtures and preserve v2 fallback for absent, incompatible or invalid models. No online learning, network service or external runtime required.

Test empty candidate sets, NONE, ties, missing features, extreme logits, unsupported geometry, boundary cases, deterministic repeatability, alignment and existing-pour preservation. Benchmark inference overhead and perform regression tests on independent designs.

## Release gates

- G1: schema and local evidence collection validated; no production behavior change.
- G2: sufficient independent, designer-labeled design families and documented candidate recall.
- G3: reproducible training, calibration and frozen held-out evaluation.
- G4: statistical model demonstrates lower error risk at comparable coverage or higher coverage at comparable risk, with uncertainty reported.
- G5: shadow-mode and Windows parity/regression checks pass; maintainer approves thresholds and rollout.
- G6: opt-in v3 inference, then consider default only after further review.

No fixed dataset size, probability threshold, accuracy claim or release date is established yet. Determine data requirements from independent design diversity, observed errors and desired uncertainty. If learning does not improve on v2, retain v2.

## Initial implementation order

- [ ] Agree on evidence schema and privacy rules.
- [ ] Implement opt-in local exporter and synthetic tests.
- [ ] Implement designer label import and validation.
- [ ] Build grouped evaluation and baseline reports.
- [ ] Train regularized models and calibrate probabilities.
- [ ] Evaluate shadow mode and deployment gates.

This branch is for research and planning; production releases and the separate documentation branch remain independent.
