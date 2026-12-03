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
        $data = ConvertFrom-Json -InputObject $jsonText -DateKind String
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

function ConvertTo-UtcEventData {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $eventList = @($Events)
    $normalizedEvents = [System.Collections.Generic.List[object]]::new()
    $isoTimestampPattern = '^\d{4}-\d{2}-\d{2}[Tt]\d{2}:\d{2}:\d{2}(?:[\.,]\d+)?(?:[Zz]|[+-](?:\d{2}:\d{2}|\d{4}))$'

    for ($index = 0; $index -lt $eventList.Count; $index++) {
        $event = $eventList[$index]
        $eventNumber = $index + 1
        $timestamp = $event.timestamp

        if ($timestamp -isnot [string] -or
            [string]::IsNullOrWhiteSpace($timestamp) -or
            $timestamp -notmatch $isoTimestampPattern) {
            throw "Validation failed: events array item $eventNumber field 'timestamp' must be an ISO 8601 timestamp with explicit timezone information."
        }

        $parsedTimestamp = [DateTimeOffset]::MinValue
        $parsedSuccessfully = [DateTimeOffset]::TryParse(
            $timestamp,
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::None,
            [ref]$parsedTimestamp
        )

        if (-not $parsedSuccessfully) {
            throw "Validation failed: events array item $eventNumber field 'timestamp' has invalid ISO 8601 value '$timestamp'."
        }

        $utcTimestamp = $parsedTimestamp.ToUniversalTime()
        Add-Member -InputObject $event -MemberType NoteProperty -Name 'TimestampUtc' -Value $utcTimestamp -Force
        $normalizedEvents.Add($event)
    }

    return ,$normalizedEvents.ToArray()
}

function Get-UniqueEventData {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $eventList = @($Events)
    $seenKeys = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )
    $uniqueEvents = [System.Collections.Generic.List[object]]::new()

    foreach ($event in $eventList) {
        $compositeKey = [ordered]@{
            user      = $event.user
            access    = $event.access
            ip        = $event.ip
            mfa       = $event.mfa
            timestamp = $event.timestamp
        }
        $key = ConvertTo-Json -InputObject $compositeKey -Compress

        if ($seenKeys.Add($key)) {
            $uniqueEvents.Add($event)
        }
    }

    return ,$uniqueEvents.ToArray()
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
        TotalUserAccounts           = $userList.Count
        ActiveAccounts              = $activeAccounts.Count
        DisabledAccounts            = $disabledAccounts.Count
        TotalAdministratorAccounts  = $administratorAccounts.Count
        ActiveAdministratorAccounts = $activeAdministratorAccounts.Count
    }

    Write-Host "Total user accounts: $($summary.TotalUserAccounts)"
    Write-Host "Active accounts: $($summary.ActiveAccounts)"
    Write-Host "Disabled accounts: $($summary.DisabledAccounts)"
    Write-Host "Total administrator accounts: $($summary.TotalAdministratorAccounts)"
    Write-Host "Active administrator accounts: $($summary.ActiveAdministratorAccounts)"

    return $summary
}

function Find-R6Findings {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $failedGroups = [System.Collections.Generic.List[object]]::new()

    foreach ($event in @($Events)) {
        if ($event.access -ne 'failed') {
            continue
        }

        $matchingGroup = $null
        foreach ($group in $failedGroups) {
            if ($group.Username -eq $event.user -and $group.IPAddress -eq $event.ip) {
                $matchingGroup = $group
                break
            }
        }

        if ($null -eq $matchingGroup) {
            $matchingGroup = [PSCustomObject]@{
                Username  = $event.user
                IPAddress = $event.ip
                Events    = [System.Collections.Generic.List[object]]::new()
            }
            $failedGroups.Add($matchingGroup)
        }

        $matchingGroup.Events.Add($event)
    }

    $findings = @()
    foreach ($group in $failedGroups) {
        $sortedEvents = @($group.Events | Sort-Object -Property TimestampUtc)
        $qualifyingWindows = [System.Collections.Generic.List[object]]::new()

        for ($startIndex = 0; $startIndex -lt $sortedEvents.Count; $startIndex++) {
            $windowEnd = ([DateTimeOffset]$sortedEvents[$startIndex].TimestampUtc).AddMinutes(10)
            $endIndex = $startIndex

            while ($endIndex + 1 -lt $sortedEvents.Count) {
                $nextTimestamp = [DateTimeOffset]$sortedEvents[$endIndex + 1].TimestampUtc
                if ($nextTimestamp -le $windowEnd) {
                    $endIndex++
                }
                else {
                    break
                }
            }

            if ($endIndex - $startIndex + 1 -ge 3) {
                $qualifyingWindows.Add([PSCustomObject]@{
                    StartIndex = $startIndex
                    EndIndex   = $endIndex
                })
            }
        }

        $matchedEventGroups = [System.Collections.Generic.List[object]]::new()
        $matchedStartIndex = -1
        $matchedEndIndex = -1

        foreach ($window in $qualifyingWindows) {
            if ($matchedStartIndex -eq -1) {
                $matchedStartIndex = $window.StartIndex
                $matchedEndIndex = $window.EndIndex
            }
            elseif ($window.StartIndex -le $matchedEndIndex) {
                $matchedEndIndex = [Math]::Max($matchedEndIndex, $window.EndIndex)
            }
            else {
                $matchedEventGroups.Add([PSCustomObject]@{
                    StartIndex = $matchedStartIndex
                    EndIndex   = $matchedEndIndex
                })
                $matchedStartIndex = $window.StartIndex
                $matchedEndIndex = $window.EndIndex
            }
        }

        if ($matchedStartIndex -ne -1) {
            $matchedEventGroups.Add([PSCustomObject]@{
                StartIndex = $matchedStartIndex
                EndIndex   = $matchedEndIndex
            })
        }

        foreach ($matchedGroup in $matchedEventGroups) {
            $matchedEvents = @($sortedEvents[$matchedGroup.StartIndex..$matchedGroup.EndIndex])
            $evidenceCount = $matchedEvents.Count
            $startTimestamp = [DateTimeOffset]$matchedEvents[0].TimestampUtc
            $endTimestamp = [DateTimeOffset]$matchedEvents[-1].TimestampUtc
            $startText = $startTimestamp.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [System.Globalization.CultureInfo]::InvariantCulture)
            $endText = $endTimestamp.ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'", [System.Globalization.CultureInfo]::InvariantCulture)

            $findings += [PSCustomObject]@{
                RuleID        = 'R6'
                Username      = $group.Username
                IPAddress     = $group.IPAddress
                Priority      = 'WARNING'
                EvidenceCount = $evidenceCount
                TimeWindow    = '10 minutes'
                Description   = "Potential security risk: At least three unique failed authentication attempts matched a rolling 10-minute window (matched event group interval $startText to $endText)."
            }
        }
    }

    return $findings
}

function Find-R7Findings {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $eventList = @($Events)
    $findings = @()

    foreach ($successfulEvent in $eventList) {
        if ($successfulEvent.access -ne 'successful') {
            continue
        }

        $successTimestamp = [DateTimeOffset]$successfulEvent.TimestampUtc
        $windowStart = $successTimestamp.AddMinutes(-10)
        $matchingPairEvents = @(
            $eventList |
                Where-Object {
                    $_.user -eq $successfulEvent.user -and
                    $_.ip -eq $successfulEvent.ip
                } |
                Sort-Object -Property TimestampUtc
        )
        $failedAttempts = @(
            $matchingPairEvents | Where-Object {
                $_.access -eq 'failed' -and
                ([DateTimeOffset]$_.TimestampUtc) -ge $windowStart -and
                ([DateTimeOffset]$_.TimestampUtc) -lt $successTimestamp
            }
        )

        if ($failedAttempts.Count -ge 3) {
            $windowStartText = $windowStart.ToString(
                "yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",
                [System.Globalization.CultureInfo]::InvariantCulture
            )
            $successTimestampText = $successTimestamp.ToString(
                "yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",
                [System.Globalization.CultureInfo]::InvariantCulture
            )

            $findings += [PSCustomObject]@{
                RuleID        = 'R7'
                Username      = $successfulEvent.user
                IPAddress     = $successfulEvent.ip
                Priority      = 'HIGH'
                EvidenceCount = $failedAttempts.Count + 1
                TimeWindow    = '10 minutes'
                Description   = "Potential security risk: Successful authentication followed $($failedAttempts.Count) unique failed attempts in the preceding 10 minutes (UTC window [$windowStartText, $successTimestampText); successful authentication at $successTimestampText)."
            }
        }
    }

    return $findings
}

function Find-R8Findings {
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
        if ($event.access -ne 'successful') {
            continue
        }

        $matchingUsers = @(
            $userList | Where-Object { $_.username -eq $event.user }
        )

        if ($matchingUsers.Count -eq 0) {
            $authenticationTimestamp = ([DateTimeOffset]$event.TimestampUtc).ToString(
                "yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",
                [System.Globalization.CultureInfo]::InvariantCulture
            )

            $findings += [PSCustomObject]@{
                RuleID        = 'R8'
                Username      = $event.user
                IPAddress     = $event.ip
                Priority      = 'HIGH'
                EvidenceCount = 1
                TimeWindow    = $null
                Description   = "Potential security risk: Successful authentication was recorded for an account missing from users.csv. UTC authentication timestamp: $authenticationTimestamp. This is not a confirmed compromise."
            }
        }
    }

    return $findings
}

function Find-R9Findings {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Users,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Events
    )

    $administratorAccounts = @(
        @($Users) | Where-Object { $_.role -eq 'admin' }
    )
    $eventList = @($Events)
    $findings = @()

    foreach ($administrator in $administratorAccounts) {
        $failedAttempts = @(
            $eventList | Where-Object {
                $_.access -eq 'failed' -and
                $_.user -eq $administrator.username
            }
        )
        $distinctIpAddresses = [System.Collections.Generic.SortedSet[string]]::new(
            [System.StringComparer]::Ordinal
        )

        foreach ($attempt in $failedAttempts) {
            $null = $distinctIpAddresses.Add([string]$attempt.ip)
        }

        if ($distinctIpAddresses.Count -ge 2) {
            $sortedIpAddresses = @($distinctIpAddresses)
            $ipAddressList = $sortedIpAddresses -join ', '
            $findings += [PSCustomObject]@{
                RuleID        = 'R9'
                Username      = $administrator.username
                IPAddress     = $ipAddressList
                Priority      = 'WARNING'
                EvidenceCount = $failedAttempts.Count
                TimeWindow    = $null
                Description   = "Potential security risk: $($failedAttempts.Count) unique failed authentication attempts originated from $($distinctIpAddresses.Count) distinct IP addresses, without a time-window restriction. Multiple source IP addresses alone do not confirm a compromise."
            }
        }
    }

    return $findings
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
                RuleID        = 'R1'
                Username      = $event.user
                IPAddress     = $event.ip
                Priority      = 'HIGH'
                EvidenceCount = 1
                TimeWindow    = $null
                Description   = 'Potential security risk: A disabled account successfully authenticated.'
            }
        }

        # R2: Check administrator accounts independently of account status.
        if ($null -ne $matchingUser -and
            $matchingUser.role -eq 'admin' -and
            $event.access -eq 'successful' -and
            $event.mfa -is [bool] -and
            -not $event.mfa) {
            $findings += [PSCustomObject]@{
                RuleID        = 'R2'
                Username      = $event.user
                IPAddress     = $event.ip
                Priority      = 'HIGH'
                EvidenceCount = 1
                TimeWindow    = $null
                Description   = 'Potential security risk: An administrator successfully authenticated without MFA.'
            }
        }

        # R3: Check every event for a username missing from the CSV dataset.
        if ($null -eq $matchingUser) {
            $findings += [PSCustomObject]@{
                RuleID        = 'R3'
                Username      = $event.user
                IPAddress     = $event.ip
                Priority      = 'WARNING'
                EvidenceCount = 1
                TimeWindow    = $null
                Description   = 'Potential security risk: Authentication event references an account missing from the CSV dataset.'
            }
        }

        # R5: Check disabled accounts independently for failed authentication.
        if ($null -ne $matchingUser -and
            $matchingUser.status -eq 'disabled' -and
            $event.access -eq 'failed') {
            $findings += [PSCustomObject]@{
                RuleID        = 'R5'
                Username      = $event.user
                IPAddress     = $event.ip
                Priority      = 'WARNING'
                EvidenceCount = 1
                TimeWindow    = $null
                Description   = 'Potential security risk: A disabled account failed authentication.'
            }
        }
    }

    # R4: Aggregate failed attempts by username and IP address.
    $failedAttemptGroups = [System.Collections.Generic.List[object]]::new()
    foreach ($event in $eventList) {
        if ($event.access -ne 'failed') {
            continue
        }

        $matchingGroup = $null
        foreach ($group in $failedAttemptGroups) {
            if ($group.Username -eq $event.user -and $group.IPAddress -eq $event.ip) {
                $matchingGroup = $group
                break
            }
        }

        if ($null -eq $matchingGroup) {
            $matchingGroup = [PSCustomObject]@{
                Username  = $event.user
                IPAddress = $event.ip
                Events    = [System.Collections.Generic.List[object]]::new()
            }
            $failedAttemptGroups.Add($matchingGroup)
        }

        $matchingGroup.Events.Add($event)
    }

    foreach ($group in $failedAttemptGroups) {
        $attemptCount = $group.Events.Count
        if ($attemptCount -ge 3) {
            $findings += [PSCustomObject]@{
                RuleID        = 'R4'
                Username      = $group.Username
                IPAddress     = $group.IPAddress
                Priority      = 'WARNING'
                EvidenceCount = $attemptCount
                TimeWindow    = $null
                Description   = "Potential security risk: $attemptCount failed authentication attempts occurred for the same username and IP address."
            }
        }
    }

    $findings += @(Find-R6Findings -Events $eventList)
    $findings += @(Find-R7Findings -Events $eventList)
    $findings += @(Find-R8Findings -Users $userList -Events $eventList)
    $findings += @(Find-R9Findings -Users $userList -Events $eventList)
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
                RuleID        = $finding.RuleID
                Username      = $finding.Username
                IPAddress     = $finding.IPAddress
                Priority      = $finding.Priority
                Description   = $finding.Description
                EvidenceCount = $finding.EvidenceCount
                TimeWindow    = $finding.TimeWindow
            }
        }
    )

    try {
        if ($csvFindings.Count -eq 0) {
            Set-Content -LiteralPath $CsvPath -Value 'RuleID,Username,IPAddress,Priority,Description,EvidenceCount,TimeWindow' -Encoding utf8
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
                rule_id        = $finding.RuleID
                username       = $finding.Username
                ip_address     = $finding.IPAddress
                priority       = $finding.Priority
                description    = $finding.Description
                evidence_count = $finding.EvidenceCount
                time_window    = $finding.TimeWindow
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
        if (Test-Path -LiteralPath $reportPath -ErrorAction Stop) {
            Remove-Item -LiteralPath $reportPath -Force -ErrorAction Stop
        }
    }

    Write-AnalysisLog -LogPath $logPath -Message 'Analysis start.'

    $users = Import-UserData -Path $usersPath
    $rawEvents = Import-EventData -Path $eventsPath
    Write-AnalysisLog -LogPath $logPath -Message "Loaded file: $usersPath"
    Write-AnalysisLog -LogPath $logPath -Message "Loaded file: $eventsPath"

    $rawEventCount = @($rawEvents).Count
    Write-AnalysisLog -LogPath $logPath -Message "Raw event count: $rawEventCount."

    $normalizedEvents = ConvertTo-UtcEventData -Events $rawEvents
    $events = Get-UniqueEventData -Events $normalizedEvents
    $uniqueEventCount = @($events).Count
    $removedDuplicateCount = $rawEventCount - $uniqueEventCount

    Write-Output "Loaded $(@($users).Count) user accounts."
    Write-Output "Loaded $rawEventCount authentication events."
    Write-AnalysisLog -LogPath $logPath -Message "Record count: $(@($users).Count) user accounts."
    Write-AnalysisLog -LogPath $logPath -Message "Unique event count: $uniqueEventCount."
    Write-AnalysisLog -LogPath $logPath -Message "Removed duplicate event count: $removedDuplicateCount."

    $null = Get-AccountSummary -Users $users
    $findings = @(Find-SecurityFindings -Users $users -Events $events)

    Write-AnalysisLog -LogPath $logPath -Message "Detected findings: $($findings.Count)."
    foreach ($finding in $findings) {
        Write-AnalysisLog -LogPath $logPath -Message "Finding: RuleID=$($finding.RuleID); Username=$($finding.Username); IPAddress=$($finding.IPAddress); Priority=$($finding.Priority); EvidenceCount=$($finding.EvidenceCount); TimeWindow=$($finding.TimeWindow); Description=$($finding.Description)"
    }
    Export-SecurityFindings -Findings $findings -CsvPath $csvReportPath -JsonPath $jsonReportPath
    Write-AnalysisLog -LogPath $logPath -Message "Exports generated: $csvReportPath and $jsonReportPath."
    Write-AnalysisLog -LogPath $logPath -Message 'Analysis end: success.'
}
catch {
    $errorMessage = $_.Exception.Message
    [Console]::Error.WriteLine("Failure: $errorMessage")

    foreach ($reportPath in @($csvReportPath, $jsonReportPath)) {
        try {
            if (Test-Path -LiteralPath $reportPath -ErrorAction Stop) {
                Remove-Item -LiteralPath $reportPath -Force -ErrorAction Stop
            }
        }
        catch {
            $cleanupError = $_.Exception.Message
            [Console]::Error.WriteLine("Technical error: unable to clean up report '$reportPath'. $cleanupError")

            try {
                if (Test-Path -LiteralPath $outputDirectory -PathType Container -ErrorAction Stop) {
                    Write-AnalysisLog -LogPath $logPath -Message "Report cleanup failure: path='$reportPath'; technical error=$cleanupError"
                }
            }
            catch {
                [Console]::Error.WriteLine("Technical error: unable to log cleanup failure for report '$reportPath' to '$logPath'. $($_.Exception.Message)")
            }
        }
    }

    try {
        if (Test-Path -LiteralPath $outputDirectory -PathType Container -ErrorAction Stop) {
            Write-AnalysisLog -LogPath $logPath -Message "Analysis end: failure. Technical error: $errorMessage"
        }
    }
    catch {
        [Console]::Error.WriteLine("Technical error: unable to record analysis failure in '$logPath'. $($_.Exception.Message)")
    }

    exit 1
}