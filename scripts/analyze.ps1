Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Import-UserData {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Validation failed: users CSV file was not found: $Path"
    }

    try {
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        $stream.Close()
    }
    catch {
        throw "Validation failed: users CSV file is not readable: $Path. $($_.Exception.Message)"
    }

    try {
        $users = @(Import-Csv -LiteralPath $Path)
    }
    catch {
        throw "Validation failed: unable to read users CSV file: $Path. $($_.Exception.Message)"
    }

    $requiredFields = @('username', 'last_login', 'status', 'role')

    if ($users.Count -eq 0) {
        throw "Validation failed: users CSV file contains no data rows: $Path"
    }

    $firstRowProperties = $users[0].PSObject.Properties.Name
    foreach ($field in $requiredFields) {
        if ($firstRowProperties -notcontains $field) {
            throw "Validation failed: users CSV file is missing required field '$field': $Path"
        }
    }

    $seenUsernames = [System.Collections.Generic.Dictionary[string, int]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    for ($index = 0; $index -lt $users.Count; $index++) {
        $rowNumber = $index + 2
        foreach ($field in $requiredFields) {
            $value = $users[$index].PSObject.Properties[$field].Value
            if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) {
                throw "Validation failed: users CSV row $rowNumber has a missing or empty '$field' value."
            }

            if ($field -eq 'username') {
                if ($seenUsernames.ContainsKey([string]$value)) {
                    $firstRowNumber = $seenUsernames[[string]$value]
                    throw "Validation failed: duplicate username '$value' found in users CSV row $rowNumber (first seen in row $firstRowNumber). Usernames must be unique, ignoring letter casing."
                }

                $seenUsernames[[string]$value] = $rowNumber
            }

            if ($field -eq 'status' -and $value -notin @('active', 'disabled')) {
                throw "Validation failed: users CSV row $rowNumber field 'status' has unsupported value '$value'. Supported values are 'active' or 'disabled'."
            }

            if ($field -eq 'role' -and $value -notin @('user', 'admin')) {
                throw "Validation failed: users CSV row $rowNumber field 'role' has unsupported value '$value'. Supported values are 'user' or 'admin'."
            }
        }
    }

    return ,$users
}

function Import-EventData {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Validation failed: events JSON file was not found: $Path"
    }

    try {
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        $stream.Close()
    }
    catch {
        throw "Validation failed: events JSON file is not readable: $Path. $($_.Exception.Message)"
    }

    try {
        $jsonText = Get-Content -LiteralPath $Path -Raw
        $data = $jsonText | ConvertFrom-Json
    }
    catch {
        throw "Validation failed: unable to parse events JSON file: $Path. $($_.Exception.Message)"
    }

    if ($null -eq $data) {
        throw "Validation failed: events JSON file is empty or contains no JSON value: $Path"
    }

    if ($null -eq $data.PSObject.Properties['events']) {
        throw "Validation failed: events JSON file must contain an 'events' array: $Path"
    }

    $eventsProperty = $data.PSObject.Properties['events'].Value
    if ($null -eq $eventsProperty -or $eventsProperty -isnot [System.Array]) {
        throw "Validation failed: the 'events' field must be a JSON array: $Path"
    }

    $requiredFields = @('user', 'access', 'ip', 'mfa', 'timestamp')

    for ($index = 0; $index -lt $eventsProperty.Count; $index++) {
        $event = $eventsProperty[$index]
        $eventNumber = $index + 1

        if ($null -eq $event -or $event -isnot [System.Management.Automation.PSCustomObject]) {
            throw "Validation failed: events array item $eventNumber is not a JSON object."
        }

        foreach ($field in $requiredFields) {
            $property = $event.PSObject.Properties[$field]
            if ($null -eq $property) {
                throw "Validation failed: events array item $eventNumber is missing required field '$field'."
            }

            if ($field -eq 'mfa') {
                if ($property.Value -isnot [bool]) {
                    throw "Validation failed: events array item $eventNumber field 'mfa' must be a Boolean."
                }
            }
            elseif ($field -in @('user', 'ip')) {
                if ($property.Value -isnot [string] -or [string]::IsNullOrWhiteSpace($property.Value)) {
                    throw "Validation failed: events array item $eventNumber field '$field' must be a non-empty string."
                }
            }
            elseif ($field -eq 'access') {
                if ($property.Value -isnot [string] -or $property.Value -notin @('successful', 'failed')) {
                    throw "Validation failed: events array item $eventNumber field 'access' has unsupported value '$($property.Value)'. Supported values are 'successful' or 'failed'."
                }
            }
            elseif ($null -eq $property.Value -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                throw "Validation failed: events array item $eventNumber has a missing or empty '$field' value."
            }
        }
    }

    return ,$eventsProperty
}

function Get-AccountSummary {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Users
    )

    $userList = @($Users)
    $activeAccounts = @($userList | Where-Object { $_.status -eq 'active' })
    $disabledAccounts = @($userList | Where-Object { $_.status -eq 'disabled' })
    $administratorAccounts = @($userList | Where-Object { $_.role -eq 'admin' })
    $activeAdministratorAccounts = @(
        $userList | Where-Object {
            $_.status -eq 'active' -and $_.role -eq 'admin'
        }
    )

    $summary = [PSCustomObject]@{
        TotalUserAccounts          = $userList.Count
        ActiveAccounts             = $activeAccounts.Count
        DisabledAccounts           = $disabledAccounts.Count
        TotalAdministratorAccounts = $administratorAccounts.Count
        ActiveAdministratorAccounts = $activeAdministratorAccounts.Count
    }

    Write-Host "Total user accounts: $($summary.TotalUserAccounts)"
    Write-Host "Active accounts: $($summary.ActiveAccounts)"
    Write-Host "Disabled accounts: $($summary.DisabledAccounts)"
    Write-Host "Total administrator accounts: $($summary.TotalAdministratorAccounts)"
    Write-Host "Active administrator accounts: $($summary.ActiveAdministratorAccounts)"

    return $summary
}

function Find-SecurityFindings {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Users,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $userList = @($Users)
    $eventList = @($Events)
    $findings = @()

    foreach ($event in $eventList) {
        $matchingUsers = @(
            $userList | Where-Object { $_.username -eq $event.user }
        )
        $matchingUser = $null
        if ($matchingUsers.Count -gt 0) {
            $matchingUser = $matchingUsers[0]
        }

        # R1: Check disabled accounts independently for successful authentication.
        if ($null -ne $matchingUser -and
            $matchingUser.status -eq 'disabled' -and
            $event.access -eq 'successful') {
            $findings += [PSCustomObject]@{
                RuleID      = 'R1'
                Username    = $event.user
                IPAddress   = $event.ip
                Priority    = 'HIGH'
                Description = 'Potential security risk: A disabled account successfully authenticated.'
            }
        }

        # R2: Check administrator accounts independently of account status.
        if ($null -ne $matchingUser -and
            $matchingUser.role -eq 'admin' -and
            $event.access -eq 'successful' -and
            $event.mfa -is [bool] -and
            -not $event.mfa) {
            $findings += [PSCustomObject]@{
                RuleID      = 'R2'
                Username    = $event.user
                IPAddress   = $event.ip
                Priority    = 'HIGH'
                Description = 'Potential security risk: An administrator successfully authenticated without MFA.'
            }
        }

        # R3: Check every event for a username missing from the CSV dataset.
        if ($null -eq $matchingUser) {
            $findings += [PSCustomObject]@{
                RuleID      = 'R3'
                Username    = $event.user
                IPAddress   = $event.ip
                Priority    = 'WARNING'
                Description = 'Potential security risk: Authentication event references an account missing from the CSV dataset.'
            }
        }

        # R5: Check disabled accounts independently for failed authentication.
        if ($null -ne $matchingUser -and
            $matchingUser.status -eq 'disabled' -and
            $event.access -eq 'failed') {
            $findings += [PSCustomObject]@{
                RuleID      = 'R5'
                Username    = $event.user
                IPAddress   = $event.ip
                Priority    = 'WARNING'
                Description = 'Potential security risk: A disabled account failed authentication.'
            }
        }
    }

    # R4: Aggregate failed attempts by username and IP address.
    $failedAttemptsByPair = @{}
    foreach ($event in $eventList) {
        if ($event.access -eq 'failed') {
            $pairKey = "$($event.user)|$($event.ip)"
            if (-not $failedAttemptsByPair.ContainsKey($pairKey)) {
                $failedAttemptsByPair[$pairKey] = 0
            }
            $failedAttemptsByPair[$pairKey]++
        }
    }

    foreach ($pairKey in $failedAttemptsByPair.Keys) {
        $attemptCount = $failedAttemptsByPair[$pairKey]
        if ($attemptCount -ge 3) {
            $pairParts = $pairKey -split '\|', 2
            $findings += [PSCustomObject]@{
                RuleID      = 'R4'
                Username    = $pairParts[0]
                IPAddress   = $pairParts[1]
                Priority    = 'WARNING'
                Description = "Potential security risk: $attemptCount failed authentication attempts occurred for the same username and IP address."
            }
        }
    }

    $findings = @($findings)
    Write-Host ''
    foreach ($finding in $findings) {
        Write-Host "[$($finding.Priority)] $($finding.RuleID) | $($finding.Username) | $($finding.IPAddress) | $($finding.Description)"
    }
    Write-Host "Total findings: $($findings.Count)"

    return $findings
}

function Write-AnalysisLog {
    param(
        [Parameter(Mandatory)]
        [string]$LogPath,

        [Parameter(Mandatory)]
        [string]$Message
    )

    try {
        $timestamp = Get-Date -Format 'o'
        Add-Content -LiteralPath $LogPath -Value "[$timestamp] $Message" -Encoding utf8
    }
    catch {
        throw "Technical error: unable to write analysis log '$LogPath'. $($_.Exception.Message)"
    }
}

function Export-SecurityFindings {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Findings,

        [Parameter(Mandatory)]
        [string]$CsvPath,

        [Parameter(Mandatory)]
        [string]$JsonPath
    )

    $findingList = @($Findings)
    $csvFindings = @(
        foreach ($finding in $findingList) {
            [PSCustomObject]@{
                RuleID      = $finding.RuleID
                Username    = $finding.Username
                IPAddress   = $finding.IPAddress
                Priority    = $finding.Priority
                Description = $finding.Description
            }
        }
    )

    try {
        if ($csvFindings.Count -eq 0) {
            Set-Content -LiteralPath $CsvPath -Value 'RuleID,Username,IPAddress,Priority,Description' -Encoding utf8
        }
        else {
            $csvFindings | Export-Csv -LiteralPath $CsvPath -Encoding utf8
        }
    }
    catch {
        throw "Technical error: unable to write CSV report '$CsvPath'. $($_.Exception.Message)"
    }

    $jsonFindings = @(
        foreach ($finding in $findingList) {
            [PSCustomObject]@{
                rule_id     = $finding.RuleID
                username    = $finding.Username
                ip_address  = $finding.IPAddress
                priority    = $finding.Priority
                description = $finding.Description
            }
        }
    )

    try {
        $jsonText = ConvertTo-Json -InputObject $jsonFindings -Depth 3
        Set-Content -LiteralPath $JsonPath -Value $jsonText -Encoding utf8
    }
    catch {
        throw "Technical error: unable to write JSON report '$JsonPath'. $($_.Exception.Message)"
    }
}

$projectRoot = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '..')).Path
$usersPath = Join-Path -Path $projectRoot -ChildPath 'input\users.csv'
$eventsPath = Join-Path -Path $projectRoot -ChildPath 'input\events.json'
$outputDirectory = Join-Path -Path $projectRoot -ChildPath 'output'
$logPath = Join-Path -Path $outputDirectory -ChildPath 'analysis.log'
$csvReportPath = Join-Path -Path $outputDirectory -ChildPath 'security_report.csv'
$jsonReportPath = Join-Path -Path $outputDirectory -ChildPath 'findings.json'

try {
    New-Item -Path $outputDirectory -ItemType Directory -Force | Out-Null

    # Remove reports before analysis so stale results cannot appear after a failure.
    foreach ($reportPath in @($csvReportPath, $jsonReportPath)) {
        if (Test-Path -LiteralPath $reportPath) {
            Remove-Item -LiteralPath $reportPath -Force
        }
    }

    Write-AnalysisLog -LogPath $logPath -Message 'Analysis start.'

    $users = Import-UserData -Path $usersPath
    $events = Import-EventData -Path $eventsPath
    Write-AnalysisLog -LogPath $logPath -Message "Loaded file: $usersPath"
    Write-AnalysisLog -LogPath $logPath -Message "Loaded file: $eventsPath"

    Write-Output "Loaded $(@($users).Count) user accounts."
    Write-Output "Loaded $(@($events).Count) authentication events."
    Write-AnalysisLog -LogPath $logPath -Message "Record count: $(@($users).Count) user accounts."
    Write-AnalysisLog -LogPath $logPath -Message "Record count: $(@($events).Count) authentication events."

    $null = Get-AccountSummary -Users $users
    $findings = @(Find-SecurityFindings -Users $users -Events $events)

    Write-AnalysisLog -LogPath $logPath -Message "Detected findings: $($findings.Count)."
    foreach ($finding in $findings) {
        Write-AnalysisLog -LogPath $logPath -Message "Finding: RuleID=$($finding.RuleID); Username=$($finding.Username); IPAddress=$($finding.IPAddress); Priority=$($finding.Priority); Description=$($finding.Description)"
    }
    Export-SecurityFindings -Findings $findings -CsvPath $csvReportPath -JsonPath $jsonReportPath
    Write-AnalysisLog -LogPath $logPath -Message "Exports generated: $csvReportPath and $jsonReportPath."
    Write-AnalysisLog -LogPath $logPath -Message 'Analysis end: success.'
}
catch {
    $errorMessage = $_.Exception.Message

    foreach ($reportPath in @($csvReportPath, $jsonReportPath)) {
        if (Test-Path -LiteralPath $reportPath) {
            try {
                Remove-Item -LiteralPath $reportPath -Force
            }
            catch {
                # The original technical error remains the primary failure.
            }
        }
    }

    if (Test-Path -LiteralPath $outputDirectory -PathType Container) {
        try {
            Write-AnalysisLog -LogPath $logPath -Message "Analysis end: failure. Technical error: $errorMessage"
        }
        catch {
            [Console]::Error.WriteLine($_.Exception.Message)
        }
    }

    [Console]::Error.WriteLine("Failure: $errorMessage")
    exit 1
}