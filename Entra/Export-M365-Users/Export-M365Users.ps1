#Requires -Version 7.2
#Requires -Modules Microsoft.Graph.Authentication
<#
.SYNOPSIS
Export Microsoft 365 users, directory properties and their line managers to CSV.
.DESCRIPTION
Connects to Microsoft Graph interactively with User.Read.All, retrieves every
page of users with an explicit property set and expands the immediate manager.
Includes members, guests, disabled and unlicensed accounts. Deleted users,
service principals and organizational contacts are not exported as user rows.

CSV cells contain scalars or compressed JSON for arrays/objects. Extension
attributes 1-15 and manager fields have separate columns. This is a broad
directory export, not every property in every Microsoft 365 workload.
.PARAMETER OutputDirectory
Parent output directory. Defaults to output/ beneath the working directory.
Each execution uses a unique subfolder.
.PARAMETER TenantId
Optional tenant ID or verified domain supplied at runtime.
.PARAMETER AdditionalProperty
Additional Graph user properties supported by /v1.0/users and User.Read.All,
such as known directory or schema extension names. Invalid or inaccessible
properties fail the request rather than silently falling back.
.EXAMPLE
.\Export-M365Users.ps1
.EXAMPLE
.\Export-M365Users.ps1 -OutputDirectory .\output
.NOTES
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Requires administrator consent to delegated User.Read.All.
No credentials or real tenant identifiers are embedded in the script.
Does not change tenant data. Leaves Graph connected in the current process.
Failed runs retain Users.partial.csv; only completed exports are Users.csv.
https://learn.microsoft.com/graph/api/user-list
https://learn.microsoft.com/graph/api/user-list-manager
#>
[CmdletBinding()]
param (
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path (Get-Location).Path 'output'),

    [ValidateNotNullOrEmpty()]
    [string]$TenantId,

    [ValidatePattern('^[A-Za-z][A-Za-z0-9_]*$')]
    [string[]]$AdditionalProperty = @()
)

Set-StrictMode -Version Latest

# Only request properties supported on the user collection with this scope.
$properties = @(
    'id', 'displayName', 'givenName', 'surname', 'userPrincipalName',
    'mail', 'mailNickname', 'userType', 'accountEnabled', 'createdDateTime',
    'creationType', 'externalUserState', 'externalUserStateChangeDateTime',
    'jobTitle', 'department', 'companyName', 'employeeId', 'employeeType',
    'employeeHireDate', 'employeeOrgData', 'officeLocation',
    'businessPhones', 'mobilePhone', 'faxNumber', 'otherMails', 'proxyAddresses',
    'streetAddress', 'city', 'state', 'postalCode', 'country', 'usageLocation',
    'preferredLanguage', 'ageGroup', 'consentProvidedForMinor', 'legalAgeGroupClassification',
    'identities', 'assignedLicenses', 'assignedPlans', 'licenseAssignmentStates',
    'provisionedPlans', 'onPremisesSyncEnabled', 'onPremisesLastSyncDateTime',
    'onPremisesImmutableId', 'onPremisesSamAccountName', 'onPremisesDomainName',
    'onPremisesDistinguishedName', 'onPremisesUserPrincipalName',
    'onPremisesSecurityIdentifier', 'onPremisesExtensionAttributes',
    'onPremisesProvisioningErrors', 'passwordPolicies', 'lastPasswordChangeDateTime'
)
$properties = @(@($properties) + @($AdditionalProperty) | Select-Object -Unique)
if ($properties -contains 'manager') {
    throw 'manager is expanded separately. Do not pass it as -AdditionalProperty.'
}

function Get-Field {
    param ([AllowNull()][System.Collections.IDictionary]$Object, [string]$Name)
    if ($null -ne $Object -and $Object.Contains($Name)) { return $Object[$Name] }
    return $null
}

function ConvertTo-CsvCell {
    param ([AllowNull()][object]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [ValueType]) { return $Value }
    return ConvertTo-Json -InputObject $Value -Depth 30 -Compress
}

function ConvertTo-UserRow {
    param ([System.Collections.IDictionary]$User)

    $row = [ordered]@{}
    foreach ($property in $properties) {
        # Access the dictionary directly so arrays stay intact, including [].
        $row[$property] = ConvertTo-CsvCell -Value $User[$property]
    }
    $extensions = Get-Field -Object $User -Name 'onPremisesExtensionAttributes'
    foreach ($number in 1..15) {
        $name = 'extensionAttribute{0}' -f $number
        $row[$name] = Get-Field -Object $extensions -Name $name
    }

    $manager = Get-Field -Object $User -Name 'manager'
    $row['ManagerId'] = Get-Field -Object $manager -Name 'id'
    $row['ManagerDisplayName'] = Get-Field -Object $manager -Name 'displayName'
    $row['ManagerUserPrincipalName'] = Get-Field -Object $manager -Name 'userPrincipalName'
    $row['ManagerEmail'] = Get-Field -Object $manager -Name 'mail'
    $row['ManagerObjectType'] = Get-Field -Object $manager -Name '@odata.type'
    if (-not $User.Contains('manager')) {
        $row['ManagerStatus'] = 'NotReturned'
    }
    elseif ($null -eq $manager) {
        $row['ManagerStatus'] = 'NotAssigned'
    }
    elseif ([string]::IsNullOrWhiteSpace($row['ManagerDisplayName'])) {
        $row['ManagerStatus'] = 'LimitedDetails'
    }
    else { $row['ManagerStatus'] = 'Returned' }

    return [pscustomobject]$row
}

$connect = @{
    Scopes       = @('User.Read.All')
    ContextScope = 'Process'
    NoWelcome    = $true
    ErrorAction  = 'Stop'
}
if ($TenantId) { $connect.TenantId = $TenantId }
Connect-MgGraph @connect

$parentPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$runName = 'M365-Users-{0}-{1}' -f ([datetime]::UtcNow.ToString('yyyyMMdd-HHmmss')), ([guid]::NewGuid().ToString('N'))
$runPath = Join-Path $parentPath $runName
New-Item -Path $runPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
$partialPath = Join-Path $runPath 'Users.partial.csv'
$csvPath = Join-Path $runPath 'Users.csv'
$infoPath = Join-Path $runPath 'Run-Info.json'
$info = [ordered]@{
    StartedAtUtc = [datetime]::UtcNow.ToString('o')
    TenantId = (Get-MgContext -ErrorAction Stop).TenantId
    SelectedProperties = $properties
    UserCount = 0
    ManagerNotReturnedCount = 0
    ManagerLimitedDetailsCount = 0
    Status = 'Exporting'
}
$info | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $infoPath -Encoding utf8 -ErrorAction Stop

$select = [uri]::EscapeDataString($properties -join ',')
# The literal query keys are assembled without PowerShell variable expansion.
$nextLink = 'https://graph.microsoft.com/v1.0/users?$select=' + $select + '&$expand=manager&$top=100'
$visitedPages = [System.Collections.Generic.HashSet[string]]::new()

try {
    while ($nextLink) {
        $pageUri = [uri]$nextLink
        if ($pageUri.Scheme -ne 'https' -or $pageUri.Host -ne 'graph.microsoft.com' -or $pageUri.Port -ne 443) {
            throw 'Graph returned an unexpected paging URL. Export stopped.'
        }
        if (-not $visitedPages.Add($nextLink)) { throw 'Graph returned a repeated paging URL.' }

        $page = Invoke-MgGraphRequest -Method GET -Uri $nextLink -OutputType Hashtable -ErrorAction Stop
        if (-not $page.Contains('value')) { throw 'Graph response did not contain a user collection.' }
        $pageRows = [System.Collections.Generic.List[object]]::new()
        foreach ($user in $page['value']) {
            if ([string]::IsNullOrWhiteSpace([string]$user['id'])) { throw 'A user row has no ID.' }
            $row = ConvertTo-UserRow -User $user
            $pageRows.Add($row)
            $info.UserCount++
            if ($row.ManagerStatus -eq 'NotReturned') { $info.ManagerNotReturnedCount++ }
            if ($row.ManagerStatus -eq 'LimitedDetails') { $info.ManagerLimitedDetailsCount++ }
        }
        if ($pageRows.Count -gt 0) {
            if (Test-Path -LiteralPath $partialPath) {
                $pageRows | Export-Csv -LiteralPath $partialPath -NoTypeInformation -Encoding utf8 -Append -ErrorAction Stop
            }
            else {
                $pageRows | Export-Csv -LiteralPath $partialPath -NoTypeInformation -Encoding utf8 -NoClobber -ErrorAction Stop
            }
        }
        Write-Verbose "Exported $($info.UserCount) users so far."
        $nextLink = Get-Field -Object $page -Name '@odata.nextLink'
    }

    if ($info.UserCount -eq 0) {
        # A successful empty response still produces the documented CSV header.
        $empty = ConvertTo-UserRow -User @{}
        $empty | ConvertTo-Csv -NoTypeInformation | Select-Object -First 1 |
            Out-File -LiteralPath $partialPath -Encoding utf8 -NoClobber -ErrorAction Stop
        Write-Warning 'No user accounts were returned. Check your tenant and permissions if unexpected.'
    }
    Move-Item -LiteralPath $partialPath -Destination $csvPath -ErrorAction Stop
    $info.Status = 'Completed'
}
catch {
    $info.Status = 'Failed'
    Write-Warning "Export failed. Any partial CSV is in '$runPath'; it is not a complete inventory."
    throw
}
finally {
    $info['FinishedAtUtc'] = [datetime]::UtcNow.ToString('o')
    $info | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $infoPath -Encoding utf8 -ErrorAction Stop
}

if ($info.ManagerNotReturnedCount -gt 0 -or $info.ManagerLimitedDetailsCount -gt 0) {
    Write-Warning "Some manager details were unavailable. Inspect ManagerStatus and Run-Info.json."
}
Write-Information "Exported $($info.UserCount) users to $csvPath" -InformationAction Continue
Get-Item -LiteralPath $csvPath -ErrorAction Stop
