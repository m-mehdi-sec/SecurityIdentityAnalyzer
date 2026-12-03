
# SecurityIdentityAnalyzer

A PowerShell-based security analysis tool that correlates user account information with authentication events to identify potential identity and access security risks.

## Overview

SecurityIdentityAnalyzer combines identity data from CSV files with authentication events from JSON files. It validates and normalizes input data, removes duplicate authentication events, summarizes account information, applies security detection rules and generates structured findings for further investigation.

The project focuses on identity security, authentication monitoring, event correlation, security automation and reliable data processing.

## Features

- CSV and JSON parsing and validation
- User account and administrator summaries
- Case-insensitive identity matching
- Duplicate username detection
- ISO 8601 timestamp validation and UTC normalization
- Authentication event deduplication
- Nine security detection rules
- Multiple findings per authentication event
- Collision-safe grouping by username and IP address
- Rolling 10-minute authentication correlation
- Successful authentication detection following repeated failures
- Administrator authentication failure correlation across multiple IP addresses
- Structured evidence counts and time-window information
- Timestamped execution logging
- Structured CSV and JSON reports
- Error handling and protection against stale reports
- Consistent report generation across repeated executions

## Project Structure

```text
SecurityIdentityAnalyzer/
├── input/
│   ├── users.csv
│   └── events.json
├── scripts/
│   └── analyze.ps1
├── docs/
│   └── DEVELOPMENT.md
├── output/
│   ├── analysis.log
│   ├── security_report.csv
│   └── findings.json
├── .gitignore
└── README.md
```

The output directory and report files are generated automatically during execution.

### Project Files

| File | Description |
|---|---|
| [analyze.ps1](scripts/analyze.ps1) | Main security analysis script |
| [users.csv](input/users.csv) | Simulated user account data |
| [events.json](input/events.json) | Simulated authentication events |
| [DEVELOPMENT.md](docs/DEVELOPMENT.md) | Development history and verification results |

## Requirements

- PowerShell 7.5 or later
- Windows
- No external PowerShell modules required

Developed and tested using PowerShell 7.7.0 on Windows 11.

PowerShell 7.5 or later is required for the `ConvertFrom-Json -DateKind String` parameter, which preserves the original timestamp strings during JSON parsing.

## Usage

Run the following command from the project root:

```powershell
pwsh -NoProfile -File ./scripts/analyze.ps1
```

Input and output paths are resolved relative to the script location, allowing execution from different working directories.

## Input Data

### User Accounts

The `input/users.csv` file contains account information.

| Field | Description |
|---|---|
| username | Unique account identifier |
| last_login | Last recorded login date |
| status | Account status: active or disabled |
| role | Account role: user or admin |

### Authentication Events

The `input/events.json` file contains authentication events.

| Field | Description |
|---|---|
| user | Username associated with the event |
| access | Authentication result: successful or failed |
| ip | Source IP address |
| mfa | Boolean multi-factor authentication indicator |
| timestamp | ISO 8601 event timestamp with an explicit time zone |

All included input data is simulated.

## Data Normalization and Deduplication

Authentication timestamps are validated and converted to UTC date-time objects for chronological comparisons.

The original timestamp string is preserved for duplicate detection.

An authentication event is considered an exact duplicate when all five original fields match:

- `user`
- `access`
- `ip`
- `mfa`
- `timestamp`

Duplicate detection uses a structured composite key with case-sensitive comparison. The first occurrence is retained, and subsequent exact duplicates are removed.

All detection rules process the same validated and deduplicated event collection.

The analysis log records:

- Raw authentication event count
- Unique authentication event count
- Removed duplicate event count

## Detection Rules

| Rule | Description | Priority |
|---|---|---|
| R1 | Successful authentication by a disabled account | HIGH |
| R2 | Successful administrator authentication without MFA | HIGH |
| R3 | Authentication event associated with an unknown account | WARNING |
| R4 | At least three unique failed authentication attempts for the same username and IP address across the dataset | WARNING |
| R5 | Failed authentication by a disabled account | WARNING |
| R6 | At least three unique failed authentication attempts for the same username and IP address within a rolling 10-minute window | WARNING |
| R7 | Successful authentication following at least three unique failed attempts for the same username and IP address within the preceding 10 minutes | HIGH |
| R8 | Successful authentication associated with an account missing from the user dataset | HIGH |
| R9 | Failed authentication attempts against an administrator account from at least two distinct source IP addresses | WARNING |

Multiple applicable rules may generate findings from the same authentication event or related event sequence.

Priority levels are predefined classifications for analysis and investigation. They do not represent a validated risk-scoring model or confirmed incident severity.

### Correlation Logic

#### R4 — Failed Authentication Aggregation

R4 evaluates unique failed authentication events across the entire dataset.

Events are grouped using separate username and IP address properties to prevent composite-key collisions.

One finding is generated for each group containing at least three failed attempts.

#### R6 — Rolling Time-Window Correlation

R6 groups failed authentication events by username and IP address and sorts them chronologically using normalized UTC timestamps.

A finding is generated when at least three unique failed attempts occur within a rolling 10-minute window.

Qualifying windows that share authentication events are merged into a single matched event group to reduce redundant findings. Separate matched event groups can generate separate findings.

The 10-minute boundary is inclusive.

#### R7 — Successful Authentication After Repeated Failures

R7 evaluates each unique successful authentication event against preceding failed attempts for the same username and IP address.

At least three unique failed attempts must occur within the preceding 10 minutes.

The beginning of the time window is inclusive, while the successful authentication timestamp is excluded from the failed-event interval.

One finding is generated per qualifying successful authentication event.

#### R8 — Unknown Account Authentication

R8 identifies successful authentication events associated with usernames that are not present in the user account dataset.

An event may trigger both R3 and R8.

A missing account record does not independently confirm unauthorized access.

#### R9 — Administrator Authentication Failures Across Multiple IP Addresses

R9 identifies administrator accounts with failed authentication attempts originating from at least two distinct source IP address strings.

The rule evaluates the entire dataset without a time-window restriction.

One aggregated finding is generated per qualifying administrator account.

Multiple source IP addresses alone do not confirm account compromise.

## Analysis Workflow

```text
CSV User Accounts     JSON Authentication Events
        |                         |
        |                 Event Validation
        |                         |
        |                 UTC Normalization
        |                         |
        |                 Event Deduplication
        |                         |
 User Validation                  |
        |                         |
        +------------+------------+
                     |
              Account Summary
                     |
             Identity Correlation
                     |
             Detection Rules R1-R9
                     |
              Security Findings
                     |
        +------------+------------+
        |            |            |
   Analysis Log   CSV Report   JSON Report
```

## Expected Results

The included sample dataset contains eight user accounts and 17 authentication events, including one exact duplicate.

### Account Summary

| Metric | Count |
|---|---:|
| Total user accounts | 8 |
| Active accounts | 6 |
| Disabled accounts | 2 |
| Administrator accounts | 3 |
| Active administrator accounts | 2 |

### Authentication Event Summary

| Metric | Count |
|---|---:|
| Raw authentication events | 17 |
| Unique authentication events | 16 |
| Removed duplicate events | 1 |

### Security Findings

| Rule | Username | IP Address | Priority | Evidence Count |
|---|---|---|---|---:|
| R1 | markus | 10.0.0.25 | HIGH | 1 |
| R2 | markus | 10.0.0.25 | HIGH | 1 |
| R2 | oscar | 10.0.0.30 | HIGH | 1 |
| R3 | unknown_user | 172.16.0.50 | WARNING | 1 |
| R3 | ghost | 203.0.113.25 | WARNING | 1 |
| R4 | erik | 192.168.1.50 | WARNING | 3 |
| R4 | anna | 203.0.113.20 | WARNING | 3 |
| R5 | david | 172.16.0.51 | WARNING | 1 |
| R6 | erik | 192.168.1.50 | WARNING | 3 |
| R6 | anna | 203.0.113.20 | WARNING | 3 |
| R7 | anna | 203.0.113.20 | HIGH | 4 |
| R8 | ghost | 203.0.113.25 | HIGH | 1 |
| R9 | erik | 192.168.1.50, 203.0.113.8 | WARNING | 4 |

### Findings Summary

| Priority | Count |
|---|---:|
| HIGH | 5 |
| WARNING | 8 |
| **Total** | **13** |

## Output Reports

| File | Purpose |
|---|---|
| analysis.log | Execution history, record counts, findings and technical errors |
| security_report.csv | Tabular findings for manual review and spreadsheet analysis |
| findings.json | Structured findings for automated processing and potential integration with other tools |

### Report Fields

| CSV Field | JSON Field | Description |
|---|---|---|
| RuleID | rule_id | Detection rule identifier |
| Username | username | Account associated with the finding |
| IPAddress | ip_address | Source IP address or aggregated IP address list |
| Priority | priority | Predefined finding priority |
| Description | description | Explanation of the detected security condition |
| EvidenceCount | evidence_count | Number of unique authentication events supporting the finding |
| TimeWindow | time_window | Applicable correlation time window |

EvidenceCount represents the number of authentication events supporting an individual finding, rather than a count of confirmed incidents.

For R7, EvidenceCount includes both the preceding failed attempts and the successful authentication event.

TimeWindow is set to `10 minutes` for R6 and R7. For other rules, the field is empty in CSV reports and null in JSON reports.

CSV and JSON reports are regenerated for each execution. The analysis log retains execution history.

A successful analysis with no findings produces a CSV file containing only column headers and a valid empty JSON array.

## Error Handling

The script validates input availability, readability, required fields, supported field values and authentication timestamps before performing security analysis.

Duplicate usernames are rejected to prevent ambiguous identity matching.

Existing reports are removed before analysis. If analysis fails, the script attempts to remove incomplete or stale reports.

Report cleanup failures are reported through standard error and recorded in the analysis log when logging is available. The original analysis error remains the primary failure.

| Exit Code | Meaning |
|---|---|
| 0 | Analysis completed successfully |
| 1 | Validation or technical failure |

A successful execution does not necessarily mean that the environment is secure. It indicates that the analysis completed successfully.

## Testing and Verification

### Regression and Integration Tests

The final implementation was manually verified using isolated project copies.

| Test | Expected Result | Status |
|---|---|---|
| Original dataset | 10 unique events, 7 findings | PASS |
| Extended dataset | 17 raw events, 16 unique events, 13 findings | PASS |
| Duplicate removed manually | Identical JSON findings | PASS |
| Invalid calendar timestamp | Exit code 1, no remaining reports | PASS |
| Missing users.csv with stale reports | Exit code 1, stale reports removed | PASS |
| Two consecutive executions | 13 findings per report, two new successful log entries | PASS |

All six regression and integration tests passed.

The original dataset produces seven findings because R6 additionally identifies the existing sequence of failed authentication attempts associated with Erik.

### Additional Verification

Additional controlled scenarios were used during development to evaluate:

- Missing input files and invalid JSON structures
- Unsupported account status, role and authentication values
- Invalid username data types and empty IP address fields
- Duplicate usernames, including different letter casing
- Unknown account authentication
- Exact duplicate authentication events
- Invalid timestamps and missing time-zone information
- Rolling time-window boundaries
- Overlapping and separate matched event groups
- Successful authentication before or after qualifying failed attempts
- Administrator and standard-user authentication failures across multiple IP addresses
- Composite-key collision handling
- Empty report generation
- CSV and JSON report consistency
- Locked report files and cleanup failure handling
- Execution from different working directories
- PowerShell syntax validation

## Known Limitations

- R4 and R9 evaluate authentication events across the entire input dataset without a defined time window.
- Duplicate detection identifies exact field matches rather than semantically equivalent events.
- IP address fields are not fully validated or normalized. Equivalent IP address representations may be treated as distinct values.
- Username matching assumes a single identity namespace.
- Account information represents a static snapshot rather than historical account state.
- Successful authentication by a disabled account may result from synchronization delays.
- Missing account records may result from incomplete or inconsistent identity exports.
- The meaning of the MFA indicator depends on the source system.
- Authentication events with identical timestamps do not establish a reliable chronological sequence.
- Findings represent potential security risks, not confirmed security incidents.
- Report files that cannot be removed due to file locks or permission restrictions may remain on disk. Cleanup failures are reported explicitly.
- The tool processes local files and does not provide real-time monitoring or automated incident response.
- The implementation has not been benchmarked for large-scale authentication datasets.

The current implementation is intended for controlled security analysis using simulated datasets.

## AI-Assisted Development

GitHub Copilot was used to assist with incremental implementation, troubleshooting, code review and code improvements.

AI-generated changes were reviewed against the intended detection logic and verified through controlled test scenarios, expected results and manual execution.

Development issues were investigated and corrected individually to preserve existing functionality and avoid unnecessary complexity.

AI-generated suggestions and test results were not treated as sufficient evidence without reviewing the relevant implementation and independently verifying the final behavior.

## Version

### v1.1.0 — Advanced Authentication Correlation

- Added detection rules R6-R9
- Added UTC timestamp normalization and validation
- Implemented exact authentication event deduplication
- Added rolling time-window correlation
- Improved failed authentication grouping
- Extended CSV and JSON reports with evidence counts and time-window information
- Improved report cleanup error handling
- Completed regression and integration verification

### v1.0.0 — Initial Release

Initial implementation of identity correlation, detection rules R1-R5, input validation, logging and structured report generation.

## Author

**Muhammad Mehdi**

IT Security Developer Student

Focused on SOC operations, Blue Team security, threat detection, and security automation.

[![GitHub](https://img.shields.io/badge/GitHub-181717?style=flat-square&logo=github&logoColor=white)](https://github.com/m-mehdi-sec)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-0077B5?style=flat-square&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/m-mehdi-sec)
