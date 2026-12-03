# Development and Verification

This document records issues identified during the development, testing and code review of SecurityIdentityAnalyzer v1.0.0.

## Development Issues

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

## Verification Approach

Development and verification followed an incremental process:

1. Identify and reproduce the issue.
2. Investigate the relevant implementation.
3. Apply a focused correction.
4. Verify the correction using controlled test data.
5. Restore the original input files.
6. Confirm that existing functionality remains intact.

AI-assisted changes were reviewed against the intended security logic and verified through controlled testing and manual execution.

## Final Baseline

| Metric | Expected | Observed |
|---|---:|---:|
| User accounts | 8 | 8 |
| Active accounts | 6 | 6 |
| Disabled accounts | 2 | 2 |
| Administrator accounts | 3 | 3 |
| Active administrator accounts | 2 | 2 |
| Authentication events | 10 | 10 |
| Security findings | 6 | 6 |
| HIGH findings | 3 | 3 |
| WARNING findings | 3 | 3 |

All identified functional issues were addressed. Known limitations are documented in the project README.

## Version

v1.0.0
