
# Development and Verification

This document records issues identified during the development, testing and code review of SecurityIdentityAnalyzer v1.0.0 and v1.1.0.

## Development Issues

## v1.0.0 — Initial Implementation

### DEV-001 - Array Handling Under Strict Mode

- **Issue:** Input processing failed during initial implementation.
- **Root cause:** Inconsistent handling of scalar values and arrays under PowerShell Strict Mode, as identified during troubleshooting.
- **Correction:** Improved array handling during input processing.
- **Verification:** Successfully loaded eight user accounts and ten authentication events.
- **Status:** Resolved.

### DEV-002 - Empty Array Indexing

- **Issue:** Identity matching failed when an authentication event referenced an unknown username.
- **Root cause:** The script attempted to access the first element of an empty array.
- **Correction:** Added a count check before accessing the matching account.
- **Verification:** Unknown accounts correctly triggered R3, and the original dataset produced six findings.
- **Status:** Resolved.

### DEV-003 - CSV Export Warning

- **Issue:** A warning was reported during CSV export.
- **Root cause:** The warning was associated with the export implementation, but its exact cause was not independently confirmed.
- **Correction:** Adjusted the CSV export command.
- **Verification:** Subsequent executions completed without the reported warning.
- **Status:** Warning no longer observed.

### DEV-004 - Incorrect Report Structure

- **Issue:** Exported findings did not initially preserve the expected record structure.
- **Root cause:** Incorrect handling of returned findings and export collections.
- **Correction:** Updated finding collection handling and explicit field mapping during export.
- **Verification:** CSV and JSON reports contained six correctly structured findings with the required fields.
- **Status:** Resolved.

### DEV-005 - Incomplete Analysis Logging

- **Issue:** The analysis log recorded the total number of findings but omitted individual finding details.
- **Root cause:** Logging was implemented for the finding count rather than each finding.
- **Correction:** Added timestamped logging for every security finding.
- **Verification:** The analysis log contained all six findings, including rule ID, username, IP address, priority and description.
- **Status:** Resolved.

### DEV-006 - Empty JSON Report

- **Issue:** JSON export did not reliably produce a valid empty array when no findings were detected.
- **Root cause:** Pipeline-based JSON serialization did not preserve the required array structure for an empty collection.
- **Correction:** Passed the findings collection directly to ConvertTo-Json using the InputObject parameter.
- **Verification:** Zero, single and multiple findings produced valid JSON arrays containing the expected number of records.
- **Status:** Resolved.

### DEV-007 - Insufficient Field-Value Validation

- **Issue:** Unsupported account status, role and authentication values were accepted.
- **Root cause:** Initial validation checked required fields and empty values without consistently validating supported values and data types.
- **Correction:** Added validation for supported status, role and access values, and string validation for usernames and IP addresses in authentication events.
- **Verification:** Invalid status, role and access values produced descriptive validation errors and exit code 1. Additional isolated tests covered invalid username data types and empty IP addresses. The original dataset continued to produce six findings.
- **Status:** Resolved.

### DEV-008 - Duplicate Usernames

- **Issue:** Duplicate usernames could create ambiguous identity matching and incorrect security findings.
- **Root cause:** Identity matching selected the first matching account without validating username uniqueness.
- **Correction:** Added a case-insensitive dictionary to detect duplicate usernames during CSV import.
- **Verification:** Conflicting duplicate usernames and case-variant duplicates were rejected with exit code 1. Error messages identified both affected CSV row numbers. The original dataset continued to produce six findings.
- **Status:** Resolved.

## v1.1.0 — Advanced Authentication Correlation

### DEV-009 - Timestamp Parsing During Test-Data Verification

- **Category:** Verification and data processing.
- **Issue:** The initial verification of the extended authentication dataset failed.
- **Root cause:** Automatic timestamp conversion during PowerShell JSON parsing was identified as a possible cause. The exact cause of the initial verification failure was not independently confirmed.
- **Correction:** Used System.Text.Json.JsonDocument to verify the original and appended event records. The analyzer was subsequently updated to use ConvertFrom-Json with DateKind String, preserving original timestamp values before explicit UTC normalization.
- **Verification:** Confirmed that the original ten authentication events were preserved, seven events were appended and the extended dataset contained 17 raw events and 16 unique events.
- **Status:** Verification completed successfully. Original timestamp preservation implemented.

### DEV-010 - Incorrect Expected Finding Count

- **Category:** Test expectation.
- **Issue:** The initial expected result anticipated four additional findings from detection rules R6-R9. Reviewing the original authentication events revealed another qualifying R6 event group.
- **Root cause:** The initial expectation did not account for Erik's three existing failed authentication attempts from the same IP address within a two-minute interval.
- **Correction:** Updated the expected results to include both qualifying R6 event groups. The detection logic was not modified to match an incorrect expected count.
- **Verification:** R6 correctly generated one finding for Erik and one for Anna. Rules R6-R9 produced five findings in total, resulting in 13 findings across all nine detection rules.
- **Status:** Resolved.

### DEV-011 - Composite-Key Collision in R4

- **Category:** Detection logic.
- **Issue:** R4 could incorrectly group authentication events or assign findings to the wrong username and IP address when input values contained delimiter characters.
- **Root cause:** Username and IP address values were combined into a delimiter-separated string and subsequently reconstructed using string splitting.
- **Correction:** Replaced delimiter-based grouping with structured groups containing separate username, IP address and event collection properties. Existing case-insensitive matching and detection thresholds were preserved.
- **Verification:** Controlled development tests covered usernames containing delimiter characters and distinct username/IP combinations that previously produced identical composite keys. Code review confirmed that grouping no longer depended on delimiter-based reconstruction. Manual regression testing confirmed that the extended dataset continued to produce two R4 findings and 13 total findings.
- **Status:** Resolved.

### DEV-012 - Incomplete R8 Finding Description

- **Category:** Report clarity.
- **Issue:** The revised R8 finding description identified a missing account record but did not explicitly state that the associated authentication event was successful.
- **Root cause:** The description was simplified during report improvements without preserving the complete security context of the detection rule.
- **Correction:** Updated the description to explicitly identify successful authentication associated with an account missing from users.csv. Retained the UTC authentication timestamp and the distinction between a potential security risk and a confirmed compromise.
- **Verification:** Subsequent executions generated one HIGH-priority R8 finding for ghost with the corrected description and expected evidence count.
- **Status:** Resolved.

### DEV-013 - Silent Report Cleanup Failures

- **Category:** Error handling.
- **Issue:** Failures during report cleanup could be suppressed, potentially leaving stale or incomplete reports without a corresponding diagnostic message.
- **Root cause:** Cleanup errors were ignored during failure handling.
- **Correction:** Added explicit terminating error handling for report removal. Each report is processed independently, and cleanup failures are reported through standard error and the analysis log when logging is available. The original analysis error remains the primary failure.
- **Verification:** Controlled development testing covered a locked report file and confirmed that cleanup failure information was reported while the other report could still be removed. The final implementation was reviewed, and manual regression tests confirmed that invalid timestamps and missing input files resulted in exit code 1 and successful removal of accessible stale reports.
- **Status:** Resolved. Files that cannot be removed because of operating system restrictions may remain on disk, but cleanup failures are reported explicitly.

### DEV-014 - PowerShell Syntax Error in Verification Command

- **Category:** Test implementation.
- **Issue:** An AI-generated verification command failed with a PowerShell parsing error during report-field validation.
- **Root cause:** A variable was immediately followed by a colon inside an interpolated string, causing PowerShell to interpret the expression incorrectly.
- **Correction:** Replaced the ambiguous variable reference with explicit variable delimitation using `${rule}:`.
- **Verification:** The corrected verification command completed successfully and reported the expected rule counts, evidence counts, time-window values and report structures.
- **Status:** Resolved. The issue affected the verification command rather than the analyzer.

### DEV-015 - Incorrect Assertion During Cleanup Testing

- **Category:** Test implementation.
- **Issue:** Initial locked-report cleanup tests failed their output assertions.
- **Root cause:** The test harness used a regular-expression-based path assertion. Incorrect escaping was identified as the likely cause of the failed assertions.
- **Correction:** Replaced the regular-expression assertion with a literal string comparison for the expected path.
- **Verification:** The revised development test reported successful detection of the original analysis error and the cleanup failure, with the expected behavior for the locked and accessible report files.
- **Status:** Resolved at the test-harness level.

### DEV-016 - Inconsistent Exit Code Verification

- **Category:** Manual verification.
- **Issue:** During the invalid timestamp regression test, the analyzer reported a validation failure and removed both reports, but a subsequent standalone LASTEXITCODE check returned 0 instead of 1.
- **Root cause:** The interactive terminal prompt was identified as a likely source of interference with LASTEXITCODE between commands. The exact prompt behavior was not independently confirmed.
- **Correction:** Executed the analyzer and displayed LASTEXITCODE within the same command sequence, preventing the interactive prompt from running between execution and verification.
- **Verification:** The repeated invalid timestamp test returned exit code 1. Subsequent missing-file and repeated-execution tests returned the expected exit codes.
- **Status:** Resolved at the verification level. No analyzer code change was required.

## Implementation Decisions

### Shared Validated Event Collection

All detection rules process the same validated and deduplicated authentication event collection.

This prevents duplicate events from inflating finding counts or creating misleading correlations. Existing detection conditions remain unchanged, while their input data is processed consistently.

### UTC Timestamp Handling

Authentication timestamps are preserved as original strings during JSON parsing and converted to UTC date-time objects for chronological comparisons.

Original timestamp strings remain part of the exact duplicate detection key.

PowerShell 7.5 or later is required because the implementation uses the DateKind parameter of ConvertFrom-Json.

### Correlation Boundaries

R6 uses an inclusive rolling 10-minute window.

Qualifying windows sharing authentication events are merged into a single matched event group to reduce redundant findings.

R7 includes failed authentication events occurring exactly 10 minutes before a successful authentication event but excludes failed events with timestamps equal to or later than that successful event.

R4 and R9 intentionally evaluate the complete input dataset without a time-window restriction.

### Evidence Count

EvidenceCount represents the number of unique authentication events supporting an individual finding.

For R7, the count includes both the preceding failed authentication attempts and the successful authentication event.

This definition provides a consistent event-based evidence count across all detection rules.

### Finding Interpretation

Detection rules identify conditions that may require further investigation.

A missing account record, repeated authentication failures or authentication attempts from multiple source IP addresses do not independently confirm a security incident.

Finding priorities are predefined classifications rather than validated risk scores.

## Verification Approach

Development and verification followed an incremental process:

1. Identify and reproduce the issue.
2. Investigate the relevant implementation.
3. Apply a focused correction.
4. Verify the correction using controlled test data.
5. Preserve or restore the intended input dataset.
6. Confirm that existing functionality remains intact.

GitHub Copilot assisted with implementation, troubleshooting, code review and controlled development tests.

AI-generated changes were reviewed against the intended detection logic. Reported development test results were supplemented with independent manual execution and regression testing.

Temporary project copies were used during final verification to avoid modifying the intended input dataset.

## Final Regression and Integration Tests

### Test 1 - Original Dataset

- **Purpose:** Verify that existing detection functionality remains intact after introducing R6-R9.
- **Input:** Original dataset containing eight user accounts and ten authentication events.
- **Expected:** Ten unique events, no removed duplicates, seven findings and exit code 0.
- **Observed:** Ten unique events, no removed duplicates, seven findings, three HIGH findings, four WARNING findings and exit code 0.
- **Status:** PASS.

The additional finding compared with v1.0.0 was generated by R6 for Erik's existing failed authentication sequence.

### Test 2 - Extended Dataset

- **Purpose:** Verify the complete detection workflow using the extended authentication dataset.
- **Input:** Eight user accounts and 17 authentication events, including one exact duplicate.
- **Expected:** 16 unique events, one removed duplicate, 13 findings and exit code 0.
- **Observed:** 16 unique events, one removed duplicate, 13 CSV findings, 13 JSON findings, five HIGH findings, eight WARNING findings and exit code 0.
- **Status:** PASS.

### Test 3 - Duplicate Removed Manually

- **Purpose:** Verify that the duplicate authentication event does not influence security findings.
- **Input:** Extended dataset with the exact duplicate removed manually.
- **Expected:** 16 raw events, 16 unique events, no removed duplicates and unchanged findings.
- **Observed:** 16 raw events, 16 unique events, no removed duplicates, 13 findings and exit code 0.
- **Verification:** A case-sensitive comparison of the complete JSON report before and after manual duplicate removal returned True.
- **Status:** PASS.

### Test 4 - Invalid Calendar Timestamp

- **Purpose:** Verify that invalid authentication timestamps prevent analysis and report generation.
- **Input:** An authentication event containing the invalid timestamp 2026-02-30T08:00:00Z.
- **Expected:** Descriptive validation error identifying the affected event and timestamp field, exit code 1 and no remaining CSV or JSON reports.
- **Observed:** The invalid timestamp was rejected, the affected event and field were identified, both reports were removed and the failure was recorded in the analysis log.
- **Verification:** Exit code 1 was confirmed by displaying LASTEXITCODE within the same command sequence as the analyzer execution.
- **Status:** PASS.

### Test 5 - Missing User Account File

- **Purpose:** Verify missing-input handling and stale-report protection.
- **Input:** Valid authentication events, missing users.csv and pre-existing stale CSV and JSON reports.
- **Expected:** Descriptive missing-file error, exit code 1 and removal of both stale reports.
- **Observed:** The missing file was identified, exit code 1 was returned, both stale reports were removed and the failure was recorded in the analysis log.
- **Status:** PASS.

### Test 6 - Consecutive Executions

- **Purpose:** Verify consistent report generation without accumulation of findings.
- **Input:** Extended dataset with all required input files restored.
- **Expected:** Two successful executions, each producing 13 CSV findings and 13 JSON findings, with two additional successful execution entries in the analysis log.
- **Observed:** Both executions returned exit code 0. Each generated 13 CSV findings and 13 JSON findings. The analysis log contained two additional successful execution entries.
- **Status:** PASS.

## Verification Summary

| Test | Result |
|---|---|
| Original dataset | PASS |
| Extended dataset | PASS |
| Duplicate removed manually | PASS |
| Invalid calendar timestamp | PASS |
| Missing user account file | PASS |
| Consecutive executions | PASS |
| Total | 6/6 PASS |

All six final regression and integration tests passed.

## Baseline Comparison

| Metric | v1.0.0 | v1.1.0 |
|---|---:|---:|
| User accounts | 8 | 8 |
| Active accounts | 6 | 6 |
| Disabled accounts | 2 | 2 |
| Administrator accounts | 3 | 3 |
| Active administrator accounts | 2 | 2 |
| Detection rules | 5 | 9 |
| Raw authentication events | 10 | 17 |
| Unique authentication events | Not tracked | 16 |
| Removed duplicate events | Not tracked | 1 |
| Security findings | 6 | 13 |
| HIGH findings | 3 | 5 |
| WARNING findings | 3 | 8 |

The baseline comparison uses the sample dataset associated with each version. The increase in findings reflects both the extended dataset and the additional detection rules.

## Final Detection Results

| Rule | Expected | Observed |
|---|---:|---:|
| R1 | 1 | 1 |
| R2 | 2 | 2 |
| R3 | 2 | 2 |
| R4 | 2 | 2 |
| R5 | 1 | 1 |
| R6 | 2 | 2 |
| R7 | 1 | 1 |
| R8 | 1 | 1 |
| R9 | 1 | 1 |
| Total | 13 | 13 |

## Remaining Limitations

The following limitations remain relevant to the current implementation:

- IP address values are not fully validated or normalized.
- Equivalent IP address representations may be counted as distinct source addresses.
- Duplicate detection uses exact field equality rather than semantic event equivalence.
- Static account data may not represent account state at the time of authentication.
- Report removal depends on operating system permissions and file availability.
- Performance has not been benchmarked against large authentication datasets.
- Detection results require contextual investigation before an incident can be confirmed.

These limitations are documented rather than treated as resolved functionality.

## Development Status

No unresolved functional defects were identified during the final regression and integration tests.

The temporary verification environment was removed after testing. Git status confirmed that only the intended input dataset and analyzer script had been modified before documentation updates.

## Version

v1.1.0
