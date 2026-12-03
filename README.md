# SecurityIdentityAnalyzer

A PowerShell-based security analysis tool that correlates user account information with authentication events to identify potential identity and access security risks.

## Overview

SecurityIdentityAnalyzer combines identity data from CSV files with authentication events from JSON files. It validates input data, summarizes account information, applies security detection rules and generates structured findings for further investigation.

The project focuses on identity security, authentication monitoring, security automation and reliable data processing.

## Features

- CSV and JSON parsing and validation
- User account and administrator summaries
- Case-insensitive identity matching
- Duplicate username detection
- Five security detection rules
- Multiple findings per authentication event
- Failed authentication aggregation by username and IP address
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

## Requirements

- PowerShell 7
- Windows
- No external PowerShell modules required

Developed and tested using PowerShell 7.7.0 on Windows 11.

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
| status | Active or disabled account |
| role | Standard user or administrator |

### Authentication Events

The `input/events.json` file contains authentication events.

| Field | Description |
|---|---|
| user | Username associated with the event |
| access | Successful or failed authentication |
| ip | Source IP address |
| mfa | Multi-factor authentication indicator |
| timestamp | Event timestamp |

All included input data is simulated.

## Detection Rules

| Rule | Description | Priority |
|---|---|---|
| R1 | Successful authentication by a disabled account | HIGH |
| R2 | Successful administrator authentication without MFA | HIGH |
| R3 | Authentication event associated with an unknown account | WARNING |
| R4 | At least three failed authentication attempts from the same username and IP address | WARNING |
| R5 | Failed authentication by a disabled account | WARNING |

Each authentication event can trigger multiple applicable rules.

R4 generates one aggregated finding per username and IP address combination that reaches the detection threshold.

## Analysis Workflow

```text
CSV User Accounts     JSON Authentication Events
        |                         |
        +------------+------------+
                     |
              Input Validation
                     |
             Account Summary
                     |
            Identity Correlation
                     |
             Detection Rules
                     |
            Security Findings
                     |
        +------------+------------+
        |            |            |
   Analysis Log   CSV Report   JSON Report
```

## Expected Results

The included sample dataset contains eight user accounts and ten authentication events.

### Account Summary

| Metric | Count |
|---|---:|
| Total user accounts | 8 |
| Active accounts | 6 |
| Disabled accounts | 2 |
| Administrator accounts | 3 |
| Active administrator accounts | 2 |

### Security Findings

| Rule | Username | IP Address | Priority |
|---|---|---|---|
| R1 | markus | 10.0.0.25 | HIGH |
| R2 | markus | 10.0.0.25 | HIGH |
| R2 | oscar | 10.0.0.30 | HIGH |
| R3 | unknown_user | 172.16.0.50 | WARNING |
| R4 | erik | 192.168.1.50 | WARNING |
| R5 | david | 172.16.0.51 | WARNING |

Total expected findings: **6**

## Output Reports

| File | Purpose |
|---|---|
| analysis.log | Execution history, record counts, findings and technical errors |
| security_report.csv | Tabular findings for manual review and spreadsheet analysis |
| findings.json | Structured findings for automated processing and potential integration with other tools |

CSV and JSON reports are regenerated for each execution. The analysis log retains execution history.

A successful analysis with no findings produces a CSV file containing only column headers and a valid empty JSON array.

## Error Handling

The script validates input availability, readability, required fields and supported field values before performing security analysis.

Duplicate usernames are rejected to prevent ambiguous identity matching.

| Exit Code | Meaning |
|---|---|
| 0 | Analysis completed successfully |
| 1 | Validation or technical failure |

A successful execution does not necessarily mean that the environment is secure. It indicates that the analysis completed successfully.

## Testing and Verification

The implementation was verified using the following scenarios:

- Missing CSV input file
- Missing JSON input file
- Invalid JSON structure
- Unknown usernames
- Repeated executions without duplicated report findings
- Zero, single and multiple findings
- Unsupported account status, role and authentication values
- Invalid username data type and empty IP address
- Duplicate usernames with conflicting account attributes
- Duplicate usernames with different letter casing
- Execution from a different working directory

The original dataset was restored after testing and verified against the expected account counts and six security findings.

## Known Limitations

- R4 evaluates failed authentication attempts across the entire input dataset rather than a defined time window.
- Duplicate authentication events are not filtered.
- IP address and timestamp formats are not fully validated.
- Username matching assumes a single identity namespace.
- Account information represents a static snapshot rather than historical account state.
- Successful authentication by a disabled account may result from synchronization delays.
- The meaning of the MFA indicator depends on the source system.
- Findings represent potential security risks, not confirmed security incidents.
- The tool processes local files and does not provide real-time monitoring.

The current implementation is intended for controlled security analysis using simulated datasets.

## AI-Assisted Development

GitHub Copilot was used to assist with incremental implementation, troubleshooting and code improvements.

AI-generated changes were reviewed against the intended detection logic and verified through controlled test scenarios, expected results and manual execution.

Development issues were investigated and corrected individually to preserve existing functionality and avoid unnecessary complexity.

For documented development issues and verification results, see [Development and Verification](docs/DEVELOPMENT.md).

## Version

**v1.0.0** - Initial implementation of identity correlation, security detection rules, input validation, logging and structured report generation.

## Author

**Muhammad Mehdi**

IT Security Developer Student

Focused on SOC operations, Blue Team security, threat detection, and security automation.

[![GitHub](https://img.shields.io/badge/GitHub-181717?style=flat-square&logo=github&logoColor=white)](https://github.com/m-mehdi-sec)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-0077B5?style=flat-square&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/m-mehdi-sec)

